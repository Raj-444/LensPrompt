import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

enum FileShelfCategory: String, CaseIterable, Identifiable, Equatable, Sendable {
    case all
    case favorites
    case pdf
    case image
    case video
    case document
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .favorites: "Favorites"
        case .pdf: "PDF"
        case .image: "Images"
        case .video: "Videos"
        case .document: "Docs"
        case .other: "Other"
        }
    }

    static func classify(url: URL) -> FileShelfCategory {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
            return .other
        }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .text) || type.conforms(to: .spreadsheet) || type.conforms(to: .presentation) {
            return .document
        }
        return .other
    }
}

struct FileShelfItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let url: URL
    let fileName: String
    let category: FileShelfCategory
    let addedAt: Date
    var isFavorite: Bool
    var isMissing: Bool

    init(
        id: UUID = UUID(),
        url: URL,
        addedAt: Date = .now,
        isFavorite: Bool = false,
        isMissing: Bool = false
    ) {
        let standardized = url.standardizedFileURL
        self.id = id
        self.url = standardized
        self.fileName = standardized.lastPathComponent
        self.category = FileShelfCategory.classify(url: standardized)
        self.addedAt = addedAt
        self.isFavorite = isFavorite
        self.isMissing = isMissing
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
            let exists = FileManager.default.fileExists(atPath: standardized.path)
            items.insert(FileShelfItem(url: standardized, isMissing: !exists), at: 0)
            addedCount += 1
        }
        return addedCount
    }

    func toggleFavorite(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isFavorite.toggle()
    }

    func refreshAvailability() {
        for index in items.indices {
            items[index].isMissing = !FileManager.default.fileExists(atPath: items[index].url.path)
        }
    }

    func filteredItems(category: FileShelfCategory, searchQuery: String = "") -> [FileShelfItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let byCategory: [FileShelfItem] = switch category {
        case .all:
            items
        case .favorites:
            items.filter(\.isFavorite)
        default:
            items.filter { $0.category == category }
        }

        guard !query.isEmpty else { return byCategory }
        return byCategory.filter {
            $0.fileName.lowercased().contains(query) || $0.url.path.lowercased().contains(query)
        }
    }

    /// Removes only the reference from the shelf. Original file is untouched.
    func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
    }

    /// Clears all references from the shelf. Original files are untouched.
    func clear() {
        items.removeAll()
    }

    func copyPath(for item: FileShelfItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.url.path, forType: .string)
    }

    func revealInFinder(item: FileShelfItem) {
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            refreshAvailability()
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func openItem(_ item: FileShelfItem) {
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            refreshAvailability()
            return
        }
        NSWorkspace.shared.open(item.url)
    }

    func quickLook(item: FileShelfItem) {
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            refreshAvailability()
            return
        }
        FileShelfQuickLookController.shared.preview(url: item.url)
    }
}
