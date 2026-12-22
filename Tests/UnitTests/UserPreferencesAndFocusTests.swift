import Foundation
import Testing
@testable import LensPrompt

@Suite("User Preferences and Focus Mode")
@MainActor
struct UserPreferencesAndFocusTests {
    @Test
    func persistsAndRestoresPreferencesInUserDefaults() {
        let suiteName = "com.lensprompt.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.hasCompletedOnboarding)
        #expect(prefs.appTheme == .dark)
        #expect(prefs.countdownEnabled)
        #expect(prefs.highlightCurrentWord)
        #expect(prefs.dimPreviousText)
        #expect(!prefs.mirrorText)

        prefs.hasCompletedOnboarding = true
        prefs.fontFamily = .rounded
        prefs.fontSize = 24
        prefs.fontWeight = .bold
        prefs.textColorOption = .softAmber
        prefs.backgroundOpacity = 0.80
        prefs.lineSpacing = 10
        prefs.paragraphSpacing = 18
        prefs.textAlignment = .center
        prefs.mirrorText = true
        prefs.countdownEnabled = false
        prefs.defaultReadingMode = .voice
        prefs.defaultPanelSize = .expanded
        prefs.recognitionSensitivity = 0.60
        prefs.selectedMicrophoneUID = "usb-mic-123"

        // Reload from the same UserDefaults suite to verify persistence.
        let reloaded = UserPreferences(defaults: defaults)
        #expect(reloaded.hasCompletedOnboarding)
        #expect(reloaded.fontFamily == .rounded)
        #expect(reloaded.fontSize == 24)
        #expect(reloaded.fontWeight == .bold)
        #expect(reloaded.textColorOption == .softAmber)
        #expect(abs(reloaded.backgroundOpacity - 0.80) < 0.001)
        #expect(reloaded.lineSpacing == 10)
        #expect(reloaded.paragraphSpacing == 18)
        #expect(reloaded.textAlignment == .center)
        #expect(reloaded.mirrorText)
        #expect(!reloaded.countdownEnabled)
        #expect(reloaded.defaultReadingMode == .voice)
        #expect(reloaded.defaultPanelSize == .expanded)
        #expect(abs(reloaded.recognitionSensitivity - 0.60) < 0.001)
        #expect(reloaded.selectedMicrophoneUID == "usb-mic-123")

        reloaded.resetAppearanceToDefaults()
        #expect(reloaded.appTheme == .dark)
        #expect(reloaded.fontFamily == .system)
        #expect(reloaded.fontSize == 17)
        #expect(!reloaded.mirrorText)
    }

    @Test
    func focusModeTogglesCleanlyOnNotchEngine() {
        let suiteName = "com.lensprompt.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        let engine = NotchEngine(preferences: prefs)

        #expect(!engine.isFocusMode)
        engine.toggleFocusMode()
        #expect(engine.isFocusMode)
        engine.setFocusMode(false)
        #expect(!engine.isFocusMode)
    }
}
