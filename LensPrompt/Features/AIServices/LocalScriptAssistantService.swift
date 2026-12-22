import Foundation
import NaturalLanguage

struct ScriptAnalysisReport: Equatable, Sendable {
    let wordCount: Int
    let sentenceCount: Int
    let averageWordsPerSentence: Double
    let estimatedSpeakingSeconds: Int
    let fillerWordCounts: [String: Int]
    let longSentenceCount: Int
    let keyPoints: [String]
    let feedbackSummary: String

    var totalFillerWords: Int {
        fillerWordCounts.values.reduce(0, +)
    }
}

struct SpeechSessionAnalytics: Equatable, Sendable {
    let spokenWordCount: Int
    let durationSeconds: TimeInterval
    let wordsPerMinute: Double
    let fillerWordCount: Int
    let pacingFeedback: String
}

/// Extensible protocol for optional script assistance and speech analytics.
/// Core LensPrompt works 100% offline with `LocalScriptAssistantService`.
protocol ScriptAssistantProviding: Sendable {
    func analyzeScript(_ text: String) -> ScriptAnalysisReport
    func analyzeSpeech(transcript: String, durationSeconds: TimeInterval) -> SpeechSessionAnalytics
}

/// 100% on-device script coach and speech analytics using Apple's NaturalLanguage framework.
/// Zero cloud APIs, zero network calls, zero external dependencies.
struct LocalScriptAssistantService: ScriptAssistantProviding, Sendable {
    static let singleWordFillers: Set<String> = [
        "um", "uh", "erm", "hmm", "basically", "actually", "literally", "like"
    ]

    static let phraseFillers: [String] = [
        "you know", "sort of", "kind of", "i mean"
    ]

    func analyzeScript(_ text: String) -> ScriptAnalysisReport {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ScriptAnalysisReport(
                wordCount: 0,
                sentenceCount: 0,
                averageWordsPerSentence: 0,
                estimatedSpeakingSeconds: 0,
                fillerWordCounts: [:],
                longSentenceCount: 0,
                keyPoints: [],
                feedbackSummary: "Start typing to analyze readability and pacing."
            )
        }

        let words = ScriptMetrics.wordCount(for: trimmed)
        let sentences = extractSentences(from: trimmed)
        let sentenceCount = max(1, sentences.count)
        let averageWords = Double(words) / Double(sentenceCount)
        let longSentences = sentences.filter { ScriptMetrics.wordCount(for: $0) > 24 }
        let fillers = detectFillers(in: trimmed)
        let totalFillers = fillers.values.reduce(0, +)

        let feedback: String
        if longSentences.isEmpty && totalFillers == 0 {
            feedback = "Concise and camera-ready for natural delivery."
        } else if !longSentences.isEmpty && totalFillers > 0 {
            feedback = "Consider shortening \(longSentences.count) long sentence(s) and trimming \(totalFillers) filler word(s)."
        } else if !longSentences.isEmpty {
            feedback = "Consider breaking up \(longSentences.count) long sentence(s) (> 24 words) for easier breathing."
        } else {
            feedback = "Found \(totalFillers) filler word(s) you could tighten for sharper delivery."
        }

        return ScriptAnalysisReport(
            wordCount: words,
            sentenceCount: sentences.count,
            averageWordsPerSentence: averageWords,
            estimatedSpeakingSeconds: ScriptMetrics.estimatedReadingSeconds(wordCount: words),
            fillerWordCounts: fillers,
            longSentenceCount: longSentences.count,
            keyPoints: Array(sentences.prefix(3)),
            feedbackSummary: feedback
        )
    }

    func analyzeSpeech(transcript: String, durationSeconds: TimeInterval) -> SpeechSessionAnalytics {
        let wordCount = ScriptMetrics.wordCount(for: transcript)
        let safeDuration = max(1.0, durationSeconds)
        let wpm = Double(wordCount) / (safeDuration / 60.0)
        let fillerCount = detectFillers(in: transcript).values.reduce(0, +)

        let pacing: String = if wpm < 105 {
            "Slow & deliberate — you can speed up slightly."
        } else if wpm <= 160 {
            "Natural conversational pace."
        } else {
            "Fast pace — try pausing briefly between sentences."
        }

        return SpeechSessionAnalytics(
            spokenWordCount: wordCount,
            durationSeconds: durationSeconds,
            wordsPerMinute: wpm,
            fillerWordCount: fillerCount,
            pacingFeedback: pacing
        )
    }

    private func extractSentences(from text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var results: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let sentence = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty {
                results.append(sentence)
            }
            return true
        }
        return results
    }

    private func detectFillers(in text: String) -> [String: Int] {
        let normalizedWords = TextNormalizer.normalizeWords(text)
        var counts: [String: Int] = [:]

        for word in normalizedWords where Self.singleWordFillers.contains(word) {
            counts[word, default: 0] += 1
        }

        let joined = " \(normalizedWords.joined(separator: " ")) "
        for phrase in Self.phraseFillers {
            let needle = " \(phrase) "
            var searchStart = joined.startIndex
            while let range = joined.range(of: needle, range: searchStart..<joined.endIndex) {
                counts[phrase, default: 0] += 1
                searchStart = range.upperBound
            }
        }

        return counts
    }
}
