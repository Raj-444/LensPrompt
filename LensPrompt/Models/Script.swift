import Foundation
import SwiftData

@Model
final class Script {
    var id: UUID
    var title: String
    var body: String
    var isFavorite: Bool
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
    var savedScrollOffset: Double

    init(
        id: UUID = UUID(),
        title: String = "Untitled Script",
        body: String = "",
        isFavorite: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        lastOpenedAt: Date? = nil,
        savedScrollOffset: Double = 0
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastOpenedAt = lastOpenedAt
        self.savedScrollOffset = max(0, savedScrollOffset)
    }

    var wordCount: Int {
        ScriptMetrics.wordCount(for: body)
    }

    var estimatedReadingSeconds: Int {
        ScriptMetrics.estimatedReadingSeconds(wordCount: wordCount)
    }

    var formattedReadingTime: String {
        ScriptMetrics.formattedReadingTime(seconds: estimatedReadingSeconds)
    }
}

enum ScriptMetrics {
    /// Average natural teleprompter speaking pace in words per minute.
    static let wordsPerMinute: Double = 135

    static func wordCount(for text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    static func estimatedReadingSeconds(wordCount: Int) -> Int {
        guard wordCount > 0 else { return 0 }
        return max(1, Int(ceil((Double(wordCount) / wordsPerMinute) * 60.0)))
    }

    static func formattedReadingTime(seconds: Int) -> String {
        guard seconds > 0 else { return "0 sec" }
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60

        if minutes == 0 {
            return "\(remainingSeconds) sec"
        } else if remainingSeconds == 0 {
            return "\(minutes) min"
        } else {
            return "\(minutes)m \(remainingSeconds)s"
        }
    }
}
