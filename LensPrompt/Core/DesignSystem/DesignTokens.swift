import SwiftUI

/// Centralized semantic design tokens for LensPrompt.
/// Keeps spacing, radii, typography, motion, and per-module visual identities
/// consistent while allowing every screen and notch widget to have its own character.
enum DS {
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
    }

    enum Motion {
        /// Fast micro-interaction feedback (hover, press, badge toggle).
        static let quick: Animation = .easeOut(duration: 0.15)
        /// Standard state transition (selection, filter, card switch).
        static let standard: Animation = .spring(response: 0.28, dampingFraction: 0.86)
        /// Smooth reveal for larger layout transitions.
        static let smooth: Animation = .spring(response: 0.38, dampingFraction: 0.88)
    }

    /// Distinct, role-based visual identity for each optional module.
    /// Hues are spaced >= 15° apart so each module is instantly recognizable at a glance.
    struct ModuleIdentity {
        let accent: Color
        let secondaryAccent: Color
        let surfaceTint: Color
        let badgeSymbol: String

        static func forModule(_ module: ModuleIdentifier) -> ModuleIdentity {
            switch module {
            case .music:
                ModuleIdentity(
                    accent: Color(red: 1.0, green: 0.22, blue: 0.37),       // Studio Rose
                    secondaryAccent: Color(red: 0.98, green: 0.45, blue: 0.58),
                    surfaceTint: Color(red: 1.0, green: 0.22, blue: 0.37).opacity(0.16),
                    badgeSymbol: "music.note"
                )
            case .productivity:
                ModuleIdentity(
                    accent: Color(red: 1.0, green: 0.62, blue: 0.04),       // Focus Amber
                    secondaryAccent: Color(red: 0.19, green: 0.82, blue: 0.35),
                    surfaceTint: Color(red: 1.0, green: 0.62, blue: 0.04).opacity(0.15),
                    badgeSymbol: "timer"
                )
            case .fileShelf:
                ModuleIdentity(
                    accent: Color(red: 0.37, green: 0.36, blue: 0.90),      // Desk Indigo
                    secondaryAccent: Color(red: 0.55, green: 0.54, blue: 0.96),
                    surfaceTint: Color(red: 0.37, green: 0.36, blue: 0.90).opacity(0.16),
                    badgeSymbol: "tray.and.arrow.down.fill"
                )
            case .clipboard:
                ModuleIdentity(
                    accent: Color(red: 0.20, green: 0.68, blue: 0.90),      // Command Teal
                    secondaryAccent: Color(red: 0.39, green: 0.82, blue: 1.0),
                    surfaceTint: Color(red: 0.20, green: 0.68, blue: 0.90).opacity(0.15),
                    badgeSymbol: "doc.on.clipboard"
                )
            case .systemMonitor:
                ModuleIdentity(
                    accent: Color(red: 0.19, green: 0.82, blue: 0.35),      // Telemetry Emerald
                    secondaryAccent: Color(red: 1.0, green: 0.84, blue: 0.04),
                    surfaceTint: Color(red: 0.19, green: 0.82, blue: 0.35).opacity(0.14),
                    badgeSymbol: "cpu"
                )
            case .weather:
                ModuleIdentity(
                    accent: Color(red: 0.39, green: 0.82, blue: 1.0),       // Atmospheric Sky
                    secondaryAccent: Color(red: 1.0, green: 0.84, blue: 0.20),
                    surfaceTint: Color(red: 0.39, green: 0.82, blue: 1.0).opacity(0.16),
                    badgeSymbol: "cloud.sun.fill"
                )
            case .handGestures:
                ModuleIdentity(
                    accent: Color(red: 0.0, green: 0.78, blue: 0.75),       // Vision Mint
                    secondaryAccent: Color(red: 0.35, green: 0.90, blue: 0.85),
                    surfaceTint: Color(red: 0.0, green: 0.78, blue: 0.75).opacity(0.15),
                    badgeSymbol: "hand.raised.fill"
                )
            }
        }
    }

    /// Telemetry heat color for CPU / RAM / load metrics.
    static func telemetryColor(percent: Double) -> Color {
        if percent >= 85 {
            return Color(red: 1.0, green: 0.27, blue: 0.23) // Critical Red
        } else if percent >= 65 {
            return Color(red: 1.0, green: 0.84, blue: 0.04) // Warm Amber
        } else {
            return Color(red: 0.19, green: 0.82, blue: 0.35) // Healthy Emerald
        }
    }
}

/// Compact reusable telemetry bar gauge for hardware metrics inside the notch.
struct MiniTelemetryBar: View {
    let label: String
    let valueText: String
    let fraction: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text(label)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(valueText)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.95))
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.14))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(3, proxy.size.width * min(max(fraction, 0), 1)))
                }
            }
            .frame(width: 44, height: 3)
        }
    }
}

/// Subtle color-coded icon badge used across sidebar, settings, and module headers.
struct ModuleIconBadge: View {
    let module: ModuleIdentifier
    var size: CGFloat = 24

    var body: some View {
        let identity = DS.ModuleIdentity.forModule(module)
        Image(systemName: module.systemImage)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(identity.accent)
            .frame(width: size, height: size)
            .background(identity.surfaceTint, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .stroke(identity.accent.opacity(0.28), lineWidth: 0.75)
            )
    }
}
