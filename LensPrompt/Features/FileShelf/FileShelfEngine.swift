import Foundation
import Observation

struct FileShelfItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let url: URL
    let fileName: String
    let addedAt: Date

    init(id: UUID = UUID(), url: URL, addedAt: Date = .now) {
        let standardized = url.standardizedFileURL
        self.id = id
        self.url = standardized
        self.fileName = standardized.lastPathComponent
        self.addedAt = addedAt
    }
}

/// Optional File Shelf module (off by default).
/// Holds in-memory URL references to dropped files only — never moves, copies, or deletes originals.
@MainActor
@Observable
final class FileShelfEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .fileShelf }

    func setModuleEnabled(_ enabled: Bool) {
        if !enabled {
            clear()
        }
    }

    func stopModuleWork() {
        // File Shelf holds passive references only and uses zero background CPU.
    }
    private(set) var items: [FileShelfItem] = []

    var isEmpty: Bool {
        items.isEmpty
    }

    /// Adds file URL references to the shelf, ignoring non-file URLs and duplicates.
    /// Never moves, copies, or modifies the underlying files on disk.
    @discardableResult
    func addFiles(_ urls: [URL]) -> Int {
        var addedCount = 0
        for url in urls {
            guard url.isFileURL else { continue }
            let standardized = url.standardizedFileURL
            guard !items.contains(where: { $0.url == standardized }) else { continue }
            items.append(FileShelfItem(url: standardized))
            addedCount += 1
        }
        return addedCount
    }

    /// Removes only the reference from the shelf. Original file is untouched.
    func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
    }

    /// Clears all references from the shelf. Original files are untouched.
    func clear() {
        items.removeAll()
    }
}
