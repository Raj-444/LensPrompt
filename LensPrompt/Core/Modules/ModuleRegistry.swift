import Foundation
import Observation

/// Manages optional module lifecycles and enforces the single-active-widget notch priority rule:
/// - Disabled modules are stopped and consume zero background resources.
/// - Only ONE visual module widget is displayed in the notch at a time.
/// - Starting recording or Focus Mode hides widgets immediately and restores the previous widget afterward.
@MainActor
@Observable
final class ModuleRegistry {
    private(set) var enabledModules: Set<ModuleIdentifier> = []
    private(set) var preferredNotchWidget: ModuleIdentifier?
    private(set) var isRecording = false
    private(set) var isFocusMode = false

    private var registeredModules: [ModuleIdentifier: any LensPromptModule] = [:]
    private var widgetBeforeRecording: ModuleIdentifier?
    private let eventCoordinator: EventCoordinator

    /// Enabled modules that render a visual widget inside the notch, ordered by priority.
    var enabledNotchWidgets: [ModuleIdentifier] {
        enabledModules
            .filter(\.hasNotchWidget)
            .sorted { $0.defaultPriority > $1.defaultPriority }
    }

    /// The single visual widget currently allowed to render in the notch (nil while reading or in Focus Mode).
    var activeNotchWidget: ModuleIdentifier? {
        guard !isRecording && !isFocusMode else { return nil }
        if let preferred = preferredNotchWidget,
           preferred.hasNotchWidget,
           enabledModules.contains(preferred) {
            return preferred
        }
        return enabledNotchWidgets.first
    }

    init(eventCoordinator: EventCoordinator) {
        self.eventCoordinator = eventCoordinator
    }

    func register(_ module: any LensPromptModule) {
        registeredModules[module.moduleID] = module
    }

    func isEnabled(_ id: ModuleIdentifier) -> Bool {
        enabledModules.contains(id)
    }

    func setEnabled(_ enabled: Bool, for id: ModuleIdentifier) {
        if enabled {
            let inserted = enabledModules.insert(id).inserted
            registeredModules[id]?.setModuleEnabled(true)
            if id.hasNotchWidget {
                preferredNotchWidget = id
            }
            if inserted {
                eventCoordinator.post(.moduleEnabled(id))
            }
        } else {
            let removed = enabledModules.remove(id) != nil
            registeredModules[id]?.setModuleEnabled(false)
            registeredModules[id]?.stopModuleWork()
            if preferredNotchWidget == id {
                preferredNotchWidget = enabledNotchWidgets.first
            }
            if removed {
                eventCoordinator.post(.moduleDisabled(id))
            }
        }
    }

    func selectActiveNotchWidget(_ id: ModuleIdentifier) {
        guard id.hasNotchWidget, enabledModules.contains(id) else { return }
        preferredNotchWidget = id
    }

    func handleRecordingStateChanged(isRecording: Bool) {
        guard self.isRecording != isRecording else { return }
        if isRecording {
            widgetBeforeRecording = activeNotchWidget
            self.isRecording = true
            eventCoordinator.post(.recordingStarted)
        } else {
            self.isRecording = false
            if let previous = widgetBeforeRecording, enabledModules.contains(previous) {
                preferredNotchWidget = previous
            }
            widgetBeforeRecording = nil
            eventCoordinator.post(.recordingStopped)
        }
    }

    func handleFocusModeChanged(_ enabled: Bool) {
        guard isFocusMode != enabled else { return }
        isFocusMode = enabled
        eventCoordinator.post(.focusModeChanged(enabled))
    }

    func handleFilesDropped(_ urls: [URL]) {
        guard enabledModules.contains(.fileShelf), !urls.isEmpty else { return }
        preferredNotchWidget = .fileShelf
        eventCoordinator.post(.filesDropped(urls))
    }

    func stopAllModules() {
        for module in registeredModules.values {
            module.stopModuleWork()
        }
    }
}
