import SwiftUI
import UniformTypeIdentifiers

struct NotchOverlayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: NotchPanelLayout
    let size: NotchPanelSize
    let prompterMode: PrompterMode
    let isFocusMode: Bool
    let isDetachedFromNotch: Bool
    let scriptID: UUID?
    let scriptText: String
    let preferences: UserPreferences
    let moduleRegistry: ModuleRegistry
    let scrollEngine: ManualScrollEngine
    let voiceTrackingEngine: VoiceTrackingEngine
    let handGestureEngine: HandGestureEngine
    let musicEngine: MusicEngine
    let productivityEngine: ProductivityEngine
    let fileShelfEngine: FileShelfEngine
    let clipboardEngine: ClipboardManagerEngine
    let systemMonitorEngine: SystemMonitorEngine
    let weatherEngine: WeatherEngine
    let onSelectMode: (PrompterMode) -> Void
    let onToggleFocusMode: () -> Void
    let onToggleSize: () -> Void
    let onSnapToNotch: () -> Void
    let onClose: () -> Void
    let onReadingStateChanged: (Bool) -> Void

    @State private var voiceScrollOffset: CGFloat = 0
    @State private var voiceViewportHeight: CGFloat = 100
    @State private var wordYPositions: [Int: CGFloat] = [:]
    @State private var isPointerOverPanel = false
    @State private var isFileDropTargeted = false
    @State private var didCopyClipboardSnippet = false

    static let defaultSampleScript = """
    Welcome to LensPrompt. Keep your eyes right near the camera while you speak naturally and clearly.

    Because this teleprompter sits directly below your MacBook camera, your audience feels like you are making natural eye contact throughout your presentation.

    You can control the scroll speed with Slow, Normal, Fast, or Custom presets, or switch to Voice mode to let on-device speech recognition follow your spoken words automatically.

    Move your pointer over the prompter anytime to pause manual scrolling automatically. Move it away to resume smoothly right where you left off.

    In Voice mode, click any word to jump directly to that spot if you skip around or want to re-read a sentence.
    """

    private var isVisuallyAttachedToNotch: Bool {
        layout.isAttachedToNotch && !isDetachedFromNotch
    }

    private var isHoverPausedInManualMode: Bool {
        prompterMode == .manual && scrollEngine.playbackState == .playing && scrollEngine.isHoverPaused
    }

    var body: some View {
        let shape = NotchContainerShape(
            isAttachedToNotch: isVisuallyAttachedToNotch,
            bottomRadius: layout.bottomCornerRadius,
            topRadius: layout.topCornerRadius,
            earRadius: isVisuallyAttachedToNotch ? 12 : 0
        )

        VStack(spacing: 0) {
            notchWingsHeader
                .frame(height: isVisuallyAttachedToNotch ? layout.notchHeight : 28)
                .padding(.horizontal, isVisuallyAttachedToNotch ? 18 : 14)

            ZStack(alignment: .topTrailing) {
                ZStack {
                    if prompterMode == .manual {
                        manualScriptViewport
                        if case .countdown(let seconds) = scrollEngine.playbackState {
                            countdownBadge(seconds: seconds)
                        }
                    } else {
                        voiceScriptViewport
                    }
                }
                .scaleEffect(x: preferences.mirrorText ? -1 : 1, y: 1)

                if isFocusMode && isPointerOverPanel {
                    Button(action: onToggleFocusMode) {
                        Label("Exit Focus", systemImage: "eye")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .glassEffect(.regular.interactive(), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .accessibilityLabel("Exit Focus Mode")
                    .accessibilityHint("Shows teleprompter controls again")
                }
            }
            .padding(.top, isVisuallyAttachedToNotch ? 8 : 6)
            .padding(.horizontal, 22)
            .padding(.bottom, isFocusMode ? 12 : 0)

            if !isFocusMode {
                VStack(spacing: 0) {
                    if prompterMode == .voice, let banner = voiceStatusBanner {
                        banner
                            .padding(.horizontal, 14)
                            .padding(.top, 4)
                    } else if let gestureBanner = handGestureStatusBanner {
                        gestureBanner
                            .padding(.horizontal, 14)
                            .padding(.top, 4)
                    }

                    if let activeWidget = moduleRegistry.activeNotchWidget {
                        activeNotchWidgetRow(activeWidget)
                            .padding(.horizontal, 14)
                            .padding(.top, 4)
                    }

                    controlBar
                        .padding(.horizontal, 12)
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                }
                .background(Color.black.opacity(preferences.backgroundOpacity))
                .zIndex(10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color.black.opacity(preferences.backgroundOpacity)
                HoverTrackingView { hovering in
                    isPointerOverPanel = hovering
                    if prompterMode == .manual {
                        scrollEngine.setHovering(hovering)
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay {
            if isFileDropTargeted && preferences.fileShelfEnabled && !isPrompterActivelyReading {
                shape.stroke(Color.accentColor.opacity(0.9), lineWidth: 2)
            } else if !isVisuallyAttachedToNotch {
                shape.stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.24), .white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isFileDropTargeted) { providers in
            guard preferences.fileShelfEnabled && !isPrompterActivelyReading else {
                return false
            }
            return handleDroppedFileProviders(providers)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("LensPrompt Teleprompter Overlay")
        .onChange(of: voiceTrackingEngine.matchedTokenIndex) { _, newIndex in
            scrollVoiceViewport(toTokenIndex: newIndex)
        }
        .onChange(of: scriptID) { _, _ in
            wordYPositions = [:]
            voiceScrollOffset = 0
        }
        .onAppear {
            musicEngine.setPrompterReading(isPrompterActivelyReading)
            productivityEngine.setPrompterReading(isPrompterActivelyReading)
            systemMonitorEngine.setPrompterReading(isPrompterActivelyReading)
            weatherEngine.setPrompterReading(isPrompterActivelyReading)
        }
        .onChange(of: isPrompterActivelyReading) { _, isReading in
            musicEngine.setPrompterReading(isReading)
            productivityEngine.setPrompterReading(isReading)
            systemMonitorEngine.setPrompterReading(isReading)
            weatherEngine.setPrompterReading(isReading)
            onReadingStateChanged(isReading)
        }
    }

    private func activeNotchWidgetRow(_ activeWidget: ModuleIdentifier) -> some View {
        HStack(spacing: 6) {
            if moduleRegistry.enabledNotchWidgets.count > 1 {
                HStack(spacing: 2) {
                    ForEach(moduleRegistry.enabledNotchWidgets) { widget in
                        let isSelected = widget == activeWidget
                        let identity = DS.ModuleIdentity.forModule(widget)
                        Button {
                            withAnimation(reduceMotion ? nil : DS.Motion.quick) {
                                moduleRegistry.selectActiveNotchWidget(widget)
                            }
                        } label: {
                            Image(systemName: widget.systemImage)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : .white.opacity(0.65))
                                .frame(width: 20, height: 20)
                                .background(
                                    isSelected ? identity.accent : Color.clear,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .help(widget.displayName)
                        .accessibilityLabel(widget.displayName)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(2)
                .glassEffect(.regular, in: Capsule())
            }

            switch activeWidget {
            case .music:
                musicNotchStrip
            case .productivity:
                productivityNotchStrip
            case .fileShelf:
                fileShelfStrip
            case .clipboard:
                clipboardNotchStrip
            case .systemMonitor:
                systemMonitorNotchStrip
            case .weather:
                weatherNotchStrip
            case .handGestures:
                EmptyView()
            }
        }
    }

    private func handleDroppedFileProviders(_ providers: [NSItemProvider]) -> Bool {
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !matching.isEmpty else { return false }

        for provider in matching {
            Self.loadFileURL(from: provider) { url in
                guard let url else { return }
                Task { @MainActor in
                    if fileShelfEngine.addFiles([url]) > 0 {
                        moduleRegistry.handleFilesDropped([url])
                    }
                }
            }
        }
        return true
    }

    nonisolated private static func loadFileURL(
        from provider: NSItemProvider,
        completion: @escaping @Sendable (URL?) -> Void
    ) {
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let resolvedURL: URL? = if let data = item as? Data {
                URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                url
            } else if let nsURL = item as? NSURL {
                nsURL as URL
            } else {
                nil
            }
            completion(resolvedURL)
        }
    }

    private var isPrompterActivelyReading: Bool {
        scrollEngine.isPlayingOrCountingDown || voiceTrackingEngine.isListening
    }

    // MARK: - Top Notch Wings (Left & Right of Physical Camera)

    private var notchWingsHeader: some View {
        HStack(spacing: 0) {
            // Left wing (beside camera, or left side when floating)
            HStack(spacing: 6) {
                Circle()
                    .fill(
                        isHoverPausedInManualMode
                        ? Color.orange
                        : (isPrompterActivelyReading ? Color.green : Color.accentColor.opacity(0.85))
                    )
                    .frame(width: 6, height: 6)

                if isHoverPausedInManualMode {
                    Text("Paused on hover")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else if let gesture = handGestureEngine.lastTriggeredGesture {
                    Text(gesture.feedbackLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                } else if handGestureEngine.isCameraActive {
                    cameraActiveIndicator
                } else {
                    Text("LensPrompt")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)

            if isVisuallyAttachedToNotch {
                // Hardware camera safe zone (pure black, never obscured)
                Spacer()
                    .frame(width: layout.notchWidth + 12)
            } else {
                // Subtle center drag grabber when floating freely on screen
                Capsule()
                    .fill(.white.opacity(0.24))
                    .frame(width: 34, height: 3.5)
                    .help("Drag anywhere to move LensPrompt")
            }

            // Right wing (beside camera): Snap-to-Notch (when detached), Focus, Expand, Close
            HStack(spacing: 6) {
                Spacer(minLength: 0)

                if !isFocusMode || isPointerOverPanel {
                    if isDetachedFromNotch && layout.isAttachedToNotch {
                        Button(action: onSnapToNotch) {
                            Image(systemName: "arrow.up.to.line")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                        .help("Snap back to MacBook notch")
                        .accessibilityLabel("Snap back to MacBook notch")
                    }

                    Button(action: onToggleFocusMode) {
                        Image(systemName: isFocusMode ? "eye" : "eye.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.78))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("Focus Mode (\(GlobalHotkeyAction.toggleFocusMode.displayShortcut))")
                    .accessibilityLabel(isFocusMode ? "Exit Focus Mode" : "Enter Focus Mode")

                    Button(action: onToggleSize) {
                        Image(systemName: size == .compact ? "arrow.down.left.and.arrow.up.right" : "arrow.up.right.and.arrow.down.left")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.78))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help(size == .compact ? "Expand prompter" : "Collapse prompter")
                    .accessibilityLabel(size == .compact ? "Expand prompter" : "Collapse prompter")

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.78))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("Hide prompter (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))")
                    .accessibilityLabel("Close prompter overlay")
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Manual Mode Viewport

    private var manualScriptViewport: some View {
        let paragraphs = scriptText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return GeometryReader { viewportProxy in
            let viewportHeight = viewportProxy.size.height

            VStack(alignment: preferences.textAlignment.horizontalAlignment, spacing: preferences.paragraphSpacing) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(preferences.prompterFont(for: size))
                        .foregroundStyle(preferences.textColorOption.color.opacity(0.95))
                        .lineSpacing(preferences.lineSpacing)
                        .multilineTextAlignment(preferences.textAlignment.swiftUIAlignment)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: preferences.textAlignment.frameAlignment)
                }
            }
            .id(scriptID)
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
        .allowsHitTesting(false)
        .mask(fadeMask)
    }

    // MARK: - Voice Mode Viewport (Clickable Words + Smooth Scroll to Match)

    private var voiceScriptViewport: some View {
        let baseColor = preferences.textColorOption.color

        return GeometryReader { viewportProxy in
            let viewportHeight = viewportProxy.size.height

            VStack(alignment: preferences.textAlignment.horizontalAlignment, spacing: preferences.paragraphSpacing) {
                ForEach(voiceTrackingEngine.displayParagraphs) { paragraph in
                    WordFlowLayout(horizontalSpacing: 5, verticalSpacing: preferences.lineSpacing) {
                        ForEach(paragraph.words) { word in
                            let isCurrent = word.tokenRange.contains(voiceTrackingEngine.matchedTokenIndex)
                            let isPast = word.tokenRange.upperBound < voiceTrackingEngine.matchedTokenIndex

                            Text(word.text)
                                .font(preferences.prompterFont(for: size))
                                .foregroundStyle(
                                    isCurrent ? baseColor :
                                    (isPast && preferences.dimPreviousText) ? baseColor.opacity(0.40) : baseColor.opacity(0.94)
                                )
                                .padding(.horizontal, (isCurrent && preferences.highlightCurrentWord) ? 4 : 1)
                                .padding(.vertical, 1)
                                .background(
                                    (isCurrent && preferences.highlightCurrentWord) ? Color.accentColor.opacity(0.55) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    voiceTrackingEngine.correctPosition(toTokenIndex: word.tokenIndex)
                                }
                                .accessibilityLabel(word.text)
                                .accessibilityHint("Click to jump voice tracking to this word")
                                .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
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
                    .frame(maxWidth: .infinity, alignment: preferences.textAlignment.frameAlignment)
                }
            }
            .coordinateSpace(name: "voiceScriptSpace")
            .frame(maxWidth: .infinity, alignment: preferences.textAlignment.frameAlignment)
            .padding(.bottom, max(40, viewportHeight * 0.55))
            .offset(y: -voiceScrollOffset)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: voiceScrollOffset)
            .onPreferenceChange(WordYPositionsPreferenceKey.self) { positions in
                guard wordYPositions != positions else { return }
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
        .contentShape(Rectangle())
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
                    .accessibilityLabel("Open Privacy Settings")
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

        if voiceTrackingEngine.isListening, !voiceTrackingEngine.latestTranscriptSnippet.isEmpty {
            return AnyView(
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.green)
                    Text(voiceTrackingEngine.latestTranscriptSnippet)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.head)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.white.opacity(0.06), in: Capsule())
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
            .accessibilityLabel("Starting in \(seconds)")
    }

    // MARK: - Bottom Control Bar (Clean macOS 26 Liquid Glass)

    private var controlBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                modeSwitcher

                if prompterMode == .manual {
                    manualControls
                } else {
                    voiceControls
                }

                Spacer(minLength: 4)

                if !layout.isAttachedToNotch {
                    Button(action: onToggleFocusMode) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(width: 24, height: 24)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Focus Mode (\(GlobalHotkeyAction.toggleFocusMode.displayShortcut))")

                    Button(action: onToggleSize) {
                        Image(systemName: size == .compact ? "arrow.down.left.and.arrow.up.right" : "arrow.up.right.and.arrow.down.left")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(width: 24, height: 24)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(size == .compact ? "Expand prompter" : "Collapse prompter")

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(width: 24, height: 24)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Hide prompter (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))")
                }
            }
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
                        .foregroundStyle(isSelected ? .black : .white.opacity(0.82))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            isSelected ? Color.white : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.label) mode")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .glassEffect(.regular, in: Capsule())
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
        .accessibilityLabel(scrollEngine.isPlayingOrCountingDown ? "Pause scrolling" : "Play scrolling")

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
        .accessibilityLabel("Restart script")

        Menu {
            ForEach(ScrollSpeedPreset.allCases, id: \.self) { preset in
                Button {
                    scrollEngine.selectSpeedPreset(preset)
                } label: {
                    Text(scrollEngine.speedPreset == preset ? "✓ \(preset.label)" : preset.label)
                }
            }
            Divider()
            Button("Faster (\(GlobalHotkeyAction.faster.displayShortcut))") {
                scrollEngine.increaseSpeed()
            }
            Button("Slower (\(GlobalHotkeyAction.slower.displayShortcut))") {
                scrollEngine.decreaseSpeed()
            }
        } label: {
            HStack(spacing: 3) {
                Text("\(scrollEngine.speedPreset.label) · \(Int(scrollEngine.effectiveSpeed))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Scroll speed \(scrollEngine.speedPreset.label)")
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
            .glassEffect(
                voiceTrackingEngine.isListening ? .regular.tint(.green.opacity(0.35)).interactive() : .regular.interactive(),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help("Start or stop voice tracking (\(GlobalHotkeyAction.playPause.displayShortcut))")
        .accessibilityLabel(voiceTrackingEngine.isListening ? "Stop voice tracking" : "Start voice tracking")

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
        .accessibilityLabel("Restart voice tracking from beginning")

        Text("\(voiceTrackingEngine.confidencePercentage)%")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(confidenceColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.white.opacity(0.08), in: Capsule())
            .help("Voice alignment confidence")
            .accessibilityLabel("Voice tracking confidence \(voiceTrackingEngine.confidencePercentage) percent")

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
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.14), in: Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(.white)
        .fixedSize()
        .help("Microphone: \(voiceTrackingEngine.selectedMicrophoneName)")
        .accessibilityLabel("Select microphone")
        .accessibilityValue(voiceTrackingEngine.selectedMicrophoneName)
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

    private var cameraActiveIndicator: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
            Image(systemName: "video.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.white.opacity(0.1), in: Capsule())
        .help("Hand Gestures camera active (on-device, in-memory only)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hand gestures camera active")
    }

    private var handGestureStatusBanner: AnyView? {
        guard preferences.handGesturesEnabled else { return nil }

        if let message = handGestureEngine.permissionState.userMessage {
            return AnyView(
                HStack(spacing: 8) {
                    Image(systemName: "video.slash.fill")
                        .foregroundStyle(.yellow)
                    Text(message)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Open Settings") {
                        handGestureEngine.openCameraPrivacySettings()
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white, in: Capsule())
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Camera Privacy Settings")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            )
        }

        if let error = handGestureEngine.errorMessage {
            return AnyView(
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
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

    // MARK: - Optional Music Strip (Shown Only When Prompter Is Not Reading)

    @ViewBuilder
    private var musicNotchStrip: some View {
        let theme = DS.ModuleIdentity.forModule(.music)
        switch musicEngine.state {
        case .active(let track):
            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    ZStack(alignment: .bottomTrailing) {
                        if let artURL = track.artworkURL {
                            AsyncImage(url: artURL) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.accent)
                            }
                            .frame(width: 26, height: 26)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .frame(width: 26, height: 26)
                                .background(theme.surfaceTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .accessibilityHidden(true)
                        }

                        if track.isPlaying {
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 6, height: 6)
                                .overlay(Circle().stroke(.black, lineWidth: 1))
                                .offset(x: 2, y: 2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(track.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(track.player.shortBadge)
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(theme.secondaryAccent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(theme.accent.opacity(0.22), in: Capsule())
                        }
                        if !track.artist.isEmpty {
                            Text(track.artist)
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        if track.soundVolume != nil {
                            Button {
                                musicEngine.adjustVolume(by: -10)
                            } label: {
                                Image(systemName: "speaker.wave.1.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.white.opacity(0.72))
                                    .frame(width: 20, height: 20)
                                    .background(.white.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Volume down")

                            Button {
                                musicEngine.adjustVolume(by: 10)
                            } label: {
                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.white.opacity(0.72))
                                    .frame(width: 20, height: 20)
                                    .background(.white.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Volume up")
                        }

                        Button {
                            musicEngine.previousTrack()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.88))
                                .frame(width: 22, height: 22)
                                .background(.white.opacity(0.1), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Previous track")

                        Button {
                            musicEngine.playPause()
                        } label: {
                            Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(theme.accent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(track.isPlaying ? "Pause \(track.player.displayName)" : "Play \(track.player.displayName)")

                        Button {
                            musicEngine.nextTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.88))
                                .frame(width: 22, height: 22)
                                .background(.white.opacity(0.1), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Next track")
                    }
                }

                if track.durationSeconds > 0 {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.14))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [theme.accent, theme.secondaryAccent],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(4, proxy.size.width * min(max(track.progress, 0), 1)))
                        }
                    }
                    .frame(height: 3)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                LinearGradient(
                    colors: [theme.accent.opacity(0.18), Color.white.opacity(0.05)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(theme.accent.opacity(0.32), lineWidth: 0.75)
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(track.player.displayName): \(track.title) by \(track.artist)")

        case .idle(let player):
            HStack(spacing: 6) {
                Image(systemName: "music.note")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text("\(player.displayName) open — idle")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                Spacer()
                Button {
                    musicEngine.playPause()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(theme.accent.opacity(0.85), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play \(player.displayName)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.surfaceTint.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(theme.accent.opacity(0.24), lineWidth: 0.75)
            )

        case .permissionDenied(let player):
            HStack(spacing: 8) {
                Image(systemName: "lock.slash.fill")
                    .foregroundStyle(.yellow)
                Text("Automation permission denied for \(player.displayName).")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Open Settings") {
                    musicEngine.openAutomationSettings()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.white, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityLabel("Open Automation Privacy Settings")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .noPlayerRunning:
            HStack(spacing: 6) {
                Image(systemName: "music.note")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.accent.opacity(0.7))
                Text("Apple Music & Spotify are closed")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.surfaceTint.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .error(let message):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .disabled:
            EmptyView()
        }
    }

    // MARK: - Optional Productivity Strip (Warm Studio Timepiece)

    private var productivityNotchStrip: some View {
        let theme = DS.ModuleIdentity.forModule(.productivity)
        let activeColor = productivityEngine.pomodoro.phase == .focus ? theme.accent : theme.secondaryAccent

        return HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(ProductivityItemKind.allCases, id: \.self) { item in
                    let isSelected = productivityEngine.activeItem == item
                    Button {
                        withAnimation(reduceMotion ? nil : DS.Motion.quick) {
                            productivityEngine.selectItem(item)
                        }
                    } label: {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                            .frame(width: 20, height: 18)
                            .background(isSelected ? activeColor : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(item.label)
                    .accessibilityLabel(item.label)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(2)
            .background(.white.opacity(0.08), in: Capsule())

            switch productivityEngine.activeItem {
            case .pomodoro:
                pomodoroCompactItem
            case .countdown:
                countdownCompactItem
            case .stopwatch:
                stopwatchCompactItem
            case .calendar:
                calendarCompactItem
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            LinearGradient(
                colors: [activeColor.opacity(0.15), Color.white.opacity(0.04)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(activeColor.opacity(0.32), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private var countdownCompactItem: some View {
        Text("Timer")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white.opacity(0.65))

        Text(productivityEngine.countdown.formattedRemaining)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)

        Spacer(minLength: 4)

        HStack(spacing: 4) {
            Button {
                productivityEngine.countdown.toggleStartPause()
            } label: {
                Image(systemName: productivityEngine.countdown.isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(productivityEngine.countdown.isRunning ? "Pause countdown" : "Start countdown")

            Button {
                productivityEngine.countdown.reset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reset countdown")
        }
    }

    @ViewBuilder
    private var stopwatchCompactItem: some View {
        Text("Stopwatch")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white.opacity(0.65))

        Text(productivityEngine.stopwatch.formattedElapsed)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)

        Spacer(minLength: 4)

        HStack(spacing: 4) {
            Button {
                productivityEngine.stopwatch.toggleStartPause()
            } label: {
                Image(systemName: productivityEngine.stopwatch.isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(productivityEngine.stopwatch.isRunning ? "Pause stopwatch" : "Start stopwatch")

            Button {
                productivityEngine.stopwatch.reset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reset stopwatch")
        }
    }

    @ViewBuilder
    private var pomodoroCompactItem: some View {
        Text(productivityEngine.pomodoro.phase.label)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white.opacity(0.65))

        Text(productivityEngine.pomodoro.formattedRemaining)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .accessibilityLabel("\(productivityEngine.pomodoro.phase.label) timer \(productivityEngine.pomodoro.formattedRemaining)")

        Spacer(minLength: 4)

        HStack(spacing: 4) {
            Button {
                productivityEngine.pomodoro.toggleStartPause()
            } label: {
                Image(systemName: productivityEngine.pomodoro.runState == .running ? "pause.fill" : "play.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(productivityEngine.pomodoro.runState == .running ? "Pause Pomodoro" : "Start Pomodoro")

            Button {
                productivityEngine.pomodoro.reset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reset Pomodoro")

            Button {
                productivityEngine.pomodoro.skipPhase()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip to next Pomodoro phase")
        }
    }

    @ViewBuilder
    private var calendarCompactItem: some View {
        if let message = productivityEngine.calendarPermission.userMessage {
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Open Settings") {
                productivityEngine.openCalendarPrivacySettings()
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.white, in: Capsule())
            .buttonStyle(.plain)
            .accessibilityLabel("Open Calendar Privacy Settings")
        } else if let event = productivityEngine.nextEvent {
            Text(event.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(productivityEngine.countdownText)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("Next event \(event.title) \(productivityEngine.countdownText)")
        } else {
            Text("No upcoming events today")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
        }
    }

    // MARK: - Optional File Shelf Strip (Indigo Tactile Drop Tray)

    private var fileShelfStrip: some View {
        let theme = DS.ModuleIdentity.forModule(.fileShelf)
        return HStack(spacing: 7) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isFileDropTargeted ? .white : theme.secondaryAccent)
                .frame(width: 20, height: 20)
                .background(
                    isFileDropTargeted ? theme.accent : theme.surfaceTint,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .accessibilityHidden(true)

            if fileShelfEngine.isEmpty {
                Text(isFileDropTargeted ? "Release to shelve files" : "Drop files here to hold references")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isFileDropTargeted ? Color.white : Color.white.opacity(0.65))
                    .lineLimit(1)
                Spacer()
            } else {
                Text("\(fileShelfEngine.items.count)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.secondaryAccent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(theme.accent.opacity(0.22), in: Capsule())

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(fileShelfEngine.items) { item in
                            fileShelfChip(item)
                        }
                    }
                }

                Button {
                    fileShelfEngine.clear()
                } label: {
                    Text("Clear")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Clear shelf references (original files are untouched)")
                .accessibilityLabel("Clear file shelf")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            isFileDropTargeted ? theme.accent.opacity(0.28) : theme.surfaceTint.opacity(0.65),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    isFileDropTargeted ? theme.secondaryAccent : theme.accent.opacity(0.4),
                    style: StrokeStyle(lineWidth: isFileDropTargeted ? 1.5 : 0.9, dash: fileShelfEngine.isEmpty ? [4, 3] : [])
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("File shelf")
    }

    private func fileShelfChip(_ item: FileShelfItem) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 13, height: 13)
                .accessibilityHidden(true)

            Text(item.fileName)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .frame(maxWidth: 110, alignment: .leading)

            Button {
                fileShelfEngine.removeItem(id: item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .buttonStyle(.plain)
            .help("Remove from shelf")
            .accessibilityLabel("Remove \(item.fileName) from shelf")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.white.opacity(0.12), in: Capsule())
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
        .contextMenu {
            Button("QuickLook Preview", systemImage: "eye") {
                fileShelfEngine.quickLook(item: item)
            }
            Button("Open", systemImage: "arrow.up.forward.app") {
                fileShelfEngine.openItem(item)
            }
            Button("Reveal in Finder", systemImage: "folder") {
                fileShelfEngine.revealInFinder(item: item)
            }
            Button("Copy Path", systemImage: "doc.on.doc") {
                fileShelfEngine.copyPath(for: item)
            }
            Divider()
            Button(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: item.isFavorite ? "star.slash" : "star") {
                fileShelfEngine.toggleFavorite(id: item.id)
            }
            Button("Remove from Shelf", systemImage: "xmark", role: .destructive) {
                fileShelfEngine.removeItem(id: item.id)
            }
        }
        .help("Drag \(item.fileName) out or right-click for actions")
        .accessibilityLabel(item.fileName)
        .accessibilityHint("Drag out to share or drop into another app")
    }

    // MARK: - Optional Clipboard, System Monitor & Weather Strips

    private var clipboardNotchStrip: some View {
        let theme = DS.ModuleIdentity.forModule(.clipboard)
        return HStack(spacing: 8) {
            Image(systemName: clipboardEngine.entries.first?.isLink == true ? "link" : "doc.on.clipboard")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 20, height: 20)
                .background(theme.surfaceTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

            if let latest = clipboardEngine.entries.first {
                Text(latest.content)
                    .font(.system(size: 10, weight: .medium, design: latest.isLink ? .monospaced : .default))
                    .foregroundStyle(.white.opacity(0.94))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    clipboardEngine.copyToPasteboard(latest)
                    withAnimation(reduceMotion ? nil : DS.Motion.quick) {
                        didCopyClipboardSnippet = true
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.2))
                        withAnimation(reduceMotion ? nil : DS.Motion.quick) {
                            didCopyClipboardSnippet = false
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: didCopyClipboardSnippet ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 8, weight: .bold))
                        Text(didCopyClipboardSnippet ? "Copied" : "Copy")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(didCopyClipboardSnippet ? .black : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(didCopyClipboardSnippet ? theme.secondaryAccent : theme.accent.opacity(0.4), in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Text("Clipboard history ready")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            LinearGradient(
                colors: [theme.accent.opacity(0.15), Color.white.opacity(0.04)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(theme.accent.opacity(0.32), lineWidth: 0.75)
        )
    }

    private var systemMonitorNotchStrip: some View {
        let s = systemMonitorEngine.snapshot
        let theme = DS.ModuleIdentity.forModule(.systemMonitor)
        let cpuVal = s.cpuUsagePercent ?? 0
        let ramFraction = s.memoryTotalGB > 0 ? (s.memoryUsedGB / s.memoryTotalGB) : 0

        return HStack(spacing: 10) {
            MiniTelemetryBar(
                label: "CPU",
                valueText: s.cpuUsagePercent.map { "\(Int($0.rounded()))%" } ?? "…",
                fraction: cpuVal / 100.0,
                tint: DS.telemetryColor(percent: cpuVal)
            )

            if s.memoryTotalGB > 0 {
                MiniTelemetryBar(
                    label: "RAM",
                    valueText: String(format: "%.1fG", s.memoryUsedGB),
                    fraction: ramFraction,
                    tint: DS.telemetryColor(percent: ramFraction * 100.0)
                )
            }

            if let battery = s.batteryPercent {
                HStack(spacing: 3) {
                    Image(systemName: s.isCharging ? "bolt.fill" : "battery.100")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(s.isCharging ? .yellow : (battery <= 20 ? .red : theme.accent))
                    Text("\(battery)%")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.white.opacity(0.08), in: Capsule())
            }

            if let free = s.storageFreeGB {
                Text(String(format: "%.0fG", free))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.68))
            }

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                Circle()
                    .fill(s.isNetworkConnected ? theme.accent : Color.orange)
                    .frame(width: 6, height: 6)
                Text(s.isNetworkConnected ? "ON" : "OFF")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .help(s.isNetworkConnected ? "Network online" : "Offline")
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Color(white: 0.09),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(theme.accent.opacity(0.32), lineWidth: 0.75)
        )
    }

    private var weatherNotchStrip: some View {
        let w = weatherEngine.snapshot
        let theme = DS.ModuleIdentity.forModule(.weather)

        return HStack(spacing: 8) {
            Image(systemName: w.symbolName)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 13, weight: .semibold))

            if let temp = w.formattedTemperature {
                Text(temp)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            }

            Text(w.statusNote ?? w.conditionDescription)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(1)

            if weatherEngine.isLocationDenied {
                Button("Settings") {
                    weatherEngine.openLocationSettings()
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.white, in: Capsule())
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Text(w.localTimeText)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(.black.opacity(0.38), in: Capsule())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            LinearGradient(
                colors: [theme.accent.opacity(0.24), Color(red: 0.16, green: 0.24, blue: 0.42).opacity(0.55)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(theme.accent.opacity(0.38), lineWidth: 0.75)
        )
    }
}

private struct WordYPositionsPreferenceKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Authentic MacBook notch extension shape: concave top ears that merge seamlessly
/// into the physical black bezel, with continuous rounded bottom corners.
private struct NotchContainerShape: Shape {
    let isAttachedToNotch: Bool
    let bottomRadius: CGFloat
    let topRadius: CGFloat
    let earRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard isAttachedToNotch, earRadius > 0 else {
            return RoundedRectangle(cornerRadius: bottomRadius, style: .continuous).path(in: rect)
        }

        let r = min(bottomRadius, rect.height / 2, rect.width / 4)
        let ear = min(earRadius, rect.width / 8)

        var path = Path()
        // Start at top-left outer ear flush with screen bezel
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Top edge across the entire width flush with top of screen
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        // Concave right ear curving inward
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )
        // Right side down to bottom-right corner
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - r))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        // Bottom edge
        path.addLine(to: CGPoint(x: rect.minX + ear + r, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.maxY - r),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        // Left side up to concave left ear
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}
