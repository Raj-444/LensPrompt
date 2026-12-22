import Foundation
import Testing
@testable import LensPrompt

@Suite("File Shelf")
@MainActor
struct FileShelfTests {
    @Test
    func offByDefaultInUserPreferences() {
        let suiteName = "com.lensprompt.fileshelf.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.fileShelfEnabled)
    }

    @Test
    func holdsReferencesDeduplicatesAndNeverDeletesOriginalFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileA = tempDir.appendingPathComponent("Deck.pdf")
        let fileB = tempDir.appendingPathComponent("Notes.md")
        try "deck".write(to: fileA, atomically: true, encoding: .utf8)
        try "notes".write(to: fileB, atomically: true, encoding: .utf8)

        let shelf = FileShelfEngine()
        #expect(shelf.isEmpty)

        // Adds valid file URLs, ignores non-file URLs and duplicates.
        let nonFileURL = URL(string: "https://example.com/file.pdf")!
        let added = shelf.addFiles([fileA, fileB, fileA, nonFileURL])
        #expect(added == 2)
        #expect(shelf.items.count == 2)

        // Category classification, favorites, and search.
        #expect(shelf.filteredItems(category: .pdf).map(\.fileName) == ["Deck.pdf"])
        #expect(shelf.filteredItems(category: .document).map(\.fileName) == ["Notes.md"])
        #expect(shelf.filteredItems(category: .all, searchQuery: "deck").map(\.fileName) == ["Deck.pdf"])

        if let pdfItem = shelf.filteredItems(category: .pdf).first {
            shelf.toggleFavorite(id: pdfItem.id)
            #expect(shelf.filteredItems(category: .favorites).count == 1)
        }

        // Missing file detection when original is removed externally.
        try FileManager.default.removeItem(at: fileB)
        shelf.refreshAvailability()
        let notesItem = shelf.items.first { $0.fileName == "Notes.md" }
        #expect(notesItem?.isMissing == true)

        // Clearing the shelf leaves remaining original files intact on disk.
        shelf.clear()
        #expect(shelf.isEmpty)
        #expect(FileManager.default.fileExists(atPath: fileA.path))
    }
}
