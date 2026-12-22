import Foundation
import Testing
@testable import LensPrompt

@Suite("Clipboard Manager and System Monitor")
@MainActor
struct ClipboardAndSystemMonitorTests {
    @Test
    func clipboardOffByDefaultSkipsConcealedItemsAndFiltersLinksAndFavorites() {
        let suiteName = "com.lensprompt.phase9.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.clipboardEnabled)
        #expect(!prefs.systemMonitorEnabled)

        let clipboard = ClipboardManagerEngine()
        #expect(!clipboard.isTimerActive)

        #expect(clipboard.recordText("Hello LensPrompt"))
        #expect(clipboard.recordText("https://apple.com/macos"))
        // Concealed / password-manager entries must never be recorded.
        #expect(!clipboard.recordText("super-secret-password", isConcealed: true))
        #expect(clipboard.entries.count == 2)

        #expect(clipboard.filteredEntries(filter: .links).count == 1)
        #expect(clipboard.filteredEntries(filter: .all, searchQuery: "apple").count == 1)

        let firstID = clipboard.entries[0].id
        clipboard.toggleFavorite(id: firstID)
        #expect(clipboard.filteredEntries(filter: .favorites).count == 1)

        clipboard.clearHistory(keepFavorites: true)
        #expect(clipboard.entries.count == 1)
        clipboard.clearHistory(keepFavorites: false)
        #expect(clipboard.entries.isEmpty)
    }

    @Test
    func systemMonitorSamplesDocumentedMetricsAndStopsTimersWhenDisabled() {
        let monitor = SystemMonitorEngine()
        #expect(!monitor.isTimerActive)

        monitor.sampleNow()
        #expect(monitor.snapshot.memoryTotalGB > 0)
        #expect(monitor.snapshot.storageTotalGB ?? 0 > 0)

        monitor.setPrompterVisible(true)
        monitor.setEnabled(true)
        #expect(monitor.isTimerActive)

        monitor.setPrompterReading(true)
        #expect(!monitor.isTimerActive)

        monitor.setEnabled(false)
        #expect(!monitor.isTimerActive)
    }
}
