import AppKit

/// A borderless, non-activating floating panel that sits above normal windows,
/// appears on all Spaces and over full-screen apps, and never steals keyboard focus.
final class NotchPanel: NSPanel {
    var onScrollWheel: ((_ deltaY: CGFloat, _ isPrecise: Bool) -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        level = .statusBar
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = false
        isMovableByWindowBackground = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .none
    }

    /// Never allow the panel to become the key window so keyboard focus stays in the active app.
    override var canBecomeKey: Bool {
        false
    }

    /// Never allow the panel to become the main window.
    override var canBecomeMain: Bool {
        false
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, let onScrollWheel {
            onScrollWheel(event.scrollingDeltaY, event.hasPreciseScrollingDeltas)
            return
        }
        super.sendEvent(event)
    }
}
