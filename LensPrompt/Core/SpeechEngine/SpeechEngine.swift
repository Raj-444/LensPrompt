import AudioToolbox
import AVFoundation
import CoreAudio
import Foundation
import Speech

enum SpeechBackend: String, CaseIterable, Identifiable, Sendable {
    case siriDictation
    case speechAnalyzer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .siriDictation: "Siri Script-Aware (Recommended)"
        case .speechAnalyzer: "Apple SpeechAnalyzer (macOS 26)"
        }
    }

    var description: String {
        switch self {
        case .siriDictation:
            "Uses Apple's on-device Siri dictation engine biased with your script's vocabulary (acronyms, names, terms). No need to speak punctuation."
        case .speechAnalyzer:
            "Uses Apple's macOS 26 SpeechAnalyzer / SpeechTranscriber on-device model with automatic fallback to Siri Dictation if unavailable."
        }
    }
}

enum SpeechModelStatus: Equatable, Sendable {
    case unknown
    case ready
    case needsDownload
    case downloading(progress: Double)
    case unsupported
    case failed(String)

    var label: String {
        switch self {
        case .unknown: "Checking model…"
        case .ready: "On-device model ready"
        case .needsDownload: "Model download required"
        case .downloading(let progress):
            "Downloading model (\(Int((progress * 100).rounded()))%)…"
        case .unsupported: "English on-device model unavailable"
        case .failed(let message): message
        }
    }
}

enum SpeechEngineError: LocalizedError {
    case unsupportedLocale
    case missingAudioFormat
    case invalidInputFormat
    case converterCreationFailed
    case audioDeviceSelectionFailed(OSStatus)
    case recognizerUnavailable

    var errorDescription: String? {
        switch self {
        case .unsupportedLocale:
            "On-device English speech transcription is not supported on this Mac."
        case .missingAudioFormat:
            "Could not determine a compatible audio format for SpeechAnalyzer."
        case .invalidInputFormat:
            "The selected microphone has an invalid audio input format."
        case .converterCreationFailed:
            "Could not initialize audio format converter."
        case .audioDeviceSelectionFailed(let status):
            "Could not select the chosen microphone (OSStatus \(status))."
        case .recognizerUnavailable:
            "Apple Speech Recognition is currently unavailable on this Mac."
        }
    }
}

/// Captures microphone audio via AVAudioEngine and transcribes it on-device using either:
/// - Apple Siri Script-Aware Dictation (`SFSpeechRecognizer` with script `contextualStrings`), or
/// - macOS 26 `SpeechAnalyzer` / `SpeechTranscriber` with automatic fallback.
@MainActor
final class SpeechEngine {
    private var captureSession: AudioCaptureSession?
    private var siriSession: SiriDictationSession?
    private var analyzer: SpeechAnalyzer?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var downloadProgressTask: Task<Void, Never>?

    private var finalizedTranscript = ""
    private var volatileTranscript = ""

    private(set) var isCapturing = false

    func checkModelStatus(backend: SpeechBackend = .siriDictation) async -> SpeechModelStatus {
        switch backend {
        case .siriDictation:
            if let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US")), recognizer.isAvailable {
                return .ready
            }
            return .unsupported
        case .speechAnalyzer:
            let locale = await resolveEnglishLocale()
            let transcriber = makeTranscriber(locale: locale)
            let status = await AssetInventory.status(forModules: [transcriber])

            switch status {
            case .installed:
                return .ready
            case .downloading:
                return .downloading(progress: 0)
            case .supported:
                return .needsDownload
            case .unsupported:
                return .unsupported
            @unknown default:
                return .unknown
            }
        }
    }

    func start(
        deviceID: AudioDeviceID?,
        backend: SpeechBackend = .siriDictation,
        contextualStrings: [String] = [],
        onModelStatusChange: @escaping @MainActor (SpeechModelStatus) -> Void,
        onTranscriptUpdate: @escaping @MainActor (_ fullTranscript: String, _ isFinal: Bool) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) async {
        await stop()

        switch backend {
        case .siriDictation:
            await startSiriDictation(
                deviceID: deviceID,
                contextualStrings: contextualStrings,
                onModelStatusChange: onModelStatusChange,
                onTranscriptUpdate: onTranscriptUpdate,
                onError: onError
            )
        case .speechAnalyzer:
            let started = await startSpeechAnalyzer(
                deviceID: deviceID,
                onModelStatusChange: onModelStatusChange,
                onTranscriptUpdate: onTranscriptUpdate,
                onError: onError
            )
            if !started {
                // Seamless fallback to Siri Script-Aware Dictation if SpeechAnalyzer cannot start.
                await startSiriDictation(
                    deviceID: deviceID,
                    contextualStrings: contextualStrings,
                    onModelStatusChange: onModelStatusChange,
                    onTranscriptUpdate: onTranscriptUpdate,
                    onError: onError
                )
            }
        }
    }

    /// Immediately stops microphone capture, removes the audio tap, and cancels analysis.
    func stop() async {
        downloadProgressTask?.cancel()
        downloadProgressTask = nil

        siriSession?.stop()
        siriSession = nil

        captureSession?.stop()
        captureSession = nil
        isCapturing = false

        inputContinuation?.finish()
        inputContinuation = nil

        resultsTask?.cancel()
        resultsTask = nil

        if let analyzer {
            await analyzer.cancelAndFinishNow()
            self.analyzer = nil
        }

        finalizedTranscript = ""
        volatileTranscript = ""
    }

    // MARK: - Siri Script-Aware Dictation Backend (SFSpeechRecognizer)

    private func startSiriDictation(
        deviceID: AudioDeviceID?,
        contextualStrings: [String],
        onModelStatusChange: @escaping @MainActor (SpeechModelStatus) -> Void,
        onTranscriptUpdate: @escaping @MainActor (_ fullTranscript: String, _ isFinal: Bool) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) async {
        let session = SiriDictationSession()
        self.siriSession = session
        self.finalizedTranscript = ""
        self.volatileTranscript = ""

        do {
            try session.start(
                deviceID: deviceID,
                contextualStrings: contextualStrings,
                onPartialOrFinal: { [weak self] text, isFinal in
                    Task { @MainActor [weak self] in
                        guard let self, self.isCapturing else { return }
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }

                        if isFinal {
                            self.finalizedTranscript = self.finalizedTranscript.isEmpty
                                ? trimmed
                                : "\(self.finalizedTranscript) \(trimmed)"
                            self.volatileTranscript = ""
                        } else {
                            self.volatileTranscript = trimmed
                        }

                        let combined = [self.finalizedTranscript, self.volatileTranscript]
                            .filter { !$0.isEmpty }
                            .joined(separator: " ")

                        if !combined.isEmpty {
                            onTranscriptUpdate(combined, isFinal)
                        }
                    }
                },
                onError: { [weak self] message in
                    Task { @MainActor [weak self] in
                        guard let self, self.isCapturing else { return }
                        await self.stop()
                        onError(message)
                    }
                }
            )
            isCapturing = true
            onModelStatusChange(.ready)
        } catch {
            await stop()
            onModelStatusChange(.failed(error.localizedDescription))
            onError(error.localizedDescription)
        }
    }

    // MARK: - macOS 26 SpeechAnalyzer Backend

    private func startSpeechAnalyzer(
        deviceID: AudioDeviceID?,
        onModelStatusChange: @escaping @MainActor (SpeechModelStatus) -> Void,
        onTranscriptUpdate: @escaping @MainActor (_ fullTranscript: String, _ isFinal: Bool) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) async -> Bool {
        let locale = await resolveEnglishLocale()
        let transcriber = makeTranscriber(locale: locale)

        do {
            try await ensureModelInstalled(
                transcriber: transcriber,
                locale: locale,
                onModelStatusChange: onModelStatusChange
            )
        } catch {
            return false
        }

        let session = AudioCaptureSession()
        let naturalFormat: AVAudioFormat
        do {
            naturalFormat = try session.prepareInputFormat(deviceID: deviceID)
        } catch {
            onError(error.localizedDescription)
            return false
        }

        guard let targetFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
            compatibleWith: [transcriber],
            considering: naturalFormat
        ) else {
            return false
        }

        let (inputStream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        self.captureSession = session
        self.analyzer = analyzer
        self.inputContinuation = continuation
        self.finalizedTranscript = ""
        self.volatileTranscript = ""

        resultsTask = Task { @MainActor [weak self] in
            do {
                for try await result in transcriber.results {
                    guard let self, !Task.isCancelled else { break }
                    let segment = String(result.text.characters)
                        .trimmingCharacters(in: .whitespacesAndNewlines)

                    if result.isFinal {
                        if !segment.isEmpty {
                            self.finalizedTranscript = self.finalizedTranscript.isEmpty
                                ? segment
                                : "\(self.finalizedTranscript) \(segment)"
                        }
                        self.volatileTranscript = ""
                    } else {
                        self.volatileTranscript = segment
                    }

                    let combined = [self.finalizedTranscript, self.volatileTranscript]
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")

                    if !combined.isEmpty {
                        onTranscriptUpdate(combined, result.isFinal)
                    }
                }
            } catch is CancellationError {
                // Expected when stopping tracking.
            } catch {
                if !Task.isCancelled {
                    onError(error.localizedDescription)
                }
            }
        }

        do {
            try await analyzer.prepareToAnalyze(in: targetFormat)
            try await analyzer.start(inputSequence: inputStream)
            try session.start(targetFormat: targetFormat, continuation: continuation)
            isCapturing = true
            return true
        } catch {
            await stop()
            return false
        }
    }

    private func resolveEnglishLocale() async -> Locale {
        let preferred = Locale(identifier: "en_US")
        return await SpeechTranscriber.supportedLocale(equivalentTo: preferred) ?? preferred
    }

    private func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: []
        )
    }

    private func ensureModelInstalled(
        transcriber: SpeechTranscriber,
        locale: Locale,
        onModelStatusChange: @escaping @MainActor (SpeechModelStatus) -> Void
    ) async throws {
        let status = await AssetInventory.status(forModules: [transcriber])

        switch status {
        case .installed:
            onModelStatusChange(.ready)
            return
        case .unsupported:
            onModelStatusChange(.unsupported)
            throw SpeechEngineError.unsupportedLocale
        case .supported, .downloading:
            _ = try? await AssetInventory.reserve(locale: locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                onModelStatusChange(.downloading(progress: request.progress.fractionCompleted))
                downloadProgressTask?.cancel()
                downloadProgressTask = Task { @MainActor in
                    while !Task.isCancelled {
                        onModelStatusChange(.downloading(progress: request.progress.fractionCompleted))
                        try? await Task.sleep(for: .milliseconds(200))
                    }
                }
                defer {
                    downloadProgressTask?.cancel()
                    downloadProgressTask = nil
                }
                try await request.downloadAndInstall()
            }
            onModelStatusChange(.ready)
        @unknown default:
            onModelStatusChange(.ready)
        }
    }
}

/// Non-isolated Apple Siri Dictation session (`SFSpeechRecognizer` + `AVAudioEngine`).
/// Biases recognition with the script's own vocabulary (`contextualStrings`), reports low-latency
/// partial results without requiring spoken punctuation, and seamlessly restarts when a segment finishes.
private final class SiriDictationSession: @unchecked Sendable {
    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var isRunning = false
    private var isStopped = false
    private var contextualStrings: [String] = []
    private var onPartialOrFinal: (@Sendable (String, Bool) -> Void)?
    private var onError: (@Sendable (String) -> Void)?

    func start(
        deviceID: AudioDeviceID?,
        contextualStrings: [String],
        onPartialOrFinal: @escaping @Sendable (String, Bool) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) throws {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US")) ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            throw SpeechEngineError.recognizerUnavailable
        }

        self.recognizer = recognizer
        self.contextualStrings = Array(contextualStrings.prefix(100))
        self.onPartialOrFinal = onPartialOrFinal
        self.onError = onError
        self.isStopped = false

        let inputNode = engine.inputNode
        if let deviceID, let audioUnit = inputNode.audioUnit {
            var mutableDeviceID = deviceID
            let status = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &mutableDeviceID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            if status != noErr {
                throw SpeechEngineError.audioDeviceSelectionFailed(status)
            }
        }

        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw SpeechEngineError.invalidInputFormat
        }

        beginRecognitionSegment()

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            self.lock.lock()
            let currentRequest = self.request
            self.lock.unlock()
            currentRequest?.append(buffer)
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    private func beginRecognitionSegment() {
        lock.lock()
        guard !isStopped, let recognizer else {
            lock.unlock()
            return
        }

        task?.cancel()
        task = nil

        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        newRequest.taskHint = .dictation
        newRequest.addsPunctuation = false
        newRequest.contextualStrings = contextualStrings
        if recognizer.supportsOnDeviceRecognition {
            newRequest.requiresOnDeviceRecognition = true
        }
        request = newRequest

        let partialCallback = onPartialOrFinal
        let errorCallback = onError
        lock.unlock()

        let newTask = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
            guard let self else { return }

            self.lock.lock()
            let stopped = self.isStopped
            self.lock.unlock()
            guard !stopped else { return }

            if let result {
                let text = result.bestTranscription.formattedString
                partialCallback?(text, result.isFinal)
                if result.isFinal {
                    // Seamlessly open the next recognition segment so continuous reading never stalls.
                    self.beginRecognitionSegment()
                }
                return
            }

            if let error {
                let nsError = error as NSError
                // Ignore expected cancellation or no-speech timeout; restart segment quietly so listening stays live.
                if nsError.domain == "kAFAssistantErrorDomain" || nsError.code == 1110 || nsError.code == 216 || nsError.code == 203 {
                    self.beginRecognitionSegment()
                } else {
                    errorCallback?(error.localizedDescription)
                }
            }
        }

        lock.lock()
        task = newTask
        lock.unlock()
    }

    func stop() {
        lock.lock()
        isStopped = true
        let activeRequest = request
        let activeTask = task
        request = nil
        task = nil
        lock.unlock()

        activeRequest?.endAudio()
        activeTask?.cancel()

        if isRunning {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            engine.reset()
            isRunning = false
        }
    }
}

/// Non-isolated AVAudioEngine wrapper so the realtime audio tap closure never inherits
/// `@MainActor` isolation (which would trigger `_dispatch_assert_queue_fail` in Swift 6).
private final class AudioCaptureSession: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var isRunning = false

    func prepareInputFormat(deviceID: AudioDeviceID?) throws -> AVAudioFormat {
        let inputNode = engine.inputNode

        if let deviceID, let audioUnit = inputNode.audioUnit {
            var mutableDeviceID = deviceID
            let status = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &mutableDeviceID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            if status != noErr {
                throw SpeechEngineError.audioDeviceSelectionFailed(status)
            }
        }

        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw SpeechEngineError.invalidInputFormat
        }
        return inputFormat
    }

    func start(
        targetFormat: AVAudioFormat,
        continuation: AsyncStream<AnalyzerInput>.Continuation
    ) throws {
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw SpeechEngineError.converterCreationFailed
        }

        let bridge = AudioBufferConverterBridge(
            converter: converter,
            targetFormat: targetFormat,
            continuation: continuation
        )

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { buffer, _ in
            bridge.process(buffer)
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        engine.reset()
        isRunning = false
    }
}

/// Thread-safe bridge invoked on AVAudioEngine's realtime render thread to convert
/// incoming PCM buffers to SpeechAnalyzer's expected format and yield them to the stream.
private final class AudioBufferConverterBridge: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let targetFormat: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation

    init(
        converter: AVAudioConverter,
        targetFormat: AVAudioFormat,
        continuation: AsyncStream<AnalyzerInput>.Continuation
    ) {
        self.converter = converter
        self.targetFormat = targetFormat
        self.continuation = continuation
    }

    func process(_ inputBuffer: AVAudioPCMBuffer) {
        let ratio = targetFormat.sampleRate / inputBuffer.format.sampleRate
        let outputFrameCapacity = AVAudioFrameCount(ceil(Double(inputBuffer.frameLength) * ratio)) + 16
        guard let convertedBuffer = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: max(1, outputFrameCapacity)
        ) else {
            return
        }

        var hasProvidedInput = false
        var conversionError: NSError?

        let status = converter.convert(to: convertedBuffer, error: &conversionError) { _, outStatus in
            if hasProvidedInput {
                outStatus.pointee = .noDataNow
                return nil
            }
            hasProvidedInput = true
            outStatus.pointee = .haveData
            return inputBuffer
        }

        guard conversionError == nil,
              status != .error,
              convertedBuffer.frameLength > 0 else {
            return
        }

        continuation.yield(AnalyzerInput(buffer: convertedBuffer))
    }
}
