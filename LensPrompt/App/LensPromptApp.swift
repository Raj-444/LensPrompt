import SwiftData
import SwiftUI

@main
struct LensPromptApp: App {
    @Environment(\.openWindow) private var openWindow
    @State private var preferences: UserPreferences
    @State private var notchEngine: NotchEngine

    private let modelContainer: ModelContainer

    init() {
        let prefs = UserPreferences()
        let engine = NotchEngine(preferences: prefs)
        _preferences = State(initialValue: prefs)
        _notchEngine = State(initialValue: engine)

        do {
            let container = try ScriptStorageService.makeModelContainer()
            self.modelContainer = container
            engine.productivityEngine.attachModelContext(container.mainContext)
            engine.productivityEngine.breakRemindersEnabled = prefs.breakRemindersEnabled
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup("LensPrompt", id: "main") {
            DashboardView(notchEngine: notchEngine)
                .preferredColorScheme(preferences.appTheme.colorScheme)
                .onAppear {
                    if let logo = NSImage(named: "LensPromptLogo") {
                        NSApp.applicationIconImage = logo
                    }
                }
                .sheet(isPresented: Binding(
                    get: { !preferences.hasCompletedOnboarding },
                    set: { isPresented in
                        if !isPresented {
                            preferences.hasCompletedOnboarding = true
                        }
                    }
                )) {
                    OnboardingView(preferences: preferences, notchEngine: notchEngine) {}
                }
        }
        .modelContainer(modelContainer)
        .defaultSize(width: 960, height: 620)

        Settings {
            SettingsView(preferences: preferences, notchEngine: notchEngine)
                .modelContainer(modelContainer)
        }

        MenuBarExtra("LensPrompt", systemImage: "text.viewfinder") {
            if let title = notchEngine.activeScriptTitle {
                Text(title)
                    .font(.caption)
                Divider()
            }

            Button(notchEngine.isVisible ? "Hide Prompter  (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))" : "Show Prompter  (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))") {
                notchEngine.toggleVisibility()
            }

            Button(notchEngine.isFocusMode ? "Exit Focus Mode  (\(GlobalHotkeyAction.toggleFocusMode.displayShortcut))" : "Focus Mode  (\(GlobalHotkeyAction.toggleFocusMode.displayShortcut))") {
                if !notchEngine.isVisible {
                    notchEngine.show()
                }
                notchEngine.toggleFocusMode()
            }

            Button(preferences.handGesturesEnabled ? "✓ Hand Gestures" : "Hand Gestures") {
                notchEngine.setHandGesturesEnabled(!preferences.handGesturesEnabled)
            }

            Button(preferences.musicModuleEnabled ? "✓ Music Controls" : "Music Controls") {
                notchEngine.setMusicModuleEnabled(!preferences.musicModuleEnabled)
            }

            Button(preferences.productivityModuleEnabled ? "✓ Productivity" : "Productivity") {
                notchEngine.setProductivityModuleEnabled(!preferences.productivityModuleEnabled)
            }

            Button(preferences.fileShelfEnabled ? "✓ File Shelf" : "File Shelf") {
                notchEngine.setFileShelfEnabled(!preferences.fileShelfEnabled)
            }

            Menu("Mode: \(notchEngine.prompterMode.label)") {
                ForEach(PrompterMode.allCases, id: \.self) { mode in
                    Button {
                        notchEngine.setPrompterMode(mode)
                    } label: {
                        if notchEngine.prompterMode == mode {
                            Text("✓ \(mode.label)")
                        } else {
                            Text(mode.label)
                        }
                    }
                }
            }

            if notchEngine.prompterMode == .voice {
                Button(notchEngine.voiceTrackingEngine.isListening ? "Stop Voice Tracking  (\(GlobalHotkeyAction.playPause.displayShortcut))" : "Start Voice Tracking  (\(GlobalHotkeyAction.playPause.displayShortcut))") {
                    if !notchEngine.isVisible {
                        notchEngine.show()
                    }
                    notchEngine.voiceTrackingEngine.toggleTracking()
                }

                Menu("Microphone: \(notchEngine.voiceTrackingEngine.selectedMicrophoneName)") {
                    ForEach(notchEngine.voiceTrackingEngine.availableMicrophones) { device in
                        Button {
                            notchEngine.voiceTrackingEngine.selectMicrophone(device.id)
                        } label: {
                            if notchEngine.voiceTrackingEngine.selectedMicrophoneID == device.id {
                                Text("✓ \(device.name)")
                            } else {
                                Text(device.name)
                            }
                        }
                    }
                }
            } else {
                Button(notchEngine.scrollEngine.isPlayingOrCountingDown ? "Pause  (\(GlobalHotkeyAction.playPause.displayShortcut))" : "Play  (\(GlobalHotkeyAction.playPause.displayShortcut))") {
                    if !notchEngine.isVisible {
                        notchEngine.show()
                    }
                    notchEngine.scrollEngine.togglePlayPause()
                }

                Button("Restart") {
                    notchEngine.scrollEngine.restart()
                }

                Menu("Speed: \(notchEngine.scrollEngine.speedPreset.label) (\(Int(notchEngine.scrollEngine.effectiveSpeed)) pt/s)") {
                    ForEach(ScrollSpeedPreset.allCases, id: \.self) { preset in
                        Button {
                            notchEngine.scrollEngine.selectSpeedPreset(preset)
                        } label: {
                            if notchEngine.scrollEngine.speedPreset == preset {
                                Text("✓ \(preset.label)")
                            } else {
                                Text(preset.label)
                            }
                        }
                    }

                    Divider()

                    Button("Faster  (\(GlobalHotkeyAction.faster.displayShortcut))") {
                        notchEngine.scrollEngine.increaseSpeed()
                    }

                    Button("Slower  (\(GlobalHotkeyAction.slower.displayShortcut))") {
                        notchEngine.scrollEngine.decreaseSpeed()
                    }
                }
            }

            Button("Size: \(notchEngine.panelSize.toggled.label)") {
                notchEngine.toggleSize(animated: true)
            }
            .disabled(!notchEngine.isVisible)

            Divider()

            Button("Open LensPrompt") {
                openWindow(id: "main")
                NSApp.activate()
            }

            SettingsLink {
                Text("Settings…")
            }

            Divider()

            Button("Quit LensPrompt") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
