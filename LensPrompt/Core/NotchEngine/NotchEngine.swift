import AppKit
import Observation
import SwiftUI

/// Manages the floating notch teleprompter panel lifecycle, display detection,
/// compact/expanded sizing, manual scrolling, global hotkeys, and automatic
/// repositioning when display configuration changes.
@MainActor
@Observable
final class NotchEngine {
    let scrollEngine = ManualScrollEngine()

    private(set) var isVisible = false
    private(set) var panelSize: NotchPanelSize = .compact
    private(set) var currentGeometry: DisplayNotchGeometry?
    private(set) var currentLayout: NotchPanelLayout?

    private var panel: NotchPanel?
    private var hostingView: NSHostingView<NotchOverlayView>?
    private var screenParametersObserver: NSObjectProtocol?
    private var hotkeyManager: GlobalHotkeyManager?

    init() {
        startObservingDisplayChanges()
        setupGlobalHotkeys()
    }

    func show() {
        guard let screen = targetScreen() else { return }

        let geometry = DisplayNotchGeometry.from(screen: screen)
        let layout = NotchLayoutCalculator.layout(for: geometry, size: panelSize)
        currentGeometry = geometry
        currentLayout = layout

        if panel == nil {
            let newPanel = NotchPanel(contentRect: layout.frame)
            newPanel.onScrollWheel = { [weak self] deltaY, isPrecise in
                self?.scrollEngine.applyTrackpadScroll(deltaY: deltaY, isPrecise: isPrecise)
            }

            let view = makeOverlayView(layout: layout)
            let hosting = NSHostingView(rootView: view)
            hosting.frame = NSRect(origin: .zero, size: layout.frame.size)
            hosting.autoresizingMask = [.width, .height]
            newPanel.contentView = hosting

            self.panel = newPanel
            self.hostingView = hosting
        } else {
            updatePanel(layout: layout, animated: false)
        }

        // Order front without activating LensPrompt or stealing keyboard focus from other apps.
        panel?.orderFrontRegardless()
        isVisible = true
    }

    func hide() {
        scrollEngine.pause()
        scrollEngine.setHovering(false)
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

    func reposition(animated: Bool = false) {
        guard let screen = targetScreen() else { return }

        let geometry = DisplayNotchGeometry.from(screen: screen)
        let layout = NotchLayoutCalculator.layout(for: geometry, size: panelSize)
        currentGeometry = geometry
        currentLayout = layout

        guard panel != nil else { return }
        updatePanel(layout: layout, animated: animated)
    }

    private func targetScreen() -> NSScreen? {
        // NSScreen.screens.first is the primary display (the one with the menu bar at origin 0,0).
        NSScreen.screens.first ?? NSScreen.main
    }

    private func updatePanel(layout: NotchPanelLayout, animated: Bool) {
        hostingView?.rootView = makeOverlayView(layout: layout)
        panel?.setFrame(layout.frame, display: true, animate: animated)
    }

    private func makeOverlayView(layout: NotchPanelLayout) -> NotchOverlayView {
        NotchOverlayView(
            layout: layout,
            size: panelSize,
            scrollEngine: scrollEngine,
            onToggleSize: { [weak self] in
                self?.toggleSize(animated: true)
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
            scrollEngine.togglePlayPause()
        case .faster:
            scrollEngine.increaseSpeed()
        case .slower:
            scrollEngine.decreaseSpeed()
        case .toggleVisibility:
            toggleVisibility()
        }
    }

    private func startObservingDisplayChanges() {
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reposition(animated: false)
            }
        }
    }
}
