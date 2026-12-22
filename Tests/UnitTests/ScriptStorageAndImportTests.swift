import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import LensPrompt

@Suite("Script Storage, Metrics, and Import")
@MainActor
struct ScriptStorageAndImportTests {
    @Test
    func wordCountAndEstimatedReadingTime() {
        #expect(ScriptMetrics.wordCount(for: "") == 0)
        #expect(ScriptMetrics.estimatedReadingSeconds(wordCount: 0) == 0)
        #expect(ScriptMetrics.formattedReadingTime(seconds: 0) == "0 sec")

        let sample = "Hello world\n\nThis is a   test script."
        #expect(ScriptMetrics.wordCount(for: sample) == 7)
        #expect(ScriptMetrics.estimatedReadingSeconds(wordCount: 135) == 60)
        #expect(ScriptMetrics.formattedReadingTime(seconds: 60) == "1 min")
        #expect(ScriptMetrics.formattedReadingTime(seconds: 135) == "2m 15s")
    }

    @Test
    func swiftDataCrudAndReadingPositionPersistence() throws {
        let container = try ScriptStorageService.makeModelContainer(inMemory: true)
        let context = container.mainContext

        let script = ScriptStorageService.createScript(
            title: "Launch Keynote",
            body: "Welcome everyone to our demo.",
            in: context
        )
        #expect(script.title == "Launch Keynote")
        #expect(!script.isFavorite)
        #expect(script.savedScrollOffset == 0)

        ScriptStorageService.renameScript(script, to: "  Product Demo  ", in: context)
        #expect(script.title == "Product Demo")

        ScriptStorageService.renameScript(script, to: "   ", in: context)
        #expect(script.title == "Untitled Script")

        ScriptStorageService.toggleFavorite(script, in: context)
        #expect(script.isFavorite)

        ScriptStorageService.saveReadingPosition(182.5, for: script, in: context)
        #expect(script.savedScrollOffset == 182.5)

        let fetched = try context.fetch(FetchDescriptor<Script>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.savedScrollOffset == 182.5)

        ScriptStorageService.deleteScript(script, in: context)
        let afterDelete = try context.fetch(FetchDescriptor<Script>())
        #expect(afterDelete.isEmpty)
    }

    @Test
    func manualScrollEngineRestoresAndReportsReadingPosition() {
        let engine = ManualScrollEngine()
        var reportedOffsets: [CGFloat] = []
        engine.onReadingPositionChanged = { offset in
            reportedOffsets.append(offset)
        }

        // Queue a restored offset before the new script's height is measured.
        engine.prepareForScript(restoringOffset: 150)
        #expect(engine.scrollOffset == 150)

        // Once geometry is measured, restored offset is preserved within bounds.
        engine.updateContentMetrics(contentHeight: 500, viewportHeight: 100) // max = 400
        #expect(engine.scrollOffset == 150)

        // Pausing reports the current reading position.
        engine.play(countdownSeconds: 0)
        engine.advance(by: 0.1)
        engine.pause()
        #expect(reportedOffsets.last ?? 0 > 150)

        // Trackpad scrolling reports updated reading position.
        engine.applyTrackpadScroll(deltaY: -20, isPrecise: true)
        #expect(reportedOffsets.last == engine.scrollOffset)

        // Restart resets to 0 and reports 0.
        engine.restart()
        #expect(reportedOffsets.last == 0)

        // Restoring an offset larger than a shorter script's max clamps cleanly.
        engine.prepareForScript(restoringOffset: 900)
        engine.updateContentMetrics(contentHeight: 220, viewportHeight: 100) // max = 120
        #expect(engine.scrollOffset == 120)
    }

    @Test
    func importsPlainTextAndMarkdownFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let txtURL = tempDir.appendingPathComponent("Intro Script.txt")
        try "Hello from plain text.\nSecond line.".write(to: txtURL, atomically: true, encoding: .utf8)
        let txtResult = try ScriptImportService.importFile(at: txtURL)
        #expect(txtResult.title == "Intro Script")
        #expect(txtResult.body == "Hello from plain text.\nSecond line.")

        let mdURL = tempDir.appendingPathComponent("notes.md")
        try "# Episode One\n\nWelcome back to the channel.".write(to: mdURL, atomically: true, encoding: .utf8)
        let mdResult = try ScriptImportService.importFile(at: mdURL)
        #expect(mdResult.title == "Episode One")
        #expect(mdResult.body == "Welcome back to the channel.")

        let unsupportedURL = tempDir.appendingPathComponent("slides.pdf")
        try Data("stub".utf8).write(to: unsupportedURL)
        #expect(throws: ScriptImportError.unsupportedFileType("pdf")) {
            _ = try ScriptImportService.importFile(at: unsupportedURL)
        }
    }
}
