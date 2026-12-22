import SwiftUI

struct NotchOverlayView: View {
    let layout: NotchPanelLayout
    let size: NotchPanelSize
    let scriptID: UUID?
    let scriptText: String
    let scrollEngine: ManualScrollEngine
    let onToggleSize: () -> Void

    static let defaultSampleScript = """
    Welcome to LensPrompt. Keep your eyes right near the camera while you speak naturally and clearly.

    Because this teleprompter sits directly below your MacBook camera, your audience feels like you are making natural eye contact throughout your presentation.

    You can control the scroll speed with Slow, Normal, Fast, or Custom presets, or adjust on the fly with global hotkeys without leaving your slides, code editor, or recording app.

    Move your pointer over the prompter anytime to pause scrolling automatically. Move it away to resume smoothly right where you left off.

    Use two-finger trackpad scrolling at any moment to scrub forward or back through your script, and press Restart whenever you want to begin from the top.

    Switch between compact and expanded sizes anytime without ever stealing keyboard focus from the app you are presenting from.
    """

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: layout.topCornerRadius,
            bottomLeadingRadius: layout.bottomCornerRadius,
            bottomTrailingRadius: layout.bottomCornerRadius,
            topTrailingRadius: layout.topCornerRadius,
            style: .continuous
        )

        VStack(spacing: 0) {
            ZStack {
                scrollingScriptViewport

                if case .countdown(let seconds) = scrollEngine.playbackState {
                    countdownBadge(seconds: seconds)
                } else if scrollEngine.playbackState == .playing && scrollEngine.isHoverPaused {
                    hoverPausedBadge
                }
            }
            .padding(.top, layout.contentTopInset)
            .padding(.horizontal, 18)

            controlBar
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color.black
                HoverTrackingView { hovering in
                    scrollEngine.setHovering(hovering)
                }
            }
        }
        .clipShape(shape)
        .overlay {
            if !layout.isAttachedToNotch {
                shape.stroke(.white.opacity(0.14), lineWidth: 1)
            }
        }
    }

    private var scrollingScriptViewport: some View {
        GeometryReader { viewportProxy in
            let viewportHeight = viewportProxy.size.height

            Text(scriptText)
                .id(scriptID)
                .font(.system(size: size == .compact ? 16 : 19, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineSpacing(6)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, max(24, viewportHeight * 0.45))
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { contentHeight in
                    scrollEngine.updateContentMetrics(
                        contentHeight: contentHeight,
                        viewportHeight: viewportHeight
                    )
                }
                .offset(y: -scrollEngine.scrollOffset)
        }
        .clipped()
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .white, location: 0.12),
                    .init(color: .white, location: 0.85),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private func countdownBadge(seconds: Int) -> some View {
        Text("\(seconds)")
            .font(.system(size: 36, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .frame(width: 64, height: 64)
            .background(.black.opacity(0.75), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
    }

    private var hoverPausedBadge: some View {
        VStack {
            Text("Paused on hover")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.black.opacity(0.78), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
            Spacer()
        }
        .padding(.top, 4)
        .allowsHitTesting(false)
    }

    private var controlBar: some View {
        HStack(spacing: 6) {
            Button {
                scrollEngine.togglePlayPause()
            } label: {
                Image(systemName: scrollEngine.isPlayingOrCountingDown ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Play / Pause (\(GlobalHotkeyAction.playPause.displayShortcut))")

            Button {
                scrollEngine.restart()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 24, height: 24)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Restart script")

            Spacer(minLength: 4)

            HStack(spacing: 3) {
                ForEach(ScrollSpeedPreset.allCases, id: \.self) { preset in
                    let isSelected = scrollEngine.speedPreset == preset
                    Button {
                        scrollEngine.selectSpeedPreset(preset)
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                isSelected ? Color.white : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if scrollEngine.speedPreset == .custom {
                HStack(spacing: 3) {
                    Button {
                        scrollEngine.decreaseSpeed()
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 18, height: 18)
                            .background(.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Slower (\(GlobalHotkeyAction.slower.displayShortcut))")

                    Text("\(Int(scrollEngine.effectiveSpeed))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(minWidth: 24)

                    Button {
                        scrollEngine.increaseSpeed()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 18, height: 18)
                            .background(.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Faster (\(GlobalHotkeyAction.faster.displayShortcut))")
                }
            }

            Spacer(minLength: 4)

            Button(action: onToggleSize) {
                Image(systemName: size == .compact ? "arrow.down.left.and.arrow.up.right" : "arrow.up.right.and.arrow.down.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(width: 24, height: 24)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .help(size == .compact ? "Expand prompter" : "Collapse prompter")
        }
    }
}
