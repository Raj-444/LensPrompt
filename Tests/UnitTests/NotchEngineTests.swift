import AppKit
import CoreGraphics
import Testing
@testable import LensPrompt

@Suite("Notch Engine")
struct NotchEngineTests {
    // Typical 14-inch MacBook Pro display geometry (1512x982 logical points, 38pt notch).
    private let notchedGeometry = DisplayNotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
        topSafeInset: 38,
        auxiliaryTopLeftArea: CGRect(x: 0, y: 944, width: 656, height: 38),
        auxiliaryTopRightArea: CGRect(x: 856, y: 944, width: 656, height: 38)
    )

    // Typical external display without a notch (2560x1440, 24pt menu bar).
    private let nonNotchedGeometry = DisplayNotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1416),
        topSafeInset: 0,
        auxiliaryTopLeftArea: nil,
        auxiliaryTopRightArea: nil
    )

    @Test
    func detectsNotchFromSafeAreaAndAuxiliaryAreas() {
        #expect(notchedGeometry.hasNotch)
        #expect(notchedGeometry.notchRect == CGRect(x: 656, y: 944, width: 200, height: 38))
        #expect(notchedGeometry.anchorCenterX == 756)
    }

    @Test
    func detectsDisplayWithoutNotch() {
        #expect(!nonNotchedGeometry.hasNotch)
        #expect(nonNotchedGeometry.notchRect == nil)
        #expect(nonNotchedGeometry.anchorCenterX == 1280)
    }

    @Test
    func fallsBackToCenteredNotchWhenAuxiliaryAreasAreMissing() {
        let geometry = DisplayNotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
            topSafeInset: 38,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil
        )

        #expect(geometry.hasNotch)
        #expect(geometry.notchRect?.height == 38)
        #expect(geometry.notchRect?.midX == 756)
    }

    @Test
    func notchedLayoutExtendsFlushFromTopAndClearsCamera() {
        let layout = NotchLayoutCalculator.layout(for: notchedGeometry, size: .compact)

        #expect(layout.isAttachedToNotch)
        #expect(layout.frame.maxY == notchedGeometry.screenFrame.maxY)
        #expect(layout.frame.midX == notchedGeometry.anchorCenterX)
        #expect(layout.contentTopInset > notchedGeometry.topSafeInset)
        #expect(layout.topCornerRadius == 0)
        #expect(layout.bottomCornerRadius > 0)
    }

    @Test
    func nonNotchedLayoutFloatsAtTopCentreBelowMenuBar() {
        let layout = NotchLayoutCalculator.layout(for: nonNotchedGeometry, size: .compact)

        #expect(!layout.isAttachedToNotch)
        #expect(layout.frame.maxY < nonNotchedGeometry.visibleFrame.maxY)
        #expect(layout.frame.midX == nonNotchedGeometry.screenFrame.midX)
        #expect(layout.topCornerRadius > 0)
        #expect(layout.bottomCornerRadius > 0)
    }

    @Test
    func expandedSizeIsLargerThanCompactOnNotchedAndNonNotchedDisplays() {
        let notchedCompact = NotchLayoutCalculator.layout(for: notchedGeometry, size: .compact)
        let notchedExpanded = NotchLayoutCalculator.layout(for: notchedGeometry, size: .expanded)
        #expect(notchedExpanded.frame.width > notchedCompact.frame.width)
        #expect(notchedExpanded.frame.height > notchedCompact.frame.height)

        let floatingCompact = NotchLayoutCalculator.layout(for: nonNotchedGeometry, size: .compact)
        let floatingExpanded = NotchLayoutCalculator.layout(for: nonNotchedGeometry, size: .expanded)
        #expect(floatingExpanded.frame.width > floatingCompact.frame.width)
        #expect(floatingExpanded.frame.height > floatingCompact.frame.height)
    }

    @Test
    func clampsWidthOnNarrowDisplay() {
        let narrowDisplay = DisplayNotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 480, height: 800),
            visibleFrame: CGRect(x: 0, y: 0, width: 480, height: 776),
            topSafeInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil
        )

        let layout = NotchLayoutCalculator.layout(for: narrowDisplay, size: .expanded)
        #expect(layout.frame.width <= narrowDisplay.screenFrame.width - 32)
        #expect(layout.frame.minX >= narrowDisplay.screenFrame.minX + 16)
        #expect(layout.frame.maxX <= narrowDisplay.screenFrame.maxX - 16)
    }

    @Test
    @MainActor
    func notchPanelIsBorderlessNonActivatingAndVisibleOnAllSpaces() {
        let panel = NotchPanel(contentRect: CGRect(x: 0, y: 0, width: 400, height: 140))

        #expect(panel.styleMask.contains(.borderless))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(!panel.hidesOnDeactivate)
        #expect(panel.level.rawValue > NSWindow.Level.statusBar.rawValue)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        // Ensure constrainFrameRect does not clamp panel below the menu bar.
        let topRect = CGRect(x: 500, y: 780, width: 480, height: 176)
        #expect(panel.constrainFrameRect(topRect, to: nil) == topRect)
    }
}
