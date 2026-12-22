import SwiftUI

@main
struct LensPromptApp: App {
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("LensPrompt", id: "main") {
            MainWindowView()
        }
        .defaultSize(width: 800, height: 520)

        MenuBarExtra("LensPrompt", systemImage: "text.viewfinder") {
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

private struct MainWindowView: View {
    var body: some View {
        Color.clear
            .frame(minWidth: 480, minHeight: 320)
    }
}
