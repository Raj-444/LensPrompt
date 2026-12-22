import Foundation

/// Identifies every optional module in LensPrompt.
/// Teleprompter is the core and is always available; optional modules are off by default.
enum ModuleIdentifier: String, CaseIterable, Identifiable, Hashable, Sendable {
    case handGestures
    case music
    case productivity
    case fileShelf
    case clipboard
    case systemMonitor
    case weather

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .handGestures: "Hand Gestures"
        case .music: "Music Controls"
        case .productivity: "Productivity"
        case .fileShelf: "File Shelf"
        case .clipboard: "Clipboard"
        case .systemMonitor: "System Monitor"
        case .weather: "Weather & Time"
        }
    }

    var systemImage: String {
        switch self {
        case .handGestures: "hand.raised.fill"
        case .music: "music.note"
        case .productivity: "timer"
        case .fileShelf: "tray.and.arrow.down.fill"
        case .clipboard: "doc.on.clipboard"
        case .systemMonitor: "cpu"
        case .weather: "cloud.sun.fill"
        }
    }

    /// Whether this module displays a visual widget strip inside the notch panel.
    var hasNotchWidget: Bool {
        switch self {
        case .handGestures: false
        case .music, .productivity, .fileShelf, .clipboard, .systemMonitor, .weather: true
        }
    }

    /// Default display priority when multiple notch widgets are enabled (higher wins).
    var defaultPriority: Int {
        switch self {
        case .productivity: 60
        case .music: 50
        case .fileShelf: 40
        case .clipboard: 30
        case .systemMonitor: 20
        case .weather: 10
        case .handGestures: 0
        }
    }
}

/// Centralized events dispatched across LensPrompt's Smart Interaction System.
enum AppInteractionEvent: Equatable, Sendable {
    case recordingStarted
    case recordingStopped
    case focusModeChanged(Bool)
    case prompterVisibilityChanged(Bool)
    case moduleEnabled(ModuleIdentifier)
    case moduleDisabled(ModuleIdentifier)
    case gestureDetected(HandGestureAction)
    case filesDropped([URL])
    case displayChanged
}

/// Common lifecycle interface for optional modules.
@MainActor
protocol LensPromptModule: AnyObject {
    var moduleID: ModuleIdentifier { get }
    func setModuleEnabled(_ enabled: Bool)
    func stopModuleWork()
}
