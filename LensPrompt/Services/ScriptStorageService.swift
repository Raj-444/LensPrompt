import Foundation
import SwiftData

@MainActor
enum ScriptStorageService {
    static func makeModelContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([Script.self, QuickTask.self, FocusSessionRecord.self])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    @discardableResult
    static func createScript(
        title: String = "Untitled Script",
        body: String = "",
        in context: ModelContext
    ) -> Script {
        let now = Date.now
        let script = Script(
            title: title,
            body: body,
            createdAt: now,
            updatedAt: now,
            lastOpenedAt: now
        )
        context.insert(script)
        try? context.save()
        return script
    }

    static func renameScript(
        _ script: Script,
        to newTitle: String,
        in context: ModelContext
    ) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        script.title = trimmed.isEmpty ? "Untitled Script" : trimmed
        script.updatedAt = .now
        try? context.save()
    }

    static func toggleFavorite(
        _ script: Script,
        in context: ModelContext
    ) {
        script.isFavorite.toggle()
        try? context.save()
    }

    static func deleteScript(
        _ script: Script,
        in context: ModelContext
    ) {
        context.delete(script)
        try? context.save()
    }

    static func saveReadingPosition(
        _ offset: Double,
        for script: Script,
        in context: ModelContext
    ) {
        let clamped = max(0, offset)
        guard abs(script.savedScrollOffset - clamped) > 0.5 else { return }
        script.savedScrollOffset = clamped
        try? context.save()
    }

    static func markOpened(
        _ script: Script,
        in context: ModelContext
    ) {
        script.lastOpenedAt = .now
        try? context.save()
    }
}
