import SwiftData
import SwiftUI

@main
struct LensPromptApp: App {
    @Environment(\.openWindow) private var openWindow
    @State private var notchEngine = NotchEngine()

    private let modelContainer: ModelContainer

    init() {
        do {
            self.modelContainer = try ScriptStorageService.makeModelContainer()
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup("LensPrompt", id: "main") {
            DashboardView(notchEngine: notchEngine)
                .preferredColorScheme(.dark)
        }
        .modelContainer(modelContainer)
        .defaultSize(width: 960, height: 620)

        MenuBarExtra("LensPrompt", systemImage: "text.viewfinder") {
            if let title = notchEngine.activeScriptTitle {
                Text(title)
                    .font(.caption)
                Divider()
            }

            Button(notchEngine.isVisible ? "Hide Prompter  (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))" : "Show Prompter  (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))") {
                notchEngine.toggleVisibility()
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

            Divider()

            Button("Quit LensPrompt") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
