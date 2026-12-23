import Foundation

struct ScriptToken: Equatable, Sendable {
    let index: Int
    let original: String
    let normalized: String
    let range: Range<String.Index>
}

struct AlignmentResult: Equatable, Sendable {
    let position: Int
    let confidence: Double
    let didMove: Bool
    let matchedToken: ScriptToken?
}

struct TextAlignmentConfiguration: Equatable, Sendable {
    /// Number of most recent transcript words used for rolling alignment.
    var transcriptWindowSize: Int = 10
    /// How many tokens behind currentPosition are searched in the local window.
    var localBackLook: Int = 3
    /// How many tokens ahead of currentPosition are searched in the local window.
    var localForwardLook: Int = 20
    /// Moving further forward than this requires strong evidence.
    var farForwardThreshold: Int = 12
    /// Maximum forward jump search distance (e.g. skipped sentence).
    var maxForwardJump: Int = 80
    /// Maximum backward jump search distance (e.g. re-read sentence).
    var maxBackwardJump: Int = 60
    /// Minimum confidence required to update position in normal local reading.
    var minConfidence: Double = 0.50
    /// Minimum confidence required to jump far ahead or move backwards.
    var strongEvidenceConfidence: Double = 0.72
    /// Minimum transcript words in the rolling window required for far jumps or backward moves.
    var minStrongEvidenceWords: Int = 4

    static let `default` = TextAlignmentConfiguration()
}

/// Normalizes English script and transcript text for case, punctuation, hyphens, and numbers.
enum TextNormalizer {
    private static let ones = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
        "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
        "seventeen", "eighteen", "nineteen"
    ]

    private static let tens = [
        "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"
    ]

    private static let ordinals: [Int: [String]] = [
        1: ["first"], 2: ["second"], 3: ["third"], 4: ["fourth"], 5: ["fifth"],
        6: ["sixth"], 7: ["seventh"], 8: ["eighth"], 9: ["ninth"], 10: ["tenth"],
        11: ["eleventh"], 12: ["twelfth"], 13: ["thirteenth"], 14: ["fourteenth"],
        15: ["fifteenth"], 16: ["sixteenth"], 17: ["seventeenth"], 18: ["eighteenth"],
        19: ["nineteenth"], 20: ["twentieth"], 21: ["twenty", "first"],
        22: ["twenty", "second"], 23: ["twenty", "third"], 30: ["thirtieth"],
        31: ["thirty", "first"]
    ]

    private static let splitCharacters = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: "-–—/"))

    static func tokenize(_ text: String) -> [ScriptToken] {
        var tokens: [ScriptToken] = []
        var cursor = text.startIndex

        while cursor < text.endIndex {
            while cursor < text.endIndex, isSplitScalar(text[cursor]) {
                cursor = text.index(after: cursor)
            }
            guard cursor < text.endIndex else { break }

            let wordStart = cursor
            while cursor < text.endIndex, !isSplitScalar(text[cursor]) {
                cursor = text.index(after: cursor)
            }

            let range = wordStart..<cursor
            let rawWord = String(text[range])
            let normalizedParts = normalizeWord(rawWord)

            for part in normalizedParts {
                tokens.append(
                    ScriptToken(
                        index: tokens.count,
                        original: rawWord,
                        normalized: part,
                        range: range
                    )
                )
            }
        }

        return tokens
    }

    static func normalizeWords(_ text: String) -> [String] {
        tokenize(text).map(\.normalized)
    }

    private static let fillerTokens: Set<String> = ["uh", "um", "uhh", "umm", "erm", "hmm", "hm"]

    static func normalizeTranscriptWords(_ text: String) -> [String] {
        let words = normalizeWords(text)
        let filtered = words.filter { !fillerTokens.contains($0) }
        return filtered.isEmpty ? words : filtered
    }

    static func normalizeWord(_ rawWord: String) -> [String] {
        let lower = rawWord
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")

        // Keep only ASCII/Unicode letters and digits.
        let cleaned = String(lower.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        guard !cleaned.isEmpty else { return [] }

        // Handle English ordinals like "1st", "2nd", "3rd", "21st".
        if let ordinalWords = parseOrdinal(cleaned) {
            return ordinalWords
        }

        // Handle integer numbers up to 9999 (e.g. "42" -> ["forty", "two"]).
        if cleaned.allSatisfy(\.isASCII), cleaned.allSatisfy(\.isNumber), let number = Int(cleaned) {
            if let spoken = spellOutNumber(number) {
                return spoken
            }
        }

        return [cleaned]
    }

    private static func isSplitScalar(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { splitCharacters.contains($0) }
    }

    private static func parseOrdinal(_ token: String) -> [String]? {
        for suffix in ["st", "nd", "rd", "th"] where token.hasSuffix(suffix) {
            let prefix = String(token.dropLast(suffix.count))
            guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber), let number = Int(prefix) else {
                continue
            }
            return ordinals[number]
        }
        return nil
    }

    private static func spellOutNumber(_ number: Int) -> [String]? {
        guard number >= 0, number <= 9999 else { return nil }
        if number < 20 {
            return [ones[number]]
        }
        if number < 100 {
            let tenPart = tens[number / 10]
            let onePart = number % 10
            return onePart == 0 ? [tenPart] : [tenPart, ones[onePart]]
        }
        if number < 1000 {
            let hundredPart = [ones[number / 100], "hundred"]
            let remainder = number % 100
            if remainder == 0 { return hundredPart }
            return hundredPart + (spellOutNumber(remainder) ?? [])
        }

        let thousandPart = [ones[number / 1000], "thousand"]
        let remainder = number % 1000
        if remainder == 0 { return thousandPart }
        return thousandPart + (spellOutNumber(remainder) ?? [])
    }
}

/// Pure Swift rolling-window fuzzy sequence alignment engine for tracking spoken progress in a script.
struct TextAlignmentService: Sendable {
    let scriptTokens: [ScriptToken]
    let configuration: TextAlignmentConfiguration

    private(set) var currentPosition: Int
    private(set) var confidence: Double
    private var hasMatched: Bool

    init(script: String, configuration: TextAlignmentConfiguration = .default) {
        self.init(scriptTokens: TextNormalizer.tokenize(script), configuration: configuration)
    }

    init(scriptTokens: [ScriptToken], configuration: TextAlignmentConfiguration = .default) {
        self.scriptTokens = scriptTokens
        self.configuration = configuration
        self.currentPosition = 0
        self.confidence = 0
        self.hasMatched = false
    }

    mutating func reset(to position: Int = 0) {
        if scriptTokens.isEmpty {
            currentPosition = 0
        } else {
            currentPosition = min(max(position, 0), scriptTokens.count - 1)
        }
        confidence = 0
        hasMatched = position > 0
    }

    @discardableResult
    mutating func align(transcript: String) -> AlignmentResult {
        let normalizedTranscript = TextNormalizer.normalizeTranscriptWords(transcript)
        return align(transcriptTokens: normalizedTranscript)
    }

    @discardableResult
    mutating func align(transcriptTokens: [String]) -> AlignmentResult {
        guard !scriptTokens.isEmpty else {
            confidence = 0
            return AlignmentResult(position: 0, confidence: 0, didMove: false, matchedToken: nil)
        }

        guard !transcriptTokens.isEmpty else {
            return AlignmentResult(
                position: currentPosition,
                confidence: confidence,
                didMove: false,
                matchedToken: scriptTokens[currentPosition]
            )
        }

        let windowSize = min(configuration.transcriptWindowSize, transcriptTokens.count)
        let query = Array(transcriptTokens.suffix(windowSize))

        let anchor = currentPosition
        let searchStart = max(0, anchor - configuration.maxBackwardJump)
        let searchEnd = min(scriptTokens.count - 1, anchor + configuration.maxForwardJump)

        let candidates = evaluateCandidates(
            query: query,
            searchRange: searchStart...searchEnd
        )

        var decision = selectBestCandidate(
            from: candidates,
            queryLength: query.count,
            anchor: anchor
        )

        // Real-world speech recovery: if the full rolling window got dragged down by an
        // earlier misheard acronym or stumble, check a short 4-word recent tail strictly
        // in the immediate forward window (anchor ... anchor + 8).
        if decision == nil, query.count > 4 {
            let shortTail = Array(query.suffix(4))
            let tailStart = max(0, anchor - 1)
            let tailEnd = min(scriptTokens.count - 1, anchor + 8)
            if tailStart <= tailEnd {
                let tailCandidates = evaluateCandidates(
                    query: shortTail,
                    searchRange: tailStart...tailEnd
                )
                let tailMinConfidence = max(configuration.minConfidence + 0.12, 0.62)
                if let bestTail = tailCandidates
                    .filter({ $0.endIndex >= anchor && $0.confidence >= tailMinConfidence })
                    .max(by: { lhs, rhs in
                        if abs(lhs.confidence - rhs.confidence) > 0.04 {
                            return lhs.confidence < rhs.confidence
                        }
                        return abs(lhs.endIndex - anchor) > abs(rhs.endIndex - anchor)
                    }) {
                    decision = bestTail
                }
            }
        }

        guard let decision else {
            // Low confidence: hold current position.
            let bestRaw = candidates.map(\.confidence).max() ?? 0
            confidence = bestRaw
            return AlignmentResult(
                position: currentPosition,
                confidence: bestRaw,
                didMove: false,
                matchedToken: scriptTokens[currentPosition]
            )
        }

        let didMove = !hasMatched || decision.endIndex != currentPosition
        currentPosition = decision.endIndex
        confidence = decision.confidence
        hasMatched = true

        return AlignmentResult(
            position: currentPosition,
            confidence: confidence,
            didMove: didMove,
            matchedToken: scriptTokens[currentPosition]
        )
    }

    private struct AlignmentCandidate {
        let endIndex: Int
        let confidence: Double
    }

    /// Semi-global sequence alignment of `query` against `scriptTokens[searchRange]`.
    /// Allows free leading gaps in the script so `query` can start anywhere in the search window,
    /// and scores every possible ending token index in `searchRange`.
    private func evaluateCandidates(
        query: [String],
        searchRange: ClosedRange<Int>
    ) -> [AlignmentCandidate] {
        let m = query.count
        let start = searchRange.lowerBound
        let n = searchRange.count

        let matchReward = 2.0
        let mismatchPenalty = -1.2
        let insertionPenalty = -0.7 // Extra/filler word in transcript
        let deletionPenalty = -1.0  // Skipped word in script

        // Two-row DP for O(n) memory.
        var previousRow = Array(repeating: 0.0, count: n + 1)
        var currentRow = Array(repeating: 0.0, count: n + 1)

        for i in 1...m {
            let qWord = query[i - 1]
            currentRow[0] = Double(i) * insertionPenalty

            for j in 1...n {
                let sWord = scriptTokens[start + j - 1].normalized
                let similarity = Self.tokenSimilarity(qWord, sWord)
                let pairScore = similarity >= 0.55 ? similarity * matchReward : mismatchPenalty

                let diag = previousRow[j - 1] + pairScore
                let up = previousRow[j] + insertionPenalty
                let left = currentRow[j - 1] + deletionPenalty

                currentRow[j] = max(diag, max(up, left))
            }

            swap(&previousRow, &currentRow)
        }

        let maxScore = Double(m) * matchReward
        var candidates: [AlignmentCandidate] = []
        candidates.reserveCapacity(n)

        for j in 1...n {
            let normalizedConfidence = min(1.0, max(0.0, previousRow[j] / maxScore))
            candidates.append(
                AlignmentCandidate(
                    endIndex: start + j - 1,
                    confidence: normalizedConfidence
                )
            )
        }

        return candidates
    }

    private func selectBestCandidate(
        from candidates: [AlignmentCandidate],
        queryLength: Int,
        anchor: Int
    ) -> AlignmentCandidate? {
        let localMin = hasMatched ? anchor : 0
        let localMax = min(scriptTokens.count - 1, anchor + configuration.farForwardThreshold)

        // 1. Best candidate in the natural forward local window (anchor ... anchor + farForwardThreshold).
        let localBest = candidates
            .filter { $0.endIndex >= localMin && $0.endIndex <= localMax && $0.confidence >= configuration.minConfidence }
            .max { lhs, rhs in
                if abs(lhs.confidence - rhs.confidence) > 0.04 {
                    return lhs.confidence < rhs.confidence
                }
                // Tie-break by proximity to anchor (preferring natural forward progression over distant duplicates).
                return abs(lhs.endIndex - anchor) > abs(rhs.endIndex - anchor)
            }

        // 2. Best candidate in the slight local look-back (anchor - localBackLook ..< anchor)
        // for transcript revisions right around the current word (still requires strong evidence if moving backwards).
        let canJumpOrRewind = queryLength >= configuration.minStrongEvidenceWords

        let farOrBackwardBest: AlignmentCandidate? = if canJumpOrRewind {
            candidates
                .filter { candidate in
                    let isFarForward = candidate.endIndex > localMax
                    let isBackward = hasMatched && candidate.endIndex < anchor
                    return (isFarForward || isBackward) && candidate.confidence >= configuration.strongEvidenceConfidence
                }
                .max { lhs, rhs in
                    if abs(lhs.confidence - rhs.confidence) > 0.04 {
                        return lhs.confidence < rhs.confidence
                    }
                    return abs(lhs.endIndex - anchor) > abs(rhs.endIndex - anchor)
                }
        } else {
            nil
        }

        // Prefer a solid local match unless a far/backward match is strictly stronger by a clear margin.
        if let local = localBest {
            if let distant = farOrBackwardBest,
               distant.confidence >= local.confidence + 0.15 {
                return distant
            }
            return local
        }

        return farOrBackwardBest
    }

    /// Fuzzy similarity in [0, 1] between two normalized words using Levenshtein distance
    /// plus common English plural/suffix stem handling for natural speech recognition.
    static func tokenSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1.0 }
        let lenA = a.count
        let lenB = b.count
        let maxLen = max(lenA, lenB)
        guard maxLen > 0 else { return 1.0 }

        // Handle simple plural / tense stems (e.g. "mvp" vs "mvps", "user" vs "users", "launch" vs "launched").
        if min(lenA, lenB) >= 3 {
            if (a.hasPrefix(b) || b.hasPrefix(a)) && abs(lenA - lenB) <= 2 {
                let suffix = lenA > lenB ? String(a.dropFirst(lenB)) : String(b.dropFirst(lenA))
                if ["s", "es", "ed", "d", "er", "ly"].contains(suffix) {
                    return 0.85
                }
            }
        }

        // Quick rejection when length difference alone prevents reaching the similarity threshold.
        if abs(lenA - lenB) > max(2, maxLen / 2) {
            return 0.0
        }

        let distance = levenshteinDistance(a, b)
        let ratio = 1.0 - (Double(distance) / Double(maxLen))

        if maxLen >= 4, ratio >= 0.60 {
            return ratio
        }
        if maxLen == 3, distance == 1 {
            return 0.55
        }
        return 0.0
    }

    static func levenshteinDistance(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)
        let m = aChars.count
        let n = bChars.count

        if m == 0 { return n }
        if n == 0 { return m }

        var previous = Array(0...n)
        var current = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            current[0] = i
            for j in 1...n {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    min(current[j - 1] + 1, previous[j - 1] + cost)
                )
            }
            swap(&previous, &current)
        }

        return previous[n]
    }
}
