import Foundation
import Testing
@testable import LensPrompt

@Suite("Weather and Reminders")
@MainActor
struct WeatherAndRemindersTests {
    @Test
    func weatherModuleIsOffByDefaultAndStopsTimersWhenDisabled() {
        let suiteName = "com.lensprompt.weather.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.weatherEnabled)

        let weather = WeatherEngine()
        #expect(!weather.isTimerActive)
        #expect(!weather.snapshot.localTimeText.isEmpty)

        weather.setPrompterVisible(true)
        weather.setEnabled(true)
        #expect(weather.isTimerActive)

        weather.setPrompterReading(true)
        #expect(!weather.isTimerActive)

        weather.setEnabled(false)
        #expect(!weather.isTimerActive)
    }

    @Test
    func weatherSnapshotFormatsTemperatureCleanly() {
        let withTemp = WeatherSnapshot(
            temperatureCelsius: 26.6,
            conditionDescription: "Clear",
            symbolName: "sun.max.fill",
            localTimeText: "1:05 AM",
            statusNote: nil
        )
        #expect(withTemp.formattedTemperature == "27°C")

        let noTemp = WeatherSnapshot(
            temperatureCelsius: nil,
            conditionDescription: "Local Time",
            symbolName: "clock.fill",
            localTimeText: "1:05 AM",
            statusNote: "Offline"
        )
        #expect(noTemp.formattedTemperature == nil)
    }
}
