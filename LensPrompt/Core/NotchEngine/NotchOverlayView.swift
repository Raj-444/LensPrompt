import SwiftUI

struct NotchOverlayView: View {
    let layout: NotchPanelLayout
    let size: NotchPanelSize
    let prompterMode: PrompterMode
    let scriptID: UUID?
    let scriptText: String
    let scrollEngine: ManualScrollEngine
    let voiceTrackingEngine: VoiceTrackingEngine
    let onSelectMode: (PrompterMode) -> Void
    let onToggleSize: () -> Void

    @State private var voiceScrollOffset: CGFloat = 0
    @State private var voiceViewportHeight: CGFloat = 100
    @State private var wordYPositions: [Int: CGFloat] = [:]

    static let defaultSampleScript = """
    Welcome to LensPrompt. Keep your eyes right near the camera while you speak naturally and clearly.

    Because this teleprompter sits directly below your MacBook camera, your audience feels like you are making natural eye contact throughout your presentation.

    You can control the scroll speed with Slow, Normal, Fast, or Custom presets, or switch to Voice mode to let on-device speech recognition follow your spoken words automatically.

    Move your pointer over the prompter anytime to pause manual scrolling automatically. Move it away to resume smoothly right where you left off.

    In Voice mode, click any word to jump directly to that spot if you skip around or want to re-read a sentence.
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
                if prompterMode == .manual {
                    manualScriptViewport
                    if case .countdown(let seconds) = scrollEngine.playbackState {
                        countdownBadge(seconds: seconds)
                    } else if scrollEngine.playbackState == .playing && scrollEngine.isHoverPaused {
                        hoverPausedBadge
                    }
                } else {
                    voiceScriptViewport
                }
            }
            .padding(.top, layout.contentTopInset)
            .padding(.horizontal, 18)

            if prompterMode == .voice, let banner = voiceStatusBanner {
                banner
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
            }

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
                    if prompterMode == .manual {
                        scrollEngine.setHovering(hovering)
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay {
            if !layout.isAttachedToNotch {
                shape.stroke(.white.opacity(0.14), lineWidth: 1)
            }
        }
        .onChange(of: voiceTrackingEngine.matchedTokenIndex) { _, newIndex in
            scrollVoiceViewport(toTokenIndex: newIndex)
        }
        .onChange(of: scriptID) { _, _ in
            wordYPositions = [:]
            voiceScrollOffset = 0
        }
    }

    // MARK: - Manual Mode Viewport

    private var manualScriptViewport: some View {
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
        .mask(fadeMask)
    }

    // MARK: - Voice Mode Viewport (Clickable Words + Smooth Scroll to Match)

    private var voiceScriptViewport: some View {
        GeometryReader { viewportProxy in
            let viewportHeight = viewportProxy.size.height

            VStack(alignment: .leading, spacing: 12) {
                ForEach(voiceTrackingEngine.displayParagraphs) { paragraph in
                    WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                        ForEach(paragraph.words) { word in
                            let isCurrent = word.tokenIndex == voiceTrackingEngine.matchedTokenIndex
                            let isPast = word.tokenIndex < voiceTrackingEngine.matchedTokenIndex

                            Text(word.text)
                                .font(.system(size: size == .compact ? 16 : 19, weight: isCurrent ? .semibold : .medium))
                                .foregroundStyle(
                                    isCurrent ? Color.white :
                                    isPast ? Color.white.opacity(0.42) : Color.white.opacity(0.94)
                                )
                                .padding(.horizontal, isCurrent ? 4 : 1)
                                .padding(.vertical, 1)
                                .background(
                                    isCurrent ? Color.accentColor.opacity(0.55) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    voiceTrackingEngine.correctPosition(toTokenIndex: word.tokenIndex)
                                }
                                .background {
                                    GeometryReader { wordProxy in
                                        Color.clear.preference(
                                            key: WordYPositionsPreferenceKey.self,
                                            value: [word.tokenIndex: wordProxy.frame(in: .named("voiceScriptSpace")).minY]
                                        )
                                    }
                                }
                        }
                    }
                }
            }
            .coordinateSpace(name: "voiceScriptSpace")
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.bottom, max(40, viewportHeight * 0.55))
            .offset(y: -voiceScrollOffset)
            .animation(.easeOut(duration: 0.28), value: voiceScrollOffset)
            .onPreferenceChange(WordYPositionsPreferenceKey.self) { positions in
                wordYPositions = positions
                scrollVoiceViewport(toTokenIndex: voiceTrackingEngine.matchedTokenIndex)
            }
            .onAppear {
                voiceViewportHeight = viewportHeight
            }
            .onChange(of: viewportHeight) { _, newHeight in
                voiceViewportHeight = newHeight
                scrollVoiceViewport(toTokenIndex: voiceTrackingEngine.matchedTokenIndex)
            }
        }
        .clipped()
        .mask(fadeMask)
    }

    private func scrollVoiceViewport(toTokenIndex index: Int) {
        let targetY: CGFloat? = wordYPositions[index]
            ?? wordYPositions.keys.filter { $0 <= index }.max().flatMap { wordYPositions[$0] }

        guard let y = targetY else { return }
        let desiredReadingLine = min(28, voiceViewportHeight * 0.25)
        let targetOffset = max(0, y - desiredReadingLine)
        if abs(targetOffset - voiceScrollOffset) > 1 {
            voiceScrollOffset = targetOffset
        }
    }

    // MARK: - Status Banners & Badges

    private var voiceStatusBanner: AnyView? {
        if let permissionMsg = voiceTrackingEngine.permissionState.userMessage {
            return AnyView(
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text(permissionMsg)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Open Settings") {
                        voiceTrackingEngine.openPrivacySettings()
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white, in: Capsule())
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            )
        }

        switch voiceTrackingEngine.modelStatus {
        case .downloading(let progress):
            return AnyView(
                HStack(spacing: 8) {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .frame(width: 80)
                    Text(voiceTrackingEngine.modelStatus.label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            )
        case .unsupported, .failed:
            return AnyView(
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                    Text(voiceTrackingEngine.modelStatus.label)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            )
        case .unknown, .ready, .needsDownload:
            break
        }

        if let error = voiceTrackingEngine.errorMessage {
            return AnyView(
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            )
        }

        return nil
    }

    private var fadeMask: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .white, location: 0.10),
                .init(color: .white, location: 0.86),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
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

    // MARK: - Bottom Control Bar

    private var controlBar: some View {
        HStack(spacing: 6) {
            modeSwitcher

            if prompterMode == .manual {
                manualControls
            } else {
                voiceControls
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

    private var modeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(PrompterMode.allCases, id: \.self) { mode in
                let isSelected = prompterMode == mode
                Button {
                    onSelectMode(mode)
                } label: {
                    Text(mode.label)
                        .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            isSelected ? Color.white : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(.white.opacity(0.1), in: Capsule())
    }

    @ViewBuilder
    private var manualControls: some View {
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

        HStack(spacing: 3) {
            ForEach(ScrollSpeedPreset.allCases, id: \.self) { preset in
                let isSelected = scrollEngine.speedPreset == preset
                Button {
                    scrollEngine.selectSpeedPreset(preset)
                } label: {
                    Text(preset.label)
                        .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                        .padding(.horizontal, 6)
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

                Text("\(Int(scrollEngine.effectiveSpeed))")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(minWidth: 22)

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
            }
        }
    }

    @ViewBuilder
    private var voiceControls: some View {
        Button {
            voiceTrackingEngine.toggleTracking()
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(voiceTrackingEngine.isListening ? Color.green : Color.white.opacity(0.45))
                    .frame(width: 7, height: 7)
                Text(voiceTrackingEngine.isListening ? "Listening" : "Start")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                voiceTrackingEngine.isListening ? Color.green.opacity(0.28) : Color.white.opacity(0.14),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help("Start or stop voice tracking (\(GlobalHotkeyAction.playPause.displayShortcut))")

        Button {
            voiceTrackingEngine.restart()
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .help("Restart from beginning")

        // Confidence display
        Text("\(voiceTrackingEngine.confidencePercentage)%")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(confidenceColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.white.opacity(0.08), in: Capsule())
            .help("Voice alignment confidence")

        // Microphone selection menu
        Menu {
            ForEach(voiceTrackingEngine.availableMicrophones) { device in
                Button {
                    voiceTrackingEngine.selectMicrophone(device.id)
                } label: {
                    if voiceTrackingEngine.selectedMicrophoneID == device.id {
                        Text("✓ \(device.name)")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.1), in: Circle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Microphone: \(voiceTrackingEngine.selectedMicrophoneName)")
    }

    private var confidenceColor: Color {
        if voiceTrackingEngine.confidence >= 0.72 {
            return .green
        } else if voiceTrackingEngine.confidence >= 0.50 {
            return .yellow
        } else {
            return .white.opacity(0.6)
        }
    }
}

private struct WordYPositionsPreferenceKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
