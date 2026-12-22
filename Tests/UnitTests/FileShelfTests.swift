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

        let fileA = tempDir.appendingPathComponent("Deck.key")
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
        #expect(shelf.items.map(\.fileName) == ["Deck.key", "Notes.md"])

        // Removing a single reference leaves the original file intact on disk.
        let firstID = shelf.items[0].id
        shelf.removeItem(id: firstID)
        #expect(shelf.items.count == 1)
        #expect(FileManager.default.fileExists(atPath: fileA.path))

        // Clearing the shelf leaves all original files intact on disk.
        shelf.clear()
        #expect(shelf.isEmpty)
        #expect(FileManager.default.fileExists(atPath: fileA.path))
        #expect(FileManager.default.fileExists(atPath: fileB.path))
    }
}
