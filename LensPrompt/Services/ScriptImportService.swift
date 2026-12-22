import Foundation
import UniformTypeIdentifiers

struct ImportedScriptContent: Equatable, Sendable {
    let title: String
    let body: String
}

enum ScriptImportError: LocalizedError, Equatable {
    case unsupportedFileType(String)
    case fileTooLarge
    case unreadableFile

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType(let ext):
            "Unsupported file type '.\(ext)'. Only TXT and Markdown files can be imported."
        case .fileTooLarge:
            "The selected file is larger than 10 MB and cannot be imported as a script."
        case .unreadableFile:
            "Could not read the selected file as UTF-8 text."
        }
    }
}

enum ScriptImportService {
    static let maxImportBytes = 10 * 1024 * 1024 // 10 MB
    static let supportedExtensions: Set<String> = ["txt", "md", "markdown"]

    static var supportedContentTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let md = UTType(filenameExtension: "md") {
            types.append(md)
        }
        if let markdown = UTType(filenameExtension: "markdown") {
            types.append(markdown)
        }
        return types
    }

    static func importFile(at url: URL) throws -> ImportedScriptContent {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else {
            throw ScriptImportError.unsupportedFileType(ext)
        }

        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let fileSize = values.fileSize,
           fileSize > maxImportBytes {
            throw ScriptImportError.fileTooLarge
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ScriptImportError.unreadableFile
        }

        guard let rawText = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1) else {
            throw ScriptImportError.unreadableFile
        }

        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        return parse(rawText: rawText, fileExtension: ext, fallbackTitle: fallbackTitle)
    }

    static func parse(
        rawText: String,
        fileExtension: String,
        fallbackTitle: String
    ) -> ImportedScriptContent {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let cleanFallback = fallbackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaultTitle = cleanFallback.isEmpty ? "Imported Script" : cleanFallback

        guard fileExtension == "md" || fileExtension == "markdown" else {
            return ImportedScriptContent(title: defaultTitle, body: normalized)
        }

        let lines = normalized.components(separatedBy: "\n")
        if let firstNonEmptyIndex = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            let firstLine = lines[firstNonEmptyIndex].trimmingCharacters(in: .whitespaces)
            if firstLine.hasPrefix("# ") {
                let extractedTitle = firstLine
                    .dropFirst(2)
                    .trimmingCharacters(in: .whitespaces)
                let remainingBody = lines.dropFirst(firstNonEmptyIndex + 1)
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return ImportedScriptContent(
                    title: extractedTitle.isEmpty ? defaultTitle : extractedTitle,
                    body: remainingBody
                )
            }
        }

        return ImportedScriptContent(title: defaultTitle, body: normalized)
    }
}
