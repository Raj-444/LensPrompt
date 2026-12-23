import AppKit
import Observation
import SwiftData
import SwiftUI

/// Manages the floating notch teleprompter panel lifecycle, display detection,
/// compact/expanded sizing, Focus Mode, manual scrolling, voice tracking,
/// global hotkeys, and automatic repositioning when display configuration changes.
@MainActor
@Observable
final class NotchEngine {
    let preferences: UserPreferences
    let eventCoordinator = EventCoordinator()
    let moduleRegistry: ModuleRegistry
    let scrollEngine = ManualScrollEngine()
    let voiceTrackingEngine = VoiceTrackingEngine()
    let handGestureEngine = HandGestureEngine()
    let musicEngine = MusicEngine()
    let productivityEngine = ProductivityEngine()
    let fileShelfEngine = FileShelfEngine()
    let clipboardEngine = ClipboardManagerEngine()
    let systemMonitorEngine = SystemMonitorEngine()
    let weatherEngine = WeatherEngine()

    private(set) var isVisible = false
    private(set) var isFocusMode = false
    private(set) var isDetachedFromNotch = false
    private(set) var panelSize: NotchPanelSize
    private(set) var prompterMode: PrompterMode
    private(set) var currentGeometry: DisplayNotchGeometry?
    private(set) var currentLayout: NotchPanelLayout?
    private(set) var activeScriptID: UUID?
    private(set) var activeScriptTitle: String?
    private(set) var activeScriptText: String = NotchOverlayView.defaultSampleScript

    private var panel: NotchPanel?
    private var hostingView: NSHostingView<NotchOverlayView>?
    private var screenParametersObserver: NSObjectProtocol?
    private var willTerminateObserver: NSObjectProtocol?
    private var panelDidMoveObserver: NSObjectProtocol?
    private var customTopCenter: NSPoint?
    private var isProgrammaticallyMoving = false
    private var hotkeyManager: GlobalHotkeyManager?
    private var onPersistReadingPosition: ((Double) -> Void)?

    init(preferences: UserPreferences = UserPreferences()) {
        self.preferences = preferences
        self.moduleRegistry = ModuleRegistry(eventCoordinator: eventCoordinator)
        self.panelSize = preferences.defaultPanelSize
        self.prompterMode = preferences.defaultReadingMode

        moduleRegistry.register(handGestureEngine)
        moduleRegistry.register(musicEngine)
        moduleRegistry.register(productivityEngine)
        moduleRegistry.register(fileShelfEngine)
        moduleRegistry.register(clipboardEngine)
        moduleRegistry.register(systemMonitorEngine)
        moduleRegistry.register(weatherEngine)

        applyPreferences()
        voiceTrackingEngine.loadScript(activeScriptText)
        voiceTrackingEngine.onMicrophoneSelected = { [weak preferences] device in
            preferences?.selectedMicrophoneUID = device.uid
        }
        scrollEngine.onReadingPositionChanged = { [weak self] offset in
            self?.onPersistReadingPosition?(Double(offset))
        }
        handGestureEngine.onGestureAction = { [weak self] action in
            self?.handleHandGesture(action)
        }
        startObservingSystemEvents()
        setupGlobalHotkeys()
    }

    func applyPreferences() {
        scrollEngine.isCountdownEnabled = preferences.countdownEnabled
        scrollEngine.selectSpeedPreset(preferences.defaultScrollSpeedPreset)
        if preferences.defaultScrollSpeedPreset == .custom {
            scrollEngine.setCustomSpeed(preferences.defaultCustomSpeed)
        }
        voiceTrackingEngine.updateAlignmentSensitivity(preferences.recognitionSensitivity)
        voiceTrackingEngine.setSpeechBackend(preferences.speechBackend)
        voiceTrackingEngine.applyPreferredMicrophone(uid: preferences.selectedMicrophoneUID)
        handGestureEngine.updateConfiguration(preferences.handGestureConfiguration)
        moduleRegistry.setEnabled(preferences.handGesturesEnabled, for: .handGestures)
        moduleRegistry.setEnabled(preferences.musicModuleEnabled, for: .music)
        moduleRegistry.setEnabled(preferences.productivityModuleEnabled, for: .productivity)
        moduleRegistry.setEnabled(preferences.fileShelfEnabled, for: .fileShelf)
        moduleRegistry.setEnabled(preferences.clipboardEnabled, for: .clipboard)
        moduleRegistry.setEnabled(preferences.systemMonitorEnabled, for: .systemMonitor)
        moduleRegistry.setEnabled(preferences.weatherEnabled, for: .weather)
    }

    func setHandGesturesEnabled(_ enabled: Bool) {
        preferences.handGesturesEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .handGestures)
        reposition(animated: true)
    }

    func setMusicModuleEnabled(_ enabled: Bool) {
        preferences.musicModuleEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .music)
        reposition(animated: true)
    }

    func setProductivityModuleEnabled(_ enabled: Bool) {
        preferences.productivityModuleEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .productivity)
        reposition(animated: true)
    }

    func setFileShelfEnabled(_ enabled: Bool) {
        preferences.fileShelfEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .fileShelf)
        reposition(animated: true)
    }

    func setClipboardEnabled(_ enabled: Bool) {
        preferences.clipboardEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .clipboard)
        reposition(animated: true)
    }

    func setSystemMonitorEnabled(_ enabled: Bool) {
        preferences.systemMonitorEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .systemMonitor)
        reposition(animated: true)
    }

    func setWeatherEnabled(_ enabled: Bool) {
        preferences.weatherEnabled = enabled
        moduleRegistry.setEnabled(enabled, for: .weather)
        reposition(animated: true)
    }

    func setPrompterMode(_ mode: PrompterMode) {
        guard prompterMode != mode else { return }

        if prompterMode == .voice {
            voiceTrackingEngine.stopTracking()
        } else {
            scrollEngine.pause()
        }

        prompterMode = mode

        if mode == .voice {
            voiceTrackingEngine.refreshMicrophones()
            voiceTrackingEngine.checkModelStatus()
        }

        refreshOverlayContent()
    }

    func setFocusMode(_ enabled: Bool) {
        guard isFocusMode != enabled else { return }
        isFocusMode = enabled
        moduleRegistry.handleFocusModeChanged(enabled)
        reposition(animated: true)
    }

    func toggleFocusMode() {
        setFocusMode(!isFocusMode)
    }

    func startPrompter(for script: Script, in context: ModelContext) {
        persistCurrentReadingPosition()
        ScriptStorageService.markOpened(script, in: context)

        let trimmed = script.body.trimmingCharacters(in: .whitespacesAndNewlines)
        activeScriptID = script.id
        activeScriptTitle = script.title
        activeScriptText = trimmed.isEmpty ? NotchOverlayView.defaultSampleScript : script.body
        onPersistReadingPosition = { [weak script] offset in
            guard let script else { return }
            ScriptStorageService.saveReadingPosition(offset, for: script, in: context)
        }

        scrollEngine.isCountdownEnabled = preferences.countdownEnabled
        scrollEngine.prepareForScript(restoringOffset: CGFloat(script.savedScrollOffset))
        voiceTrackingEngine.loadScript(activeScriptText)
        show()
    }

    func syncActiveScriptBody(for script: Script) {
        guard activeScriptID == script.id else { return }
        let trimmed = script.body.trimmingCharacters(in: .whitespacesAndNewlines)
        activeScriptTitle = script.title
        activeScriptText = trimmed.isEmpty ? NotchOverlayView.defaultSampleScript : script.body
        voiceTrackingEngine.loadScript(activeScriptText)
        refreshOverlayContent()
    }

    func clearActiveScriptIfDeleted(id: UUID) {
        guard activeScriptID == id else { return }
        voiceTrackingEngine.stopTracking()
        onPersistReadingPosition = nil
        activeScriptID = nil
        activeScriptTitle = nil
        activeScriptText = NotchOverlayView.defaultSampleScript
        scrollEngine.prepareForScript(restoringOffset: 0)
        voiceTrackingEngine.loadScript(activeScriptText)
        refreshOverlayContent()
    }

    func show() {
        guard let screen = targetScreen() else { return }

        let geometry = DisplayNotchGeometry.from(screen: screen)
        let layout = NotchLayoutCalculator.layout(
            for: geometry,
            size: panelSize,
            extraHeight: activeModuleExtraHeight
        )
        currentGeometry = geometry
        currentLayout = layout

        if panel == nil {
            let newPanel = NotchPanel(contentRect: layout.frame)
            newPanel.onScrollWheel = { [weak self] deltaY, isPrecise in
                guard let self, self.prompterMode == .manual else { return }
                self.scrollEngine.applyTrackpadScroll(deltaY: deltaY, isPrecise: isPrecise)
            }

            let view = makeOverlayView(layout: layout)
            let hosting = NSHostingView(rootView: view)
            hosting.frame = NSRect(origin: .zero, size: layout.frame.size)
            hosting.autoresizingMask = [.width, .height]
            newPanel.contentView = hosting

            self.panel = newPanel
            self.hostingView = hosting
            observePanelMovement(newPanel)
        } else {
            updatePanel(layout: layout, animated: false)
        }

        // Order front without activating LensPrompt or stealing keyboard focus from other apps.
        panel?.orderFrontRegardless()
        isVisible = true
        handGestureEngine.setPrompterVisible(true)
        musicEngine.setPrompterVisible(true)
        productivityEngine.setPrompterVisible(true)
        systemMonitorEngine.setPrompterVisible(true)
        weatherEngine.setPrompterVisible(true)
        eventCoordinator.post(.prompterVisibilityChanged(true))
    }

    func hide() {
        persistCurrentReadingPosition()
        scrollEngine.pause()
        scrollEngine.setHovering(false)
        voiceTrackingEngine.stopTracking()
        handGestureEngine.setPrompterVisible(false)
        musicEngine.setPrompterVisible(false)
        productivityEngine.setPrompterVisible(false)
        systemMonitorEngine.setPrompterVisible(false)
        weatherEngine.setPrompterVisible(false)
        eventCoordinator.post(.prompterVisibilityChanged(false))
        panel?.orderOut(nil)
        isVisible = false
    }

    func toggleVisibility() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func setSize(_ newSize: NotchPanelSize, animated: Bool = true) {
        guard panelSize != newSize else { return }
        panelSize = newSize
        reposition(animated: animated)
    }

    func toggleSize(animated: Bool = true) {
        setSize(panelSize.toggled, animated: animated)
    }

    func snapToNotch(animated: Bool = true) {
        isDetachedFromNotch = false
        customTopCenter = nil
        reposition(animated: animated)
    }

    func reposition(animated: Bool = false) {
        guard let screen = targetScreen() else { return }

        let geometry = DisplayNotchGeometry.from(screen: screen)
        let layout = NotchLayoutCalculator.layout(
            for: geometry,
            size: panelSize,
            extraHeight: activeModuleExtraHeight
        )
        currentGeometry = geometry
        currentLayout = layout

        guard panel != nil else { return }
        updatePanel(layout: layout, animated: animated)
    }

    private var activeModuleExtraHeight: CGFloat {
        // Single-active-widget rule: only ONE visual module strip displays in the notch at a time.
        moduleRegistry.activeNotchWidget != nil ? 44 : 0
    }

    private func persistCurrentReadingPosition() {
        onPersistReadingPosition?(Double(scrollEngine.scrollOffset))
    }

    private func refreshOverlayContent() {
        if let layout = currentLayout {
            hostingView?.rootView = makeOverlayView(layout: layout)
        }
    }

    private func targetScreen() -> NSScreen? {
        // NSScreen.screens.first is the primary display (the one with the menu bar at origin 0,0).
        NSScreen.screens.first ?? NSScreen.main
    }

    private func updatePanel(layout: NotchPanelLayout, animated: Bool) {
        let targetFrame: NSRect
        if isDetachedFromNotch, let topCenter = customTopCenter {
            let size = layout.frame.size
            let originX = topCenter.x - size.width / 2
            let originY = topCenter.y - size.height
            targetFrame = NSRect(x: originX, y: originY, width: size.width, height: size.height)
        } else {
            targetFrame = layout.frame
        }

        hostingView?.rootView = makeOverlayView(layout: layout)
        isProgrammaticallyMoving = true
        panel?.setFrame(targetFrame, display: true, animate: animated)
        isProgrammaticallyMoving = false
    }

    private func observePanelMovement(_ panel: NotchPanel) {
        if let panelDidMoveObserver {
            NotificationCenter.default.removeObserver(panelDidMoveObserver)
        }
        panelDidMoveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePanelDidMove()
            }
        }
    }

    private func handlePanelDidMove() {
        guard !isProgrammaticallyMoving, let panel, let layout = currentLayout else { return }

        let currentTopCenter = NSPoint(x: panel.frame.midX, y: panel.frame.maxY)
        let notchTopCenter = NSPoint(x: layout.frame.midX, y: layout.frame.maxY)
        let dx = currentTopCenter.x - notchTopCenter.x
        let dy = currentTopCenter.y - notchTopCenter.y
        let distance = hypot(dx, dy)

        if distance <= 22 && layout.isAttachedToNotch && NSEvent.pressedMouseButtons == 0 {
            if isDetachedFromNotch {
                snapToNotch(animated: true)
            }
        } else if distance > 22 {
            customTopCenter = currentTopCenter
            if !isDetachedFromNotch {
                isDetachedFromNotch = true
                refreshOverlayContent()
            }
        }
    }

    private func makeOverlayView(layout: NotchPanelLayout) -> NotchOverlayView {
        NotchOverlayView(
            layout: layout,
            size: panelSize,
            prompterMode: prompterMode,
            isFocusMode: isFocusMode,
            isDetachedFromNotch: isDetachedFromNotch,
            scriptID: activeScriptID,
            scriptText: activeScriptText,
            preferences: preferences,
            moduleRegistry: moduleRegistry,
            scrollEngine: scrollEngine,
            voiceTrackingEngine: voiceTrackingEngine,
            handGestureEngine: handGestureEngine,
            musicEngine: musicEngine,
            productivityEngine: productivityEngine,
            fileShelfEngine: fileShelfEngine,
            clipboardEngine: clipboardEngine,
            systemMonitorEngine: systemMonitorEngine,
            weatherEngine: weatherEngine,
            onSelectMode: { [weak self] mode in
                self?.setPrompterMode(mode)
            },
            onToggleFocusMode: { [weak self] in
                self?.toggleFocusMode()
            },
            onToggleSize: { [weak self] in
                self?.toggleSize(animated: true)
            },
            onSnapToNotch: { [weak self] in
                self?.snapToNotch(animated: true)
            },
            onClose: { [weak self] in
                self?.hide()
            },
            onReadingStateChanged: { [weak self] isReading in
                self?.moduleRegistry.handleRecordingStateChanged(isRecording: isReading)
                self?.reposition(animated: true)
            }
        )
    }

    private func setupGlobalHotkeys() {
        hotkeyManager = GlobalHotkeyManager { [weak self] action in
            self?.handleGlobalHotkey(action)
        }
    }

    private func handleGlobalHotkey(_ action: GlobalHotkeyAction) {
        switch action {
        case .playPause:
            if !isVisible {
                show()
            }
            if prompterMode == .voice {
                voiceTrackingEngine.toggleTracking()
            } else {
                scrollEngine.togglePlayPause()
            }
        case .faster:
            scrollEngine.increaseSpeed()
        case .slower:
            scrollEngine.decreaseSpeed()
        case .toggleVisibility:
            toggleVisibility()
        case .toggleFocusMode:
            if !isVisible {
                show()
            }
            toggleFocusMode()
        }
    }

    private func handleHandGesture(_ action: HandGestureAction) {
        eventCoordinator.post(.gestureDetected(action))
        switch action {
        case .playPause:
            if prompterMode == .voice {
                voiceTrackingEngine.toggleTracking()
            } else {
                scrollEngine.togglePlayPause()
            }
        case .previousSection:
            if prompterMode == .voice {
                voiceTrackingEngine.jumpToPreviousParagraph()
            } else {
                scrollEngine.jumpToPreviousSection()
            }
        case .nextSection:
            if prompterMode == .voice {
                voiceTrackingEngine.jumpToNextParagraph()
            } else {
                scrollEngine.jumpToNextSection()
            }
        case .faster:
            scrollEngine.increaseSpeed()
        case .slower:
            scrollEngine.decreaseSpeed()
        case .toggleFocusMode:
            toggleFocusMode()
        case .hideOverlay:
            hide()
        }
    }

    private func startObservingSystemEvents() {
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.eventCoordinator.post(.displayChanged)
                self?.reposition(animated: false)
            }
        }

        willTerminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.persistCurrentReadingPosition()
                self?.voiceTrackingEngine.stopTracking()
                self?.moduleRegistry.stopAllModules()
            }
        }
    }
}
