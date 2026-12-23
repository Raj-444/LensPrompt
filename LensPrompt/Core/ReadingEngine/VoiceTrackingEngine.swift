import CoreAudio
import Foundation
import Observation

struct DisplayScriptWord: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    /// First token index in `TextAlignmentService.scriptTokens` that this display word maps to.
    let tokenIndex: Int
    /// Full inclusive token range covered by this display word (handles hyphenated/em-dash words like "launch—not").
    let tokenRange: ClosedRange<Int>
}

struct DisplayScriptParagraph: Identifiable, Equatable, Sendable {
    let id: Int
    let words: [DisplayScriptWord]
}

enum PrompterMode: String, CaseIterable, Equatable, Sendable {
    case manual
    case voice

    var label: String {
        switch self {
        case .manual: "Manual"
        case .voice: "Voice"
        }
    }
}

/// Coordinates on-device SpeechEngine transcription with TextAlignmentService,
/// microphone selection, permissions, model download status, and manual word-click correction.
@MainActor
@Observable
final class VoiceTrackingEngine {
    private(set) var isListening = false
    private(set) var permissionState: SpeechPermissionState = .unknown
    private(set) var modelStatus: SpeechModelStatus = .unknown
    private(set) var availableMicrophones: [AudioInputDevice] = []
    private(set) var selectedMicrophoneID: AudioDeviceID?
    private(set) var matchedTokenIndex: Int = 0
    private(set) var confidence: Double = 0
    private(set) var latestTranscriptSnippet = ""
    private(set) var errorMessage: String?
    private(set) var displayParagraphs: [DisplayScriptParagraph] = []
    private(set) var speechBackend: SpeechBackend = .siriDictation

    private var alignmentService = TextAlignmentService(script: "")
    private var alignmentConfiguration = TextAlignmentConfiguration.default
    private var scriptContextualStrings: [String] = []
    private let speechEngine = SpeechEngine()
    private var trackingTask: Task<Void, Never>?

    var onMicrophoneSelected: ((AudioInputDevice) -> Void)?

    var isCapturingAudio: Bool {
        speechEngine.isCapturing
    }

    var confidencePercentage: Int {
        Int((confidence * 100).rounded())
    }

    var selectedMicrophoneName: String {
        if let selectedMicrophoneID,
           let match = availableMicrophones.first(where: { $0.id == selectedMicrophoneID }) {
            return match.name
        }
        return availableMicrophones.first?.name ?? "System Default"
    }

    init() {
        refreshMicrophones()
        permissionState = SpeechPermissionManager.currentState()
    }

    func loadScript(_ text: String) {
        alignmentService = TextAlignmentService(script: text, configuration: alignmentConfiguration)
        displayParagraphs = Self.buildDisplayParagraphs(from: text)
        scriptContextualStrings = Self.extractContextualStrings(from: text)
        matchedTokenIndex = 0
        confidence = 0
        latestTranscriptSnippet = ""
    }

    func setSpeechBackend(_ backend: SpeechBackend) {
        guard speechBackend != backend else { return }
        speechBackend = backend
        checkModelStatus()
        if isListening {
            stopTracking()
            startTracking()
        }
    }

    func updateAlignmentSensitivity(_ minConfidence: Double) {
        alignmentConfiguration.minConfidence = min(max(minConfidence, 0.35), 0.70)
        let currentPos = alignmentService.currentPosition
        alignmentService = TextAlignmentService(
            scriptTokens: alignmentService.scriptTokens,
            configuration: alignmentConfiguration
        )
        alignmentService.reset(to: currentPos)
    }

    func applyPreferredMicrophone(uid: String?) {
        refreshMicrophones()
        if let uid, let match = availableMicrophones.first(where: { $0.uid == uid }) {
            selectedMicrophoneID = match.id
        }
    }

    func refreshMicrophones() {
        availableMicrophones = AudioDeviceManager.availableInputDevices()
        if let selectedMicrophoneID,
           availableMicrophones.contains(where: { $0.id == selectedMicrophoneID }) {
            return
        }
        selectedMicrophoneID = AudioDeviceManager.defaultInputDeviceID() ?? availableMicrophones.first?.id
    }

    func selectMicrophone(_ deviceID: AudioDeviceID) {
        guard selectedMicrophoneID != deviceID else { return }
        selectedMicrophoneID = deviceID
        if let device = availableMicrophones.first(where: { $0.id == deviceID }) {
            onMicrophoneSelected?(device)
        }
        if isListening {
            stopTracking()
            startTracking()
        }
    }

    func checkModelStatus() {
        let backend = speechBackend
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.modelStatus = await self.speechEngine.checkModelStatus(backend: backend)
        }
    }

    func toggleTracking() {
        if isListening {
            stopTracking()
        } else {
            startTracking()
        }
    }

    func startTracking() {
        guard !isListening else { return }
        errorMessage = nil
        refreshMicrophones()

        trackingTask?.cancel()
        trackingTask = Task { @MainActor [weak self] in
            guard let self else { return }

            let permission = await SpeechPermissionManager.requestPermissionsIfNeeded()
            self.permissionState = permission
            guard permission.isGranted, !Task.isCancelled else {
                self.isListening = false
                return
            }

            self.isListening = true
            await self.speechEngine.start(
                deviceID: self.selectedMicrophoneID,
                backend: self.speechBackend,
                contextualStrings: self.scriptContextualStrings,
                onModelStatusChange: { [weak self] status in
                    self?.modelStatus = status
                },
                onTranscriptUpdate: { [weak self] transcript, _ in
                    self?.handleTranscriptUpdate(transcript)
                },
                onError: { [weak self] message in
                    guard let self else { return }
                    self.errorMessage = message
                    self.isListening = false
                }
            )

            if !self.speechEngine.isCapturing {
                self.isListening = false
            }
        }
    }

    /// Immediately stops microphone capture and speech recognition.
    func stopTracking() {
        trackingTask?.cancel()
        trackingTask = nil
        isListening = false
        Task { @MainActor [weak self] in
            await self?.speechEngine.stop()
        }
    }

    func restart() {
        correctPosition(toTokenIndex: 0)
    }

    func jumpToPreviousParagraph() {
        let starts = displayParagraphs.compactMap { $0.words.first?.tokenIndex }
        if let previousStart = starts.last(where: { $0 < matchedTokenIndex }) {
            correctPosition(toTokenIndex: previousStart)
        } else {
            correctPosition(toTokenIndex: 0)
        }
    }

    func jumpToNextParagraph() {
        let starts = displayParagraphs.compactMap { $0.words.first?.tokenIndex }
        if let nextStart = starts.first(where: { $0 > matchedTokenIndex }) {
            correctPosition(toTokenIndex: nextStart)
        }
    }

    /// Manual correction: clicking any word resets alignment directly to that token index.
    func correctPosition(toTokenIndex tokenIndex: Int) {
        alignmentService.reset(to: tokenIndex)
        matchedTokenIndex = alignmentService.currentPosition
        confidence = 1.0
        latestTranscriptSnippet = ""
    }

    /// Feeds a partial or revised transcript string into `TextAlignmentService`.
    func handleTranscriptUpdate(_ transcript: String) {
        let result = alignmentService.align(transcript: transcript)
        matchedTokenIndex = result.position
        confidence = result.confidence

        let recentWords = transcript.split(whereSeparator: \.isWhitespace).suffix(8)
        latestTranscriptSnippet = recentWords.joined(separator: " ")
    }

    func openPrivacySettings() {
        SpeechPermissionManager.openPrivacySettings(for: permissionState)
    }

    /// Splits script text into paragraphs and clickable display words aligned to `TextNormalizer` token indices.
    static func buildDisplayParagraphs(from text: String) -> [DisplayScriptParagraph] {
        let normalizedNewlines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let rawParagraphs = normalizedNewlines
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var paragraphs: [DisplayScriptParagraph] = []
        var runningTokenIndex = 0
        var wordID = 0

        for (pIndex, paragraphText) in rawParagraphs.enumerated() {
            let rawWords = paragraphText.split(whereSeparator: \.isWhitespace).map(String.init)
            var displayWords: [DisplayScriptWord] = []

            for rawWord in rawWords {
                let normalizedCount = TextNormalizer.tokenize(rawWord).count
                let mappedTokenIndex = runningTokenIndex
                let endTokenIndex = max(mappedTokenIndex, runningTokenIndex + max(1, normalizedCount) - 1)
                displayWords.append(
                    DisplayScriptWord(
                        id: wordID,
                        text: rawWord,
                        tokenIndex: mappedTokenIndex,
                        tokenRange: mappedTokenIndex...endTokenIndex
                    )
                )
                wordID += 1
                runningTokenIndex += normalizedCount
            }

            if !displayWords.isEmpty {
                paragraphs.append(DisplayScriptParagraph(id: pIndex, words: displayWords))
            }
        }

        return paragraphs
    }

    /// Extracts up to 90 unique domain words & acronyms from the script so Siri's
    /// on-device speech recognizer boosts accuracy for technical terms (e.g. "SaaS", "MVPs").
    static func extractContextualStrings(from text: String) -> [String] {
        let rawWords = text.split { $0.isWhitespace || $0 == "—" || $0 == "–" || $0 == "/" }
        var prioritized: [String] = []
        var secondary: [String] = []
        var seen: Set<String> = []

        for sub in rawWords {
            let cleaned = sub.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            guard cleaned.count >= 2 else { continue }
            let key = cleaned.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)

            let hasUpperInside = cleaned.dropFirst().contains(where: \.isUppercase)
            let isAllCaps = cleaned == cleaned.uppercased() && cleaned.contains(where: \.isLetter)
            if hasUpperInside || isAllCaps || cleaned.count >= 7 {
                prioritized.append(cleaned)
            } else {
                secondary.append(cleaned)
            }
        }

        return Array((prioritized + secondary).prefix(90))
    }
}
