import Testing
@testable import LensPrompt

@Suite("Local Script Assistant and Speech Analytics")
struct LocalScriptAssistantTests {
    private let assistant = LocalScriptAssistantService()

    @Test
    func analyzesScriptReadabilityFillersAndLongSentences() {
        let script = """
        Welcome to LensPrompt. Um, basically this is a short intro. \
        This is an intentionally very long sentence that keeps going and going with way more than twenty four words so that our on-device script coach flags it as harder to read smoothly in a single breath on camera.
        """

        let report = assistant.analyzeScript(script)
        #expect(report.sentenceCount == 3)
        #expect(report.longSentenceCount == 1)
        #expect(report.totalFillerWords == 2)
        #expect(report.fillerWordCounts["um"] == 1)
        #expect(report.fillerWordCounts["basically"] == 1)
        #expect(report.keyPoints.count == 3)
    }

    @Test
    func analyzesSpeechPacingAndFillerCount() {
        let transcript = "Hello everyone welcome to the demo today we are building a native macOS teleprompter that works offline and you know keeps your eyes on the camera"
        let analytics = assistant.analyzeSpeech(transcript: transcript, durationSeconds: 12)

        #expect(analytics.spokenWordCount == 26)
        #expect(analytics.wordsPerMinute == 130)
        #expect(analytics.fillerWordCount == 1)
        #expect(analytics.pacingFeedback.contains("Natural"))
    }
}
