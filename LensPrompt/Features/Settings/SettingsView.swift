import AVFoundation
import EventKit
import Speech
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var preferences: UserPreferences
    let notchEngine: NotchEngine

    @State private var permissionState: SpeechPermissionState = SpeechPermissionManager.currentState()
    @State private var didResetPositions = false

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "textformat")
                }

            voiceTab
                .tabItem {
                    Label("Voice", systemImage: "waveform")
                }

            modulesTab
                .tabItem {
                    Label("Modules", systemImage: "square.grid.2x2")
                }

            shortcutsTab
                .tabItem {
                    Label("Shortcuts", systemImage: "command")
                }

            privacyTab
                .tabItem {
                    Label("Privacy", systemImage: "hand.raised")
                }

            aboutTab
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 560, height: 470)
        .preferredColorScheme(preferences.appTheme.colorScheme)
        .onAppear {
            permissionState = SpeechPermissionManager.currentState()
            notchEngine.voiceTrackingEngine.refreshMicrophones()
            notchEngine.voiceTrackingEngine.checkModelStatus()
        }
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section("Startup") {
                Toggle("Launch LensPrompt at login", isOn: $preferences.launchAtLogin)
                    .accessibilityHint("Automatically opens LensPrompt when you log into your Mac")
            }

            Section("Reading Defaults") {
                Picker("Default reading mode", selection: $preferences.defaultReadingMode) {
                    ForEach(PrompterMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .onChange(of: preferences.defaultReadingMode) { _, newMode in
                    notchEngine.setPrompterMode(newMode)
                }

                Picker("Default prompter size", selection: $preferences.defaultPanelSize) {
                    ForEach(NotchPanelSize.allCases, id: \.self) { size in
                        Text(size.label).tag(size)
                    }
                }
                .onChange(of: preferences.defaultPanelSize) { _, newSize in
                    notchEngine.setSize(newSize, animated: true)
                }

                Picker("Default scroll speed", selection: $preferences.defaultScrollSpeedPreset) {
                    ForEach(ScrollSpeedPreset.allCases, id: \.self) { preset in
                        Text(preset.label).tag(preset)
                    }
                }
                .onChange(of: preferences.defaultScrollSpeedPreset) { _, _ in
                    notchEngine.applyPreferences()
                }

                if preferences.defaultScrollSpeedPreset == .custom {
                    HStack {
                        Text("Custom speed")
                        Slider(
                            value: $preferences.defaultCustomSpeed,
                            in: ScrollSpeedPreset.minimumSpeed...ScrollSpeedPreset.maximumSpeed,
                            step: 2
                        )
                        .accessibilityLabel("Custom scroll speed")
                        .accessibilityValue("\(Int(preferences.defaultCustomSpeed)) points per second")
                        Text("\(Int(preferences.defaultCustomSpeed)) pt/s")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 56, alignment: .trailing)
                    }
                    .onChange(of: preferences.defaultCustomSpeed) { _, _ in
                        notchEngine.applyPreferences()
                    }
                }

                Toggle("3-second countdown before scrolling", isOn: $preferences.countdownEnabled)
                    .onChange(of: preferences.countdownEnabled) { _, enabled in
                        notchEngine.scrollEngine.isCountdownEnabled = enabled
                    }
            }

            Section("Welcome") {
                Button("Show Welcome Screen Again") {
                    preferences.hasCompletedOnboarding = false
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Appearance

    private var appearanceTab: some View {
        Form {
            Section("Preview") {
                appearancePreviewCard
            }

            Section("Theme & Typography") {
                Picker("App theme", selection: $preferences.appTheme) {
                    ForEach(AppThemeOption.allCases, id: \.self) { theme in
                        Text(theme.label).tag(theme)
                    }
                }

                Picker("Font", selection: $preferences.fontFamily) {
                    ForEach(PrompterFontFamily.allCases) { family in
                        Text(family.label).tag(family)
                    }
                }

                Picker("Font weight", selection: $preferences.fontWeight) {
                    ForEach(PrompterFontWeight.allCases) { weight in
                        Text(weight.label).tag(weight)
                    }
                }

                Picker("Text color", selection: $preferences.textColorOption) {
                    ForEach(PrompterTextColor.allCases) { colorOption in
                        Text(colorOption.label).tag(colorOption)
                    }
                }

                Picker("Text alignment", selection: $preferences.textAlignment) {
                    ForEach(PrompterTextAlignment.allCases) { alignment in
                        Text(alignment.label).tag(alignment)
                    }
                }

                HStack {
                    Text("Font size")
                    Slider(value: $preferences.fontSize, in: 14...32, step: 1)
                        .accessibilityLabel("Prompter font size")
                        .accessibilityValue("\(Int(preferences.fontSize)) points")
                    Text("\(Int(preferences.fontSize)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }

            Section("Layout & Visual Effects") {
                HStack {
                    Text("Background opacity")
                    Slider(value: $preferences.backgroundOpacity, in: 0.55...1.0, step: 0.05)
                        .accessibilityLabel("Background opacity")
                        .accessibilityValue("\(Int((preferences.backgroundOpacity * 100).rounded())) percent")
                    Text("\(Int((preferences.backgroundOpacity * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("Line spacing")
                    Slider(value: $preferences.lineSpacing, in: 2...16, step: 1)
                        .accessibilityLabel("Line spacing")
                        .accessibilityValue("\(Int(preferences.lineSpacing)) points")
                    Text("\(Int(preferences.lineSpacing)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("Paragraph spacing")
                    Slider(value: $preferences.paragraphSpacing, in: 6...24, step: 2)
                        .accessibilityLabel("Paragraph spacing")
                        .accessibilityValue("\(Int(preferences.paragraphSpacing)) points")
                    Text("\(Int(preferences.paragraphSpacing)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                Toggle("Highlight current spoken word", isOn: $preferences.highlightCurrentWord)
                Toggle("Dim previously spoken text", isOn: $preferences.dimPreviousText)
                Toggle("Mirror text horizontally (glass teleprompter rig)", isOn: $preferences.mirrorText)
            }

            Section {
                Button("Reset Appearance to Defaults") {
                    preferences.resetAppearanceToDefaults()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appearancePreviewCard: some View {
        let baseColor = preferences.textColorOption.color
        return VStack(spacing: 0) {
            // Mini MacBook notch bezel bar
            ZStack {
                HStack {
                    Circle()
                        .fill(.green)
                        .frame(width: 5, height: 5)
                    Text("LensPrompt")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Image(systemName: "eye.slash")
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 12)

                Circle()
                    .fill(Color(red: 0.14, green: 0.25, blue: 0.38))
                    .frame(width: 6, height: 6)
            }
            .frame(height: 18)

            VStack(alignment: preferences.textAlignment.horizontalAlignment, spacing: preferences.paragraphSpacing / 2) {
                HStack(spacing: 4) {
                    Text("Keep your eyes")
                        .foregroundStyle(preferences.dimPreviousText ? baseColor.opacity(0.4) : baseColor.opacity(0.95))
                    Text("near")
                        .foregroundStyle(baseColor)
                        .padding(.horizontal, preferences.highlightCurrentWord ? 4 : 0)
                        .background(
                            preferences.highlightCurrentWord ? Color.accentColor.opacity(0.55) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 4)
                        )
                    Text("the camera.")
                        .foregroundStyle(baseColor.opacity(0.95))
                }
                .font(preferences.prompterFont(for: .compact))
            }
            .frame(maxWidth: .infinity, alignment: preferences.textAlignment.frameAlignment)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .scaleEffect(x: preferences.mirrorText ? -1 : 1, y: 1)
        }
        .background(Color.black.opacity(preferences.backgroundOpacity), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Teleprompter appearance preview")
    }

    // MARK: - Voice

    private var voiceTab: some View {
        Form {
            Section("Microphone") {
                Picker("Input device", selection: Binding(
                    get: { notchEngine.voiceTrackingEngine.selectedMicrophoneID ?? 0 },
                    set: { notchEngine.voiceTrackingEngine.selectMicrophone($0) }
                )) {
                    ForEach(notchEngine.voiceTrackingEngine.availableMicrophones) { device in
                        Text(device.name).tag(device.id)
                    }
                }

                Button("Refresh Microphones") {
                    notchEngine.voiceTrackingEngine.refreshMicrophones()
                }
            }

            Section("Speech Recognition") {
                Picker("Speech engine", selection: $preferences.speechBackend) {
                    ForEach(SpeechBackend.allCases) { backend in
                        Text(backend.label).tag(backend)
                    }
                }
                .onChange(of: preferences.speechBackend) { _, newBackend in
                    notchEngine.voiceTrackingEngine.setSpeechBackend(newBackend)
                }

                Text(preferences.speechBackend.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("Language", value: "English (US) — On-device")
                LabeledContent("Model status", value: notchEngine.voiceTrackingEngine.modelStatus.label)

                HStack {
                    Text("Match threshold")
                    Slider(value: $preferences.recognitionSensitivity, in: 0.35...0.70, step: 0.05)
                        .accessibilityLabel("Voice recognition match threshold")
                        .accessibilityValue("\(Int((preferences.recognitionSensitivity * 100).rounded())) percent")
                    Text("\(Int((preferences.recognitionSensitivity * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                .onChange(of: preferences.recognitionSensitivity) { _, newValue in
                    notchEngine.voiceTrackingEngine.updateAlignmentSensitivity(newValue)
                }

                Text("Lower threshold advances more easily with slight pronunciation differences; higher threshold is stricter against off-script talking.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Optional Modules

    private var modulesTab: some View {
        Form {
            Section {
                Toggle("Enable Hand Gestures", isOn: Binding(
                    get: { preferences.handGesturesEnabled },
                    set: { notchEngine.setHandGesturesEnabled($0) }
                ))
                .accessibilityHint("Uses your camera at a low frame rate while the prompter is open to recognize hand gestures")

                if preferences.handGesturesEnabled {
                    LabeledContent("Camera status") {
                        Text(notchEngine.handGestureEngine.isCameraActive ? "Active (Prompter open)" : "Standby (Opens with prompter)")
                            .foregroundStyle(notchEngine.handGestureEngine.isCameraActive ? .green : .secondary)
                    }

                    Picker("Pinch gesture action", selection: $preferences.gesturePinchAction) {
                        ForEach(HandGestureAction.allCases) { action in
                            Text(action.label).tag(action)
                        }
                    }
                    .onChange(of: preferences.gesturePinchAction) { _, _ in
                        notchEngine.handGestureEngine.updateConfiguration(preferences.handGestureConfiguration)
                    }

                    HStack {
                        Text("Hold duration")
                        Slider(value: $preferences.gestureHoldDuration, in: 0.25...1.0, step: 0.05)
                        Text(String(format: "%.2fs", preferences.gestureHoldDuration))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .onChange(of: preferences.gestureHoldDuration) { _, _ in
                        notchEngine.handGestureEngine.updateConfiguration(preferences.handGestureConfiguration)
                    }

                    HStack {
                        Text("Cooldown")
                        Slider(value: $preferences.gestureCooldownDuration, in: 0.6...2.5, step: 0.1)
                        Text(String(format: "%.1fs", preferences.gestureCooldownDuration))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .onChange(of: preferences.gestureCooldownDuration) { _, _ in
                        notchEngine.handGestureEngine.updateConfiguration(preferences.handGestureConfiguration)
                    }

                    if let message = notchEngine.handGestureEngine.permissionState.userMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Button("Open Camera Privacy Settings") {
                            notchEngine.handGestureEngine.openCameraPrivacySettings()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("• Open palm (hold): Play / Pause")
                    Text("• Two fingers (hold): Next section")
                    Text("• Pinch (hold): \(preferences.gesturePinchAction.label)")
                    Text("• Closed fist (hold): Hide overlay")
                    Text("• Swipe left / right: Previous / Next section")
                    Text("• Thumb up / down (hold): Faster / Slower")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                Text("Off by default. When disabled, Hand Gestures uses zero CPU and never requests camera access. Camera frames are processed strictly in memory and are never saved or sent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                moduleSectionHeader(.handGestures, title: "Hand Gestures (On-Device)")
            }

            Section {
                Toggle("Enable Music Controls", isOn: Binding(
                    get: { preferences.musicModuleEnabled },
                    set: { notchEngine.setMusicModuleEnabled($0) }
                ))
                .accessibilityHint("Shows track title, artist, and playback controls in the notch when the prompter is not running")

                if preferences.musicModuleEnabled {
                    LabeledContent("Status") {
                        Text(musicStatusLabel)
                            .foregroundStyle(.secondary)
                    }

                    if case .permissionDenied = notchEngine.musicEngine.state {
                        HStack(spacing: 10) {
                            Button("Open Automation Settings") {
                                notchEngine.musicEngine.openAutomationSettings()
                            }
                            Button("Retry") {
                                notchEngine.musicEngine.retryAfterPermissionChange()
                            }
                        }
                    }
                }

                Text("Off by default. Uses public Apple Events for Apple Music and Spotify only (no private APIs), never launches closed apps, and automatically hides while you are reading a script.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                moduleSectionHeader(.music, title: "Music Controls (Apple Music & Spotify)")
            }

            Section {
                Toggle("Enable Productivity Module", isOn: Binding(
                    get: { preferences.productivityModuleEnabled },
                    set: { notchEngine.setProductivityModuleEnabled($0) }
                ))
                .accessibilityHint("Shows either a Pomodoro timer or a read-only countdown to your next calendar event in the notch")

                if preferences.productivityModuleEnabled {
                    Picker("Compact notch item", selection: Binding(
                        get: { notchEngine.productivityEngine.activeItem },
                        set: { notchEngine.productivityEngine.selectItem($0) }
                    )) {
                        ForEach(ProductivityItemKind.allCases, id: \.self) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let message = notchEngine.productivityEngine.calendarPermission.userMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Button("Open Calendar Privacy Settings") {
                            notchEngine.productivityEngine.openCalendarPrivacySettings()
                        }
                    }
                }

                Text("Off by default. Shows one compact item at a time in the notch when not reading. Calendar access is read-only and requested only when you select Next Event.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                moduleSectionHeader(.productivity, title: "Productivity (Pomodoro & Next Event)")
            }

            Section {
                Toggle("Enable File Shelf", isOn: Binding(
                    get: { preferences.fileShelfEnabled },
                    set: { notchEngine.setFileShelfEnabled($0) }
                ))
                .accessibilityHint("Drag files onto the notch to hold references and drag them out again")

                if preferences.fileShelfEnabled {
                    LabeledContent("Held files") {
                        Text("\(notchEngine.fileShelfEngine.items.count)")
                            .foregroundStyle(.secondary)
                    }

                    if !notchEngine.fileShelfEngine.isEmpty {
                        Button("Clear Shelf") {
                            notchEngine.fileShelfEngine.clear()
                        }
                    }
                }

                Text("Off by default. Holds lightweight URL references to dropped files only — never moves, copies, or deletes your original files.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                moduleSectionHeader(.fileShelf, title: "File Shelf")
            }

            Section {
                Toggle("Enable Clipboard Manager", isOn: Binding(
                    get: { preferences.clipboardEnabled },
                    set: { notchEngine.setClipboardEnabled($0) }
                ))
                Toggle("Enable System Monitor", isOn: Binding(
                    get: { preferences.systemMonitorEnabled },
                    set: { notchEngine.setSystemMonitorEnabled($0) }
                ))
                Toggle("Enable Weather & Time", isOn: Binding(
                    get: { preferences.weatherEnabled },
                    set: { notchEngine.setWeatherEnabled($0) }
                ))
            } header: {
                moduleSectionHeader(.systemMonitor, title: "Utility Widgets")
            }
        }
        .formStyle(.grouped)
    }

    private func moduleSectionHeader(_ module: ModuleIdentifier, title: String) -> some View {
        HStack(spacing: 7) {
            ModuleIconBadge(module: module, size: 18)
            Text(title)
        }
    }

    private var musicStatusLabel: String {
        switch notchEngine.musicEngine.state {
        case .disabled: "Disabled"
        case .noPlayerRunning: "Apple Music & Spotify closed"
        case .idle(let app): "\(app.displayName) open (idle)"
        case .active(let track): "\(track.player.displayName): \(track.title)"
        case .permissionDenied(let app): "Permission denied for \(app.displayName)"
        case .error(let message): message
        }
    }

    // MARK: - Shortcuts

    private var shortcutsTab: some View {
        Form {
            Section("Global Hotkeys (work in any app)") {
                ForEach(GlobalHotkeyAction.allCases, id: \.self) { action in
                    LabeledContent(action.label) {
                        Text(action.displayShortcut)
                            .font(.system(.caption, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    }
                }
            }

            Section("Application Shortcuts") {
                shortcutRow("New Script", keys: "⌘N")
                shortcutRow("Import TXT / Markdown", keys: "⌘I")
                shortcutRow("Start Prompter", keys: "⌘↩")
                shortcutRow("Settings", keys: "⌘,")
                shortcutRow("Quit LensPrompt", keys: "⌘Q")
            }
        }
        .formStyle(.grouped)
    }

    private func shortcutRow(_ title: String, keys: String) -> some View {
        LabeledContent(title) {
            Text(keys)
                .font(.system(.caption, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
        }
    }

    // MARK: - Privacy

    private var privacyTab: some View {
        Form {
            Section("Permissions") {
                permissionStatusRow(
                    title: "Microphone",
                    status: microphoneStatusLabel,
                    isGranted: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
                )
                permissionStatusRow(
                    title: "Speech Recognition",
                    status: speechStatusLabel,
                    isGranted: SFSpeechRecognizer.authorizationStatus() == .authorized
                )
                permissionStatusRow(
                    title: "Camera (Hand Gestures)",
                    status: cameraStatusLabel,
                    isGranted: AVCaptureDevice.authorizationStatus(for: .video) == .authorized
                )
                permissionStatusRow(
                    title: "Calendars (Productivity)",
                    status: calendarStatusLabel,
                    isGranted: EKEventStore.authorizationStatus(for: .event) == .fullAccess
                )

                HStack(spacing: 10) {
                    Button("Request Voice Permissions") {
                        Task { @MainActor in
                            permissionState = await SpeechPermissionManager.requestPermissionsIfNeeded()
                        }
                    }

                    Button("Open System Settings") {
                        SpeechPermissionManager.openPrivacySettings(for: permissionState)
                    }
                }
            }

            Section("Local-First Privacy") {
                Text("Your scripts are stored locally on your Mac with no account or cloud sync. Voice tracking uses Apple's on-device SpeechAnalyzer framework, and microphone capture stops immediately when tracking pauses or stops. Depending on macOS configuration, Apple speech services may download language assets from Apple.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Reading Data") {
                Button("Reset All Saved Reading Positions", role: .destructive) {
                    resetAllReadingPositions()
                }
                if didResetPositions {
                    Text("All saved reading positions have been reset to the top.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - About

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer()

            Image("LensPromptLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 84, height: 84)
                .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                .accessibilityHidden(true)

            Text("LensPrompt")
                .font(.title.bold())

            Text("Version \(appVersionString)")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("A native macOS notch teleprompter designed to make reading a script feel like a natural conversation with the camera.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func permissionStatusRow(title: String, status: String, isGranted: Bool) -> some View {
        LabeledContent(title) {
            Text(status)
                .foregroundStyle(isGranted ? .green : .secondary)
        }
    }

    private var microphoneStatusLabel: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: "Granted"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not Requested"
        @unknown default: "Unknown"
        }
    }

    private var speechStatusLabel: String {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: "Granted"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not Requested"
        @unknown default: "Unknown"
        }
    }

    private var cameraStatusLabel: String {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: "Granted"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not Requested"
        @unknown default: "Unknown"
        }
    }

    private var calendarStatusLabel: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: "Granted"
        case .denied, .writeOnly: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not Requested"
        @unknown default: "Unknown"
        }
    }

    private var appVersionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    private func resetAllReadingPositions() {
        let descriptor = FetchDescriptor<Script>()
        if let scripts = try? modelContext.fetch(descriptor) {
            for script in scripts {
                script.savedScrollOffset = 0
            }
            try? modelContext.save()
            didResetPositions = true
        }
    }
}
