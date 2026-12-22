import CoreLocation
import Foundation
import Network
import Observation
import WeatherKit

struct WeatherSnapshot: Equatable, Sendable {
    let temperatureCelsius: Double?
    let conditionDescription: String
    let symbolName: String
    let localTimeText: String
    let statusNote: String?

    var formattedTemperature: String? {
        guard let temperatureCelsius else { return nil }
        return "\(Int(temperatureCelsius.rounded()))°C"
    }
}

/// Optional Weather & Quick Info module (off by default).
/// Displays local time and uses WeatherKit when authorized and online,
/// degrading gracefully to local time + status note when offline or unprovisioned.
@MainActor
@Observable
final class WeatherEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .weather }

    func setModuleEnabled(_ enabled: Bool) {
        setEnabled(enabled)
    }

    func stopModuleWork() {
        stopUpdates()
    }

    private(set) var snapshot: WeatherSnapshot

    private var isEnabled = false
    private var isPrompterVisible = false
    private var isPrompterReading = false
    private var isOnline = true
    private var clockTimer: Timer?
    private var pathMonitor: NWPathMonitor?
    private let locationFetcher = LocationOnceFetcher()

    var isTimerActive: Bool {
        clockTimer != nil
    }

    init() {
        self.snapshot = WeatherSnapshot(
            temperatureCelsius: nil,
            conditionDescription: "Local Time",
            symbolName: "clock.fill",
            localTimeText: Self.formatLocalTime(.now),
            statusNote: nil
        )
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

    func stopUpdates() {
        clockTimer?.invalidate()
        clockTimer = nil
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    func updateLocalTime(now: Date = .now) {
        snapshot = WeatherSnapshot(
            temperatureCelsius: snapshot.temperatureCelsius,
            conditionDescription: snapshot.conditionDescription,
            symbolName: snapshot.symbolName,
            localTimeText: Self.formatLocalTime(now),
            statusNote: isOnline ? snapshot.statusNote : "Offline"
        )
    }

    func refreshWeather() async {
        updateLocalTime()
        guard isEnabled, isOnline else {
            snapshot = WeatherSnapshot(
                temperatureCelsius: nil,
                conditionDescription: "Offline",
                symbolName: "wifi.slash",
                localTimeText: Self.formatLocalTime(.now),
                statusNote: "Network unavailable"
            )
            return
        }

        guard let location = await locationFetcher.fetchCurrentLocation() else {
            snapshot = WeatherSnapshot(
                temperatureCelsius: nil,
                conditionDescription: "Local Time",
                symbolName: "clock.fill",
                localTimeText: Self.formatLocalTime(.now),
                statusNote: "Location needed for weather"
            )
            return
        }

        do {
            let weather = try await WeatherService.shared.weather(for: location)
            let current = weather.currentWeather
            snapshot = WeatherSnapshot(
                temperatureCelsius: current.temperature.converted(to: .celsius).value,
                conditionDescription: current.condition.description,
                symbolName: current.symbolName,
                localTimeText: Self.formatLocalTime(.now),
                statusNote: nil
            )
        } catch {
            // WeatherKit requires a paid Apple Developer WeatherKit capability; degrade gracefully.
            snapshot = WeatherSnapshot(
                temperatureCelsius: nil,
                conditionDescription: "Local Time",
                symbolName: "clock.fill",
                localTimeText: Self.formatLocalTime(.now),
                statusNote: "WeatherKit requires Apple Developer signing"
            )
        }
    }

    private func syncLifecycle() {
        guard isEnabled && isPrompterVisible && !isPrompterReading else {
            stopUpdates()
            return
        }

        if pathMonitor == nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let online = path.status == .satisfied
                Task { @MainActor [weak self] in
                    self?.isOnline = online
                    self?.updateLocalTime()
                }
            }
            monitor.start(queue: DispatchQueue(label: "com.lensprompt.weather.net", qos: .utility))
            pathMonitor = monitor
        }

        updateLocalTime()
        Task { @MainActor [weak self] in
            await self?.refreshWeather()
        }

        guard clockTimer == nil else { return }
        let timer = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateLocalTime()
            }
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    static func formatLocalTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}

/// Non-isolated CoreLocation helper to fetch a single location fix when Weather is enabled.
private final class LocationOnceFetcher: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func fetchCurrentLocation() async -> CLLocation? {
        if let existing = manager.location {
            return existing
        }
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            return nil
        }

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            }
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        continuation?.resume(returning: locations.last)
        continuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        continuation?.resume(returning: nil)
        continuation = nil
    }
}
