import Foundation
import Observation
import ServiceManagement
import SwiftUI

enum PrompterFontFamily: String, CaseIterable, Identifiable, Sendable {
    case system
    case rounded
    case serif
    case monospaced

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "San Francisco"
        case .rounded: "SF Rounded"
        case .serif: "New York (Serif)"
        case .monospaced: "SF Mono"
        }
    }

    var design: Font.Design {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

enum PrompterFontWeight: String, CaseIterable, Identifiable, Sendable {
    case regular
    case medium
    case semibold
    case bold

    var id: String { rawValue }

    var label: String {
        switch self {
        case .regular: "Regular"
        case .medium: "Medium"
        case .semibold: "Semibold"
        case .bold: "Bold"
        }
    }

    var swiftUIWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

enum PrompterTextColor: String, CaseIterable, Identifiable, Sendable {
    case white
    case warmWhite
    case softAmber
    case mint

    var id: String { rawValue }

    var label: String {
        switch self {
        case .white: "Pure White"
        case .warmWhite: "Warm White"
        case .softAmber: "Soft Amber"
        case .mint: "Mint"
        }
    }

    var color: Color {
        switch self {
        case .white: Color.white
        case .warmWhite: Color(red: 0.98, green: 0.95, blue: 0.88)
        case .softAmber: Color(red: 1.0, green: 0.86, blue: 0.56)
        case .mint: Color(red: 0.72, green: 0.98, blue: 0.86)
        }
    }
}

enum PrompterTextAlignment: String, CaseIterable, Identifiable, Sendable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    var label: String {
        switch self {
        case .leading: "Left"
        case .center: "Center"
        case .trailing: "Right"
        }
    }

    var swiftUIAlignment: TextAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .leading: .topLeading
        case .center: .top
        case .trailing: .topTrailing
        }
    }
}

enum AppThemeOption: String, CaseIterable, Identifiable, Sendable {
    case dark
    case system
    case light

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dark: "Dark"
        case .system: "System"
        case .light: "Light"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .system: nil
        case .light: .light
        }
    }
}

/// Persists all LensPrompt general, appearance, voice, and onboarding preferences in UserDefaults.
@MainActor
@Observable
final class UserPreferences {
    private enum Keys {
        static let hasCompletedOnboarding = "lensprompt.hasCompletedOnboarding"
        static let launchAtLogin = "lensprompt.launchAtLogin"
        static let defaultReadingMode = "lensprompt.defaultReadingMode"
        static let defaultScrollSpeedPreset = "lensprompt.defaultScrollSpeedPreset"
        static let defaultCustomSpeed = "lensprompt.defaultCustomSpeed"
        static let defaultPanelSize = "lensprompt.defaultPanelSize"
        static let countdownEnabled = "lensprompt.countdownEnabled"

        static let appTheme = "lensprompt.appTheme"
        static let fontFamily = "lensprompt.fontFamily"
        static let fontSize = "lensprompt.fontSize"
        static let fontWeight = "lensprompt.fontWeight"
        static let textColorOption = "lensprompt.textColorOption"
        static let backgroundOpacity = "lensprompt.backgroundOpacity"
        static let lineSpacing = "lensprompt.lineSpacing"
        static let paragraphSpacing = "lensprompt.paragraphSpacing"
        static let textAlignment = "lensprompt.textAlignment"
        static let highlightCurrentWord = "lensprompt.highlightCurrentWord"
        static let dimPreviousText = "lensprompt.dimPreviousText"
        static let mirrorText = "lensprompt.mirrorText"

        static let selectedMicrophoneUID = "lensprompt.selectedMicrophoneUID"
        static let recognitionSensitivity = "lensprompt.recognitionSensitivity"
        static let speechBackend = "lensprompt.speechBackend"
        static let handGesturesEnabled = "lensprompt.handGesturesEnabled"
        static let musicModuleEnabled = "lensprompt.musicModuleEnabled"
        static let productivityModuleEnabled = "lensprompt.productivityModuleEnabled"
        static let fileShelfEnabled = "lensprompt.fileShelfEnabled"
        static let clipboardEnabled = "lensprompt.clipboardEnabled"
        static let systemMonitorEnabled = "lensprompt.systemMonitorEnabled"
        static let weatherEnabled = "lensprompt.weatherEnabled"
        static let gestureHoldDuration = "lensprompt.gestureHoldDuration"
        static let gestureCooldownDuration = "lensprompt.gestureCooldownDuration"
        static let gesturePinchAction = "lensprompt.gesturePinchAction"
        static let dailyFocusGoal = "lensprompt.dailyFocusGoal"
        static let breakRemindersEnabled = "lensprompt.breakRemindersEnabled"
    }

    private let defaults: UserDefaults

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            applyLaunchAtLogin(launchAtLogin)
        }
    }

    var defaultReadingMode: PrompterMode {
        didSet { defaults.set(defaultReadingMode.rawValue, forKey: Keys.defaultReadingMode) }
    }

    var defaultScrollSpeedPreset: ScrollSpeedPreset {
        didSet { defaults.set(defaultScrollSpeedPreset.rawValue, forKey: Keys.defaultScrollSpeedPreset) }
    }

    var defaultCustomSpeed: Double {
        didSet { defaults.set(ScrollSpeedPreset.clamp(defaultCustomSpeed), forKey: Keys.defaultCustomSpeed) }
    }

    var defaultPanelSize: NotchPanelSize {
        didSet { defaults.set(defaultPanelSize.rawValue, forKey: Keys.defaultPanelSize) }
    }

    var countdownEnabled: Bool {
        didSet { defaults.set(countdownEnabled, forKey: Keys.countdownEnabled) }
    }

    var appTheme: AppThemeOption {
        didSet { defaults.set(appTheme.rawValue, forKey: Keys.appTheme) }
    }

    var fontFamily: PrompterFontFamily {
        didSet { defaults.set(fontFamily.rawValue, forKey: Keys.fontFamily) }
    }

    var fontSize: Double {
        didSet { defaults.set(min(max(fontSize, 14), 32), forKey: Keys.fontSize) }
    }

    var fontWeight: PrompterFontWeight {
        didSet { defaults.set(fontWeight.rawValue, forKey: Keys.fontWeight) }
    }

    var textColorOption: PrompterTextColor {
        didSet { defaults.set(textColorOption.rawValue, forKey: Keys.textColorOption) }
    }

    var backgroundOpacity: Double {
        didSet { defaults.set(min(max(backgroundOpacity, 0.55), 1.0), forKey: Keys.backgroundOpacity) }
    }

    var lineSpacing: Double {
        didSet { defaults.set(min(max(lineSpacing, 2), 16), forKey: Keys.lineSpacing) }
    }

    var paragraphSpacing: Double {
        didSet { defaults.set(min(max(paragraphSpacing, 6), 24), forKey: Keys.paragraphSpacing) }
    }

    var textAlignment: PrompterTextAlignment {
        didSet { defaults.set(textAlignment.rawValue, forKey: Keys.textAlignment) }
    }

    var highlightCurrentWord: Bool {
        didSet { defaults.set(highlightCurrentWord, forKey: Keys.highlightCurrentWord) }
    }

    var dimPreviousText: Bool {
        didSet { defaults.set(dimPreviousText, forKey: Keys.dimPreviousText) }
    }

    var mirrorText: Bool {
        didSet { defaults.set(mirrorText, forKey: Keys.mirrorText) }
    }

    var selectedMicrophoneUID: String? {
        didSet { defaults.set(selectedMicrophoneUID, forKey: Keys.selectedMicrophoneUID) }
    }

    /// Alignment confidence threshold in [0.35, 0.70]. Lower values are more permissive.
    var recognitionSensitivity: Double {
        didSet { defaults.set(min(max(recognitionSensitivity, 0.35), 0.70), forKey: Keys.recognitionSensitivity) }
    }

    var speechBackend: SpeechBackend {
        didSet { defaults.set(speechBackend.rawValue, forKey: Keys.speechBackend) }
    }

    /// Optional Hand Gestures module (off by default per PRD addendum).
    var handGesturesEnabled: Bool {
        didSet { defaults.set(handGesturesEnabled, forKey: Keys.handGesturesEnabled) }
    }

    /// Optional Music module for Apple Music and Spotify (off by default per PRD addendum).
    var musicModuleEnabled: Bool {
        didSet { defaults.set(musicModuleEnabled, forKey: Keys.musicModuleEnabled) }
    }

    /// Optional Productivity module: Pomodoro + next calendar event countdown (off by default).
    var productivityModuleEnabled: Bool {
        didSet { defaults.set(productivityModuleEnabled, forKey: Keys.productivityModuleEnabled) }
    }

    /// Optional File Shelf module: holds temporary references to dropped files (off by default).
    var fileShelfEnabled: Bool {
        didSet { defaults.set(fileShelfEnabled, forKey: Keys.fileShelfEnabled) }
    }

    var clipboardEnabled: Bool {
        didSet { defaults.set(clipboardEnabled, forKey: Keys.clipboardEnabled) }
    }

    var systemMonitorEnabled: Bool {
        didSet { defaults.set(systemMonitorEnabled, forKey: Keys.systemMonitorEnabled) }
    }

    var weatherEnabled: Bool {
        didSet { defaults.set(weatherEnabled, forKey: Keys.weatherEnabled) }
    }

    var gestureHoldDuration: Double {
        didSet { defaults.set(min(max(gestureHoldDuration, 0.25), 1.0), forKey: Keys.gestureHoldDuration) }
    }

    var gestureCooldownDuration: Double {
        didSet { defaults.set(min(max(gestureCooldownDuration, 0.6), 2.5), forKey: Keys.gestureCooldownDuration) }
    }

    var gesturePinchAction: HandGestureAction {
        didSet { defaults.set(gesturePinchAction.rawValue, forKey: Keys.gesturePinchAction) }
    }

    var handGestureConfiguration: HandGestureConfiguration {
        var config = HandGestureConfiguration.default
        config.holdDuration = gestureHoldDuration
        config.cooldownDuration = gestureCooldownDuration
        config.mapping.pinch = gesturePinchAction
        return config
    }

    var dailyFocusGoal: Int {
        didSet { defaults.set(min(max(dailyFocusGoal, 1), 20), forKey: Keys.dailyFocusGoal) }
    }

    var breakRemindersEnabled: Bool {
        didSet { defaults.set(breakRemindersEnabled, forKey: Keys.breakRemindersEnabled) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        self.launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)

        self.defaultReadingMode = defaults.string(forKey: Keys.defaultReadingMode)
            .flatMap(PrompterMode.init(rawValue:)) ?? .manual
        self.defaultScrollSpeedPreset = defaults.string(forKey: Keys.defaultScrollSpeedPreset)
            .flatMap(ScrollSpeedPreset.init(rawValue:)) ?? .normal
        let storedCustomSpeed = defaults.object(forKey: Keys.defaultCustomSpeed) as? Double
        self.defaultCustomSpeed = ScrollSpeedPreset.clamp(storedCustomSpeed ?? 48)
        self.defaultPanelSize = defaults.string(forKey: Keys.defaultPanelSize)
            .flatMap(NotchPanelSize.init(rawValue:)) ?? .compact
        self.countdownEnabled = (defaults.object(forKey: Keys.countdownEnabled) as? Bool) ?? true

        self.appTheme = defaults.string(forKey: Keys.appTheme)
            .flatMap(AppThemeOption.init(rawValue:)) ?? .dark
        self.fontFamily = defaults.string(forKey: Keys.fontFamily)
            .flatMap(PrompterFontFamily.init(rawValue:)) ?? .system
        let storedFontSize = defaults.object(forKey: Keys.fontSize) as? Double
        self.fontSize = min(max(storedFontSize ?? 17, 14), 32)
        self.fontWeight = defaults.string(forKey: Keys.fontWeight)
            .flatMap(PrompterFontWeight.init(rawValue:)) ?? .medium
        self.textColorOption = defaults.string(forKey: Keys.textColorOption)
            .flatMap(PrompterTextColor.init(rawValue:)) ?? .white
        let storedOpacity = defaults.object(forKey: Keys.backgroundOpacity) as? Double
        self.backgroundOpacity = min(max(storedOpacity ?? 0.96, 0.55), 1.0)
        let storedLineSpacing = defaults.object(forKey: Keys.lineSpacing) as? Double
        self.lineSpacing = min(max(storedLineSpacing ?? 6, 2), 16)
        let storedParagraphSpacing = defaults.object(forKey: Keys.paragraphSpacing) as? Double
        self.paragraphSpacing = min(max(storedParagraphSpacing ?? 12, 6), 24)
        self.textAlignment = defaults.string(forKey: Keys.textAlignment)
            .flatMap(PrompterTextAlignment.init(rawValue:)) ?? .leading
        self.highlightCurrentWord = (defaults.object(forKey: Keys.highlightCurrentWord) as? Bool) ?? true
        self.dimPreviousText = (defaults.object(forKey: Keys.dimPreviousText) as? Bool) ?? true
        self.mirrorText = defaults.bool(forKey: Keys.mirrorText)

        self.selectedMicrophoneUID = defaults.string(forKey: Keys.selectedMicrophoneUID)
        let storedSensitivity = defaults.object(forKey: Keys.recognitionSensitivity) as? Double
        self.recognitionSensitivity = min(max(storedSensitivity ?? 0.50, 0.35), 0.70)
        self.speechBackend = defaults.string(forKey: Keys.speechBackend)
            .flatMap(SpeechBackend.init(rawValue:)) ?? .siriDictation
        self.handGesturesEnabled = defaults.bool(forKey: Keys.handGesturesEnabled)
        self.musicModuleEnabled = defaults.bool(forKey: Keys.musicModuleEnabled)
        self.productivityModuleEnabled = defaults.bool(forKey: Keys.productivityModuleEnabled)
        self.fileShelfEnabled = defaults.bool(forKey: Keys.fileShelfEnabled)
        self.clipboardEnabled = defaults.bool(forKey: Keys.clipboardEnabled)
        self.systemMonitorEnabled = defaults.bool(forKey: Keys.systemMonitorEnabled)
        self.weatherEnabled = defaults.bool(forKey: Keys.weatherEnabled)
        let storedHold = defaults.object(forKey: Keys.gestureHoldDuration) as? Double
        self.gestureHoldDuration = min(max(storedHold ?? 0.45, 0.25), 1.0)
        let storedCooldown = defaults.object(forKey: Keys.gestureCooldownDuration) as? Double
        self.gestureCooldownDuration = min(max(storedCooldown ?? 1.20, 0.6), 2.5)
        self.gesturePinchAction = defaults.string(forKey: Keys.gesturePinchAction)
            .flatMap(HandGestureAction.init(rawValue:)) ?? .toggleFocusMode
        let storedGoal = defaults.object(forKey: Keys.dailyFocusGoal) as? Int
        self.dailyFocusGoal = min(max(storedGoal ?? 4, 1), 20)
        self.breakRemindersEnabled = (defaults.object(forKey: Keys.breakRemindersEnabled) as? Bool) ?? true
    }

    func resetAppearanceToDefaults() {
        appTheme = .dark
        fontFamily = .system
        fontSize = 17
        fontWeight = .medium
        textColorOption = .white
        backgroundOpacity = 0.96
        lineSpacing = 6
        paragraphSpacing = 12
        textAlignment = .leading
        highlightCurrentWord = true
        dimPreviousText = true
        mirrorText = false
    }

    func prompterFont(for size: NotchPanelSize) -> Font {
        let adjustedSize = size == .compact ? fontSize : fontSize + 2
        return .system(
            size: adjustedSize,
            weight: fontWeight.swiftUIWeight,
            design: fontFamily.design
        )
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        // Avoid modifying system login items when running under unit tests.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Registration requires a properly signed app bundle; ignore in ad-hoc debug runs.
        }
    }
}
