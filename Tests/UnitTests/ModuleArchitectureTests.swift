import Foundation
import Testing
@testable import LensPrompt

@MainActor
private final class SpyModule: LensPromptModule {
    let moduleID: ModuleIdentifier
    var isEnabled = false
    var stopCount = 0

    init(id: ModuleIdentifier) {
        self.moduleID = id
    }

    func setModuleEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    func stopModuleWork() {
        stopCount += 1
    }
}

@Suite("Module Architecture and Event Coordinator")
@MainActor
struct ModuleArchitectureTests {
    @Test
    func eventCoordinatorDeliversAndUnsubscribesCleanly() {
        let coordinator = EventCoordinator()
        var received: [AppInteractionEvent] = []

        let token = coordinator.subscribe { event in
            received.append(event)
        }

        coordinator.post(.recordingStarted)
        coordinator.post(.displayChanged)
        #expect(received == [.recordingStarted, .displayChanged])

        coordinator.unsubscribe(token)
        coordinator.post(.recordingStopped)
        #expect(received.count == 2)
        #expect(coordinator.recentEvents.last == .recordingStopped)
    }

    @Test
    func moduleRegistryManagesLifecycleAndSingleActiveNotchWidget() {
        let coordinator = EventCoordinator()
        let registry = ModuleRegistry(eventCoordinator: coordinator)

        let music = SpyModule(id: .music)
        let productivity = SpyModule(id: .productivity)
        let fileShelf = SpyModule(id: .fileShelf)
        let gestures = SpyModule(id: .handGestures)

        registry.register(music)
        registry.register(productivity)
        registry.register(fileShelf)
        registry.register(gestures)

        #expect(registry.activeNotchWidget == nil)
        #expect(registry.enabledNotchWidgets.isEmpty)

        // Enabling Hand Gestures does not take the visual notch widget slot.
        registry.setEnabled(true, for: .handGestures)
        #expect(gestures.isEnabled)
        #expect(registry.activeNotchWidget == nil)

        // Enabling Music activates Music as the single notch widget.
        registry.setEnabled(true, for: .music)
        #expect(registry.activeNotchWidget == .music)

        // Enabling Productivity makes Productivity the active widget, still only ONE shown.
        registry.setEnabled(true, for: .productivity)
        #expect(registry.activeNotchWidget == .productivity)
        #expect(registry.enabledNotchWidgets.count == 2)

        // User switches back to Music.
        registry.selectActiveNotchWidget(.music)
        #expect(registry.activeNotchWidget == .music)

        // Disabling Music stops its work and falls back to Productivity.
        registry.setEnabled(false, for: .music)
        #expect(!music.isEnabled)
        #expect(music.stopCount == 1)
        #expect(registry.activeNotchWidget == .productivity)
    }

    @Test
    func recordingWorkflowHidesAndRestoresActiveWidget() {
        let coordinator = EventCoordinator()
        let registry = ModuleRegistry(eventCoordinator: coordinator)

        registry.setEnabled(true, for: .music)
        registry.setEnabled(true, for: .fileShelf)
        registry.selectActiveNotchWidget(.music)
        #expect(registry.activeNotchWidget == .music)

        // Starting recording hides notch widgets immediately.
        registry.handleRecordingStateChanged(isRecording: true)
        #expect(registry.activeNotchWidget == nil)
        #expect(coordinator.recentEvents.last == .recordingStarted)

        // Stopping recording restores the exact previous widget (.music).
        registry.handleRecordingStateChanged(isRecording: false)
        #expect(registry.activeNotchWidget == .music)
        #expect(coordinator.recentEvents.last == .recordingStopped)
    }

    @Test
    func fileDropActivatesFileShelfOnlyWhenEnabled() {
        let coordinator = EventCoordinator()
        let registry = ModuleRegistry(eventCoordinator: coordinator)
        let sampleURL = URL(fileURLWithPath: "/tmp/demo.txt")

        registry.setEnabled(true, for: .music)
        registry.handleFilesDropped([sampleURL])
        #expect(registry.activeNotchWidget == .music)

        registry.setEnabled(true, for: .fileShelf)
        registry.selectActiveNotchWidget(.music)
        registry.handleFilesDropped([sampleURL])
        #expect(registry.activeNotchWidget == .fileShelf)
    }
}
