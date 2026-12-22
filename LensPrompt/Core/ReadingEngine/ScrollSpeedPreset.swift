import Foundation

enum ScrollSpeedPreset: String, CaseIterable, Equatable, Sendable {
    case slow
    case normal
    case fast
    case custom

    static let minimumSpeed: Double = 10
    static let maximumSpeed: Double = 160
    static let hotkeyStep: Double = 10

    var label: String {
        switch self {
        case .slow: "Slow"
        case .normal: "Normal"
        case .fast: "Fast"
        case .custom: "Custom"
        }
    }

    /// Default scroll velocity in points per second for built-in presets.
    var defaultPointsPerSecond: Double? {
        switch self {
        case .slow: 28
        case .normal: 48
        case .fast: 74
        case .custom: nil
        }
    }

    static func clamp(_ speed: Double) -> Double {
        min(max(speed, minimumSpeed), maximumSpeed)
    }
}
