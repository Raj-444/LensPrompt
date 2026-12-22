import AppKit

/// Describes the screen bounds and hardware notch geometry for a single display.
struct DisplayNotchGeometry: Equatable, Sendable {
    let screenFrame: CGRect
    let visibleFrame: CGRect
    let topSafeInset: CGFloat
    let notchRect: CGRect?

    var hasNotch: Bool {
        notchRect != nil
    }

    /// Horizontal center to align the panel against (the notch center if present, otherwise screen center).
    var anchorCenterX: CGFloat {
        notchRect?.midX ?? screenFrame.midX
    }

    init(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        topSafeInset: CGFloat,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) {
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.topSafeInset = max(0, topSafeInset)

        if topSafeInset > 0 {
            if let left = auxiliaryTopLeftArea,
               let right = auxiliaryTopRightArea,
               !left.isEmpty,
               !right.isEmpty,
               right.minX > left.maxX {
                let notchWidth = right.minX - left.maxX
                self.notchRect = CGRect(
                    x: left.maxX,
                    y: screenFrame.maxY - topSafeInset,
                    width: notchWidth,
                    height: topSafeInset
                )
            } else {
                // Fallback if safeAreaInsets.top > 0 but auxiliary areas are unavailable.
                let fallbackWidth: CGFloat = 200
                self.notchRect = CGRect(
                    x: screenFrame.midX - fallbackWidth / 2,
                    y: screenFrame.maxY - topSafeInset,
                    width: fallbackWidth,
                    height: topSafeInset
                )
            }
        } else {
            self.notchRect = nil
        }
    }

    @MainActor
    static func from(screen: NSScreen) -> DisplayNotchGeometry {
        DisplayNotchGeometry(
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            topSafeInset: screen.safeAreaInsets.top,
            auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
            auxiliaryTopRightArea: screen.auxiliaryTopRightArea
        )
    }
}
