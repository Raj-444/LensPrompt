import AppKit

/// A borderless, non-activating floating panel that sits flush with the top of the screen
/// (overlapping the MacBook hardware notch), appears on all Spaces and over full-screen apps,
/// and never steals keyboard focus.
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
        // Strictly above the menu bar (.mainMenu = 24, .statusBar = 25) so the panel
        // extends seamlessly out of the physical MacBook notch without being pushed down.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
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

    /// Prevent AppKit from clamping the panel below the menu bar so it attaches flush to the notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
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
