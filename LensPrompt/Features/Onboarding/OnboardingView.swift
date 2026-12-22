import SwiftUI

/// Split-Pane Welcome Studio: Atmospheric dark MacBook notch hero on the left,
/// clean quick-start configuration and optional voice permission setup on the right.
struct OnboardingView: View {
    @Bindable var preferences: UserPreferences
    let notchEngine: NotchEngine
    let onFinish: () -> Void

    @State private var permissionState: SpeechPermissionState = SpeechPermissionManager.currentState()

    var body: some View {
        HStack(spacing: 0) {
            heroPane
                .frame(width: 250)

            Divider()

            setupPane
                .frame(width: 370)
        }
        .frame(width: 620, height: 430)
        .preferredColorScheme(preferences.appTheme.colorScheme)
    }

    private var heroPane: some View {
        VStack(spacing: 0) {
            // Subtle MacBook notch silhouette at the top edge
            ZStack {
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 12,
                    bottomTrailingRadius: 12,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .fill(.black)
                .frame(width: 112, height: 22)

                Circle()
                    .fill(Color(red: 0.14, green: 0.25, blue: 0.38))
                    .frame(width: 6, height: 6)
                    .overlay(
                        Circle()
                            .fill(Color.cyan.opacity(0.65))
                            .frame(width: 2, height: 2)
                            .offset(x: -1, y: -1)
                    )
            }
            .padding(.bottom, 26)

            Spacer()

            Image("LensPromptLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 88, height: 88)
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("LensPrompt")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)

                Text("One Notch.\nMultiple Possibilities.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 14)

            Spacer()

            HStack(spacing: 8) {
                ForEach(
                    [ModuleIdentifier.music, .productivity, .fileShelf, .systemMonitor, .weather],
                    id: \.self
                ) { module in
                    ModuleIconBadge(module: module, size: 22)
                }
            }
            .padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.16),
                    Color(red: 0.04, green: 0.05, blue: 0.08)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var setupPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set Up Your Prompter")
                    .font(.title2.bold())
                Text("Everything runs privately on your Mac. Optional modules stay off until you turn them on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 12) {
                featureBullet(
                    icon: "rectangle.topthird.inset.filled",
                    tint: .accentColor,
                    title: "Camera-Line Reading",
                    detail: "Extends naturally from your notch and floats above full-screen apps without stealing focus."
                )

                featureBullet(
                    icon: "waveform",
                    tint: .green,
                    title: "On-Device Voice Tracking",
                    detail: "Follows your voice using Apple SpeechAnalyzer with zero cloud accounts."
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Reading Mode") {
                    Picker("Default Mode", selection: $preferences.defaultReadingMode) {
                        ForEach(PrompterMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                }

                LabeledContent("Overlay Size") {
                    Picker("Default Size", selection: $preferences.defaultPanelSize) {
                        ForEach(NotchPanelSize.allCases, id: \.self) { size in
                            Text(size.label).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                }
            }

            HStack(spacing: 10) {
                Image(systemName: permissionState.isGranted ? "checkmark.circle.fill" : "mic.circle.fill")
                    .foregroundStyle(permissionState.isGranted ? .green : .secondary)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 1) {
                    Text(permissionState.isGranted ? "Voice Access Ready" : "Voice Permissions")
                        .font(.caption.weight(.semibold))
                    Text(permissionState.isGranted ? "Microphone & Speech enabled." : "Optional — needed only for Voice mode.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if !permissionState.isGranted {
                    Button("Grant") {
                        Task { @MainActor in
                            permissionState = await SpeechPermissionManager.requestPermissionsIfNeeded()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Spacer()

            HStack {
                Spacer()
                Button("Start Using LensPrompt") {
                    preferences.hasCompletedOnboarding = true
                    notchEngine.setPrompterMode(preferences.defaultReadingMode)
                    notchEngine.setSize(preferences.defaultPanelSize, animated: false)
                    notchEngine.applyPreferences()
                    onFinish()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .accessibilityHint("Completes setup and opens the LensPrompt dashboard")
            }
        }
        .padding(24)
    }

    private func featureBullet(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
