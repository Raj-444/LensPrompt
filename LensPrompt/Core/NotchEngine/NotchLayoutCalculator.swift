import CoreGraphics

enum NotchPanelSize: String, CaseIterable, Equatable, Sendable {
    case compact
    case expanded

    var label: String {
        switch self {
        case .compact: "Compact"
        case .expanded: "Expanded"
        }
    }

    var toggled: NotchPanelSize {
        switch self {
        case .compact: .expanded
        case .expanded: .compact
        }
    }
}

struct NotchPanelLayout: Equatable, Sendable {
    let frame: CGRect
    let isAttachedToNotch: Bool
    /// Exact width of the physical hardware notch (0 on non-notch displays).
    let notchWidth: CGFloat
    /// Exact height of the physical hardware notch / menu bar safe inset (0 on non-notch displays).
    let notchHeight: CGFloat
    /// Top padding inside the panel so text starts just below the camera housing.
    let contentTopInset: CGFloat
    let bottomCornerRadius: CGFloat
    let topCornerRadius: CGFloat
}

enum NotchLayoutCalculator {
    private static let horizontalScreenPadding: CGFloat = 16
    private static let floatingTopMargin: CGFloat = 12
    private static let cameraClearance: CGFloat = 10
    private static let floatingContentTopInset: CGFloat = 14

    private static let compactWidth: CGFloat = 480
    private static let expandedWidth: CGFloat = 640

    private static let compactContentHeight: CGFloat = 132
    private static let expandedContentHeight: CGFloat = 264

    static func layout(
        for geometry: DisplayNotchGeometry,
        size: NotchPanelSize,
        extraHeight: CGFloat = 0
    ) -> NotchPanelLayout {
        let baseWidth: CGFloat = switch size {
        case .compact: compactWidth
        case .expanded: expandedWidth
        }

        let baseContentHeight: CGFloat = switch size {
        case .compact: compactContentHeight
        case .expanded: expandedContentHeight
        }
        let contentHeight = baseContentHeight + max(0, extraHeight)

        let maxAllowedWidth = max(260, geometry.screenFrame.width - horizontalScreenPadding * 2)

        if let notchRect = geometry.notchRect {
            // Leave generous wings on both sides of the physical camera notch.
            let minimumNotchExtensionWidth = notchRect.width + (size == .compact ? 220 : 340)
            let width = min(max(baseWidth, minimumNotchExtensionWidth), maxAllowedWidth)
            let topInset = notchRect.height + cameraClearance
            let height = topInset + contentHeight

            let originX = clampedOriginX(
                centeredAt: geometry.anchorCenterX,
                width: width,
                in: geometry.screenFrame
            )
            // Align flush with the very top edge of the screen so it extends seamlessly from the notch.
            let originY = geometry.screenFrame.maxY - height

            return NotchPanelLayout(
                frame: CGRect(x: originX, y: originY, width: width, height: height),
                isAttachedToNotch: true,
                notchWidth: notchRect.width,
                notchHeight: notchRect.height,
                contentTopInset: topInset,
                bottomCornerRadius: 22,
                topCornerRadius: 0
            )
        } else {
            let width = min(baseWidth, maxAllowedWidth)
            let height = floatingContentTopInset + contentHeight

            let originX = clampedOriginX(
                centeredAt: geometry.screenFrame.midX,
                width: width,
                in: geometry.screenFrame
            )
            // Float near the top centre, just below the menu bar.
            let originY = geometry.visibleFrame.maxY - floatingTopMargin - height

            return NotchPanelLayout(
                frame: CGRect(x: originX, y: originY, width: width, height: height),
                isAttachedToNotch: false,
                notchWidth: 0,
                notchHeight: 0,
                contentTopInset: floatingContentTopInset,
                bottomCornerRadius: 20,
                topCornerRadius: 20
            )
        }
    }

    private static func clampedOriginX(
        centeredAt centerX: CGFloat,
        width: CGFloat,
        in screenFrame: CGRect
    ) -> CGFloat {
        let desiredX = centerX - width / 2
        let minX = screenFrame.minX + horizontalScreenPadding
        let maxX = screenFrame.maxX - horizontalScreenPadding - width
        return min(max(desiredX, minX), max(minX, maxX))
    }
}
