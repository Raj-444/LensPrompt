import Testing
@testable import LensPrompt

@Suite("Voice Tracking Engine")
@MainActor
struct VoiceTrackingEngineTests {
    private let sampleScript = """
    Welcome to LensPrompt version 2.
    Keep your eyes near the MacBook camera while speaking naturally.
    Click any word if you want to jump ahead or re-read a sentence.
    """

    @Test
    func partialTranscriptUpdatesAdvanceMatchedPositionAndConfidence() {
        let engine = VoiceTrackingEngine()
        engine.loadScript(sampleScript)

        #expect(engine.matchedTokenIndex == 0)
        #expect(!engine.displayParagraphs.isEmpty)

        engine.handleTranscriptUpdate("Welcome to LensPrompt version two")
        #expect(engine.matchedTokenIndex > 0)
        #expect(engine.confidencePercentage >= 90)

        let firstIndex = engine.matchedTokenIndex
        engine.handleTranscriptUpdate("Welcome to LensPrompt version two keep your eyes near the MacBook camera")
        #expect(engine.matchedTokenIndex > firstIndex)
        #expect(engine.confidencePercentage >= 90)
    }

    @Test
    func manualWordClickCorrectionResetsAlignmentAnchor() {
        let engine = VoiceTrackingEngine()
        engine.loadScript(sampleScript)

        // Find the token index for "Click" in the third paragraph.
        let clickWord = engine.displayParagraphs
            .flatMap(\.words)
            .first { $0.text == "Click" }
        #expect(clickWord != nil)

        if let clickWord {
            engine.correctPosition(toTokenIndex: clickWord.tokenIndex)
            #expect(engine.matchedTokenIndex == clickWord.tokenIndex)
            #expect(engine.confidencePercentage == 100)

            // Subsequent speech continues naturally from the manually clicked word.
            engine.handleTranscriptUpdate("Click any word if you want to jump ahead")
            #expect(engine.matchedTokenIndex > clickWord.tokenIndex)
            #expect(engine.confidencePercentage >= 85)
        }
    }

    @Test
    func stopTrackingClearsListeningAndAudioCaptureState() {
        let engine = VoiceTrackingEngine()
        engine.loadScript(sampleScript)

        engine.stopTracking()
        #expect(!engine.isListening)
        #expect(!engine.isCapturingAudio)
    }

    @Test
    func permissionDenialStatesExposeActionableMessages() {
        #expect(SpeechPermissionState.granted.isGranted)
        #expect(SpeechPermissionState.granted.userMessage == nil)
        #expect(!SpeechPermissionState.microphoneDenied.isGranted)
        #expect(SpeechPermissionState.microphoneDenied.userMessage != nil)
        #expect(SpeechPermissionState.speechDenied.userMessage != nil)
        #expect(SpeechPermissionState.restricted.userMessage != nil)
    }
}
