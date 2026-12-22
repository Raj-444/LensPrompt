import Darwin
import Foundation
import IOKit.ps
import Network
import Observation

struct SystemMetricsSnapshot: Equatable, Sendable {
    let cpuUsagePercent: Double?
    let memoryUsedGB: Double
    let memoryTotalGB: Double
    let batteryPercent: Int?
    let isCharging: Bool
    let isNetworkConnected: Bool
    let storageFreeGB: Double?
    let storageTotalGB: Double?

    static let empty = SystemMetricsSnapshot(
        cpuUsagePercent: nil,
        memoryUsedGB: 0,
        memoryTotalGB: 0,
        batteryPercent: nil,
        isCharging: false,
        isNetworkConnected: true,
        storageFreeGB: nil,
        storageTotalGB: nil
    )
}

/// Optional System Monitor module (off by default) using only documented macOS APIs
/// (Darwin host_statistics, IOKit power sources, Network.framework, FileManager).
/// Stops all timers and monitors immediately when disabled or while reading.
@MainActor
@Observable
final class SystemMonitorEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .systemMonitor }

    func setModuleEnabled(_ enabled: Bool) {
        setEnabled(enabled)
    }

    func stopModuleWork() {
        stopMonitoring()
    }

    private(set) var snapshot: SystemMetricsSnapshot = .empty

    private var isEnabled = false
    private var isPrompterVisible = false
    private var isPrompterReading = false
    private var pollTimer: Timer?
    private var pathMonitor: NWPathMonitor?
    private var isNetworkOnline = true
    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    var isTimerActive: Bool {
        pollTimer != nil
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        syncLifecycle()
    }

    func setPrompterVisible(_ visible: Bool) {
        guard isPrompterVisible != visible else { return }
        isPrompterVisible = visible
        syncLifecycle()
    }

    func setPrompterReading(_ reading: Bool) {
        guard isPrompterReading != reading else { return }
        isPrompterReading = reading
        syncLifecycle()
    }

    func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        pathMonitor?.cancel()
        pathMonitor = nil
        previousCPUTicks = nil
    }

    func sampleNow() {
        let cpu = sampleCPUPercent()
        let (usedGB, totalGB) = Self.sampleMemoryGB()
        let (battery, charging) = Self.sampleBattery()
        let (freeGB, totalDiskGB) = Self.sampleStorageGB()

        snapshot = SystemMetricsSnapshot(
            cpuUsagePercent: cpu,
            memoryUsedGB: usedGB,
            memoryTotalGB: totalGB,
            batteryPercent: battery,
            isCharging: charging,
            isNetworkConnected: isNetworkOnline,
            storageFreeGB: freeGB,
            storageTotalGB: totalDiskGB
        )
    }

    private func syncLifecycle() {
        guard isEnabled && isPrompterVisible && !isPrompterReading else {
            stopMonitoring()
            return
        }

        if pathMonitor == nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let online = path.status == .satisfied
                Task { @MainActor [weak self] in
                    self?.isNetworkOnline = online
                }
            }
            monitor.start(queue: DispatchQueue(label: "com.lensprompt.systemmonitor.net", qos: .utility))
            pathMonitor = monitor
        }

        sampleNow()

        // Capture a fast second sample after 250ms so CPU % appears immediately instead of "—".
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, self.isEnabled, self.isPrompterVisible, !self.isPrompterReading else { return }
            self.sampleNow()
        }

        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleNow()
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func sampleCPUPercent() -> Double? {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info_data_t()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let current = (
            user: UInt64(info.cpu_ticks.0),
            system: UInt64(info.cpu_ticks.1),
            idle: UInt64(info.cpu_ticks.2),
            nice: UInt64(info.cpu_ticks.3)
        )
        defer { previousCPUTicks = current }

        guard let prev = previousCPUTicks else { return nil }
        let dUser = current.user &- prev.user
        let dSys = current.system &- prev.system
        let dIdle = current.idle &- prev.idle
        let dNice = current.nice &- prev.nice
        let total = dUser + dSys + dIdle + dNice
        guard total > 0 else { return 0 }
        return Double(dUser + dSys + dNice) / Double(total) * 100.0
    }

    private static func sampleMemoryGB() -> (used: Double, total: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        var vmStats = vm_statistics64_data_t()
        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, totalGB) }

        var rawPageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &rawPageSize)
        let pageSize = Double(rawPageSize > 0 ? rawPageSize : 16384)
        let usedPages = Double(vmStats.active_count) + Double(vmStats.wire_count) + Double(vmStats.compressor_page_count)
        let usedGB = (usedPages * pageSize) / 1_073_741_824.0
        return (min(usedGB, totalGB), totalGB)
    }

    private static func sampleBattery() -> (percent: Int?, isCharging: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, false)
        }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
                  maxCap > 0 else {
                continue
            }
            let pct = Int((Double(current) / Double(maxCap) * 100.0).rounded())
            let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            return (pct, charging)
        }
        return (nil, false)
    }

    private static func sampleStorageGB() -> (free: Double?, total: Double?) {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeTotalCapacityKey
        ]) else {
            return (nil, nil)
        }
        let freeGB = values.volumeAvailableCapacityForImportantUsage.map { Double($0) / 1_000_000_000.0 }
        let totalGB = values.volumeTotalCapacity.map { Double($0) / 1_000_000_000.0 }
        return (freeGB, totalGB)
    }
}
