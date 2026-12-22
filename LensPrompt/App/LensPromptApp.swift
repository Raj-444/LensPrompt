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

            Button(notchEngine.scrollEngine.isPlayingOrCountingDown ? "Pause  (\(GlobalHotkeyAction.playPause.displayShortcut))" : "Play  (\(GlobalHotkeyAction.playPause.displayShortcut))") {
                if !notchEngine.isVisible {
                    notchEngine.show()
                }
                notchEngine.scrollEngine.togglePlayPause()
            }

            Button("Restart") {
                notchEngine.scrollEngine.restart()
            }

            Divider()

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
