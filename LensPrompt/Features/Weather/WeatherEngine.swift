import AppKit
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
/// Displays live local time and current weather (trying Apple WeatherKit first,
/// with automatic free Open-Meteo fallback for local ad-hoc builds and graceful offline handling).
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
    private(set) var isLocationDenied = false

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
        if enabled {
            updateLocalTime()
        }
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

    func openLocationSettings() {
        if let url = URL(string: "x-apple.systemsettings:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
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
        guard isEnabled else { return }

        guard isOnline else {
            snapshot = WeatherSnapshot(
                temperatureCelsius: nil,
                conditionDescription: "Offline",
                symbolName: "wifi.slash",
                localTimeText: Self.formatLocalTime(.now),
                statusNote: "Offline"
            )
            return
        }

        let (location, denied) = await locationFetcher.fetchCurrentLocation()
        isLocationDenied = denied

        guard let location else {
            snapshot = WeatherSnapshot(
                temperatureCelsius: nil,
                conditionDescription: "Local Time",
                symbolName: "clock.fill",
                localTimeText: Self.formatLocalTime(.now),
                statusNote: denied ? "Location denied" : "Local Time"
            )
            return
        }

        // 1. Try Apple WeatherKit first (works when signed with WeatherKit capability).
        if let weatherKitSnapshot = try? await fetchFromWeatherKit(location: location) {
            snapshot = weatherKitSnapshot
            return
        }

        // 2. Fallback to free, no-key Open-Meteo API for local ad-hoc development builds.
        if let openMeteoSnapshot = await Self.fetchFromOpenMeteo(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        ) {
            snapshot = openMeteoSnapshot
            return
        }

        snapshot = WeatherSnapshot(
            temperatureCelsius: nil,
            conditionDescription: "Local Time",
            symbolName: "clock.fill",
            localTimeText: Self.formatLocalTime(.now),
            statusNote: "Weather unavailable"
        )
    }

    private func fetchFromWeatherKit(location: CLLocation) async throws -> WeatherSnapshot {
        let weather = try await WeatherService.shared.weather(for: location)
        let current = weather.currentWeather
        return WeatherSnapshot(
            temperatureCelsius: current.temperature.converted(to: .celsius).value,
            conditionDescription: current.condition.description,
            symbolName: current.symbolName,
            localTimeText: Self.formatLocalTime(.now),
            statusNote: nil
        )
    }

    private static func fetchFromOpenMeteo(latitude: Double, longitude: Double) async -> WeatherSnapshot? {
        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&current=temperature_2m,weather_code"
        guard let url = URL(string: urlString) else { return nil }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 5
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }

            struct OpenMeteoResponse: Decodable {
                struct Current: Decodable {
                    let temperature_2m: Double
                    let weather_code: Int
                }
                let current: Current
            }

            let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
            let (label, symbol) = mapWMOCode(decoded.current.weather_code)
            return WeatherSnapshot(
                temperatureCelsius: decoded.current.temperature_2m,
                conditionDescription: label,
                symbolName: symbol,
                localTimeText: formatLocalTime(.now),
                statusNote: nil
            )
        } catch {
            return nil
        }
    }

    private static func mapWMOCode(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("Clear", "sun.max.fill")
        case 1, 2: return ("Partly Cloudy", "cloud.sun.fill")
        case 3: return ("Overcast", "cloud.fill")
        case 45, 48: return ("Foggy", "cloud.fog.fill")
        case 51...67: return ("Rain", "cloud.rain.fill")
        case 71...77: return ("Snow", "cloud.snow.fill")
        case 80...82: return ("Showers", "cloud.heavyrain.fill")
        case 95...99: return ("Thunderstorm", "cloud.bolt.rain.fill")
        default: return ("Weather", "cloud.sun.fill")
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
        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateLocalTime()
            }
        }
        timer.tolerance = 3.0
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

/// MainActor CoreLocation helper with authorization-change handling and a safety timeout
/// so weather requests never hang if macOS location is unavailable.
@MainActor
private final class LocationOnceFetcher: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<(CLLocation?, Bool), Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func fetchCurrentLocation() async -> (CLLocation?, Bool) {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            return (nil, true)
        }
        if let existing = manager.location {
            return (existing, false)
        }

        // Cleanly resume any prior pending continuation so we never leak one.
        finish(location: nil, denied: false)

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }

            // Safety timeout so UI never gets stuck waiting for CoreLocation.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4))
                self?.finish(location: self?.manager.location, denied: false)
            }
        }
    }

    private func finish(location: CLLocation?, denied: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: (location, denied))
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .authorized, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                self.finish(location: nil, denied: true)
            case .notDetermined:
                break
            @unknown default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        Task { @MainActor in
            self.finish(location: latest, denied: false)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let fallback = manager.location
        Task { @MainActor in
            self.finish(location: fallback, denied: false)
        }
    }
}
