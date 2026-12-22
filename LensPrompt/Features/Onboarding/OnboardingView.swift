import SwiftUI

struct OnboardingView: View {
    @Bindable var preferences: UserPreferences
    let notchEngine: NotchEngine
    let onFinish: () -> Void

    @State private var permissionState: SpeechPermissionState = SpeechPermissionManager.currentState()

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 10) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(Color.accentColor.opacity(0.22), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )
                    .accessibilityHidden(true)

                Text("Welcome to LensPrompt")
                    .font(.system(size: 26, weight: .bold))

                Text("Deliver natural presentations right below your MacBook camera — with smooth manual scrolling or on-device voice tracking.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            VStack(alignment: .leading, spacing: 14) {
                featureRow(
                    icon: "rectangle.topthird.inset.filled",
                    title: "Notch-Aligned Overlay",
                    detail: "Floats above all apps and full-screen Spaces without stealing keyboard focus."
                )

                featureRow(
                    icon: "waveform",
                    title: "On-Device Voice Tracking",
                    detail: "Follows your spoken words privately on your Mac. No cloud account required."
                )

                featureRow(
                    icon: "lock.shield",
                    title: "Permissions",
                    detail: "Microphone and Speech Recognition are only used while Voice Tracking is active."
                )
            }
            .padding(16)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Picker("Default Mode", selection: $preferences.defaultReadingMode) {
                        ForEach(PrompterMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Default reading mode")

                    Picker("Default Size", selection: $preferences.defaultPanelSize) {
                        ForEach(NotchPanelSize.allCases, id: \.self) { size in
                            Text(size.label).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Default prompter size")
                }

                HStack {
                    Label(
                        permissionState.isGranted ? "Microphone & Speech granted" : "Optional: Grant voice permissions now",
                        systemImage: permissionState.isGranted ? "checkmark.circle.fill" : "mic.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(permissionState.isGranted ? .green : .secondary)

                    Spacer()

                    if !permissionState.isGranted {
                        Button("Grant Access") {
                            Task { @MainActor in
                                permissionState = await SpeechPermissionManager.requestPermissionsIfNeeded()
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.top, 4)
            }

            HStack {
                Spacer()
                Button("Get Started") {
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
        .padding(28)
        .frame(width: 520)
        .preferredColorScheme(preferences.appTheme.colorScheme)
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
