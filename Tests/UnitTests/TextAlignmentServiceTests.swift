import Testing
@testable import LensPrompt

@Suite("Text Alignment Service")
struct TextAlignmentServiceTests {
    private let sampleScript = """
    Welcome to LensPrompt, version 2! Today we have 3 simple tips for natural camera eye contact. \
    First, position your script right below the MacBook camera. \
    Second, speak at a steady pace and breathe between sentences. \
    Third, trust the prompter to follow your voice smoothly without rushing ahead. \
    Finally, smile and enjoy recording your video.
    """

    @Test
    func normalizesCasePunctuationHyphensAndNumbers() {
        let words = TextNormalizer.normalizeWords("Hello, WORLD! 3rd well-known tip: 42 items.")
        #expect(words == ["hello", "world", "third", "well", "known", "tip", "forty", "two", "items"])
    }

    @Test
    func tracksExactReadingWithGrowingAndRevisedTranscript() {
        var aligner = TextAlignmentService(script: sampleScript)

        let step1 = aligner.align(transcript: "Welcome to LensPrompt version two")
        #expect(step1.confidence >= 0.9)
        #expect(step1.matchedToken?.normalized == "two")

        // Simulated ASR revision correcting a partial phrase and continuing forward.
        let step2 = aligner.align(transcript: "Welcome to LensPrompt version two today we have three simple tips")
        #expect(step2.confidence >= 0.9)
        #expect(step2.position > step1.position)
        #expect(step2.matchedToken?.normalized == "tips")

        let step3 = aligner.align(
            transcript: "Today we have three simple tips for natural camera eye contact first position your script right below the MacBook camera"
        )
        #expect(step3.confidence >= 0.9)
        #expect(step3.position > step2.position)
        #expect(step3.matchedToken?.normalized == "camera")
    }

    @Test
    func handlesWrongWordsFromRecognitionErrors() {
        var aligner = TextAlignmentService(script: sampleScript)

        // "camper" (wrong word) and "eyes" (fuzzy/close) instead of "camera" and "eye"
        let result = aligner.align(
            transcript: "Welcome to LensPrompt version two today we have three simple chips for natural camper eye contact"
        )

        #expect(result.confidence >= 0.5)
        #expect(result.matchedToken?.normalized == "contact")
    }

    @Test
    func handlesFillerWordsWithoutLosingPosition() {
        var aligner = TextAlignmentService(script: sampleScript)

        let result = aligner.align(
            transcript: "Welcome to um LensPrompt version two uh today we like have three simple tips"
        )

        #expect(result.confidence >= 0.5)
        #expect(result.matchedToken?.normalized == "tips")
    }

    @Test
    func resolvesRepeatedPhrasesUsingProximity() {
        let repeatedScript = """
        Start the demo now and show the dashboard screen. \
        Next explain how local storage works on macOS. \
        Then review the keyboard shortcuts for presenters. \
        Start the demo now and show the final summary slide.
        """
        var aligner = TextAlignmentService(script: repeatedScript)

        // First occurrence near the start should stay at the first occurrence, not jump to the end.
        let firstPass = aligner.align(transcript: "Start the demo now and show")
        #expect(firstPass.confidence >= 0.9)
        #expect(firstPass.position < 10)

        // Advance through the middle of the script.
        let middle = aligner.align(
            transcript: "Next explain how local storage works on macOS then review the keyboard shortcuts for presenters"
        )
        #expect(middle.position >= 18)

        // Second occurrence of the repeated phrase should now match the later position.
        let secondPass = aligner.align(
            transcript: "shortcuts for presenters start the demo now and show"
        )
        #expect(secondPass.confidence >= 0.85)
        #expect(secondPass.position > middle.position)
    }

    @Test
    func jumpsAheadOnSkippedSentenceWithStrongEvidence() {
        var aligner = TextAlignmentService(script: sampleScript)

        // Read the opening.
        let start = aligner.align(transcript: "Welcome to LensPrompt version two today we have three simple tips")
        #expect(start.confidence >= 0.9)

        // Skip the "First, ..." and "Second, ..." sentences and read the "Third, ..." sentence clearly.
        let jumped = aligner.align(
            transcript: "Third trust the prompter to follow your voice smoothly without rushing ahead"
        )
        #expect(jumped.didMove)
        #expect(jumped.confidence >= 0.85)
        #expect(jumped.position > start.position + 15)
        #expect(jumped.matchedToken?.normalized == "ahead")
    }

    @Test
    func movesBackwardsOnRereadSentenceOnlyWithStrongEvidence() {
        var aligner = TextAlignmentService(script: sampleScript)

        // Advance well into the script.
        let advanced = aligner.align(
            transcript: "Second speak at a steady pace and breathe between sentences third trust the prompter to follow your voice"
        )
        #expect(advanced.confidence >= 0.85)
        let advancedPosition = advanced.position

        // Weak 2-word overlap from earlier must NOT move backwards.
        let weakBack = aligner.align(transcript: "welcome to")
        #expect(weakBack.position == advancedPosition)
        #expect(!weakBack.didMove)

        // Strong full re-read of an earlier sentence DOES move backwards cleanly.
        let strongBack = aligner.align(
            transcript: "First position your script right below the MacBook camera"
        )
        #expect(strongBack.didMove)
        #expect(strongBack.confidence >= 0.85)
        #expect(strongBack.position < advancedPosition)
        #expect(strongBack.matchedToken?.normalized == "camera")
    }

    @Test
    func holdsPositionDuringOffScriptTalking() {
        var aligner = TextAlignmentService(script: sampleScript)

        let initial = aligner.align(transcript: "Welcome to LensPrompt version two today we have three simple tips")
        #expect(initial.confidence >= 0.9)
        let heldPosition = initial.position

        // Speaker goes completely off-script.
        let offScript = aligner.align(
            transcript: "Hold on let me grab a glass of water because my dog just barked outside the window"
        )
        #expect(offScript.position == heldPosition)
        #expect(!offScript.didMove)
        #expect(offScript.confidence < aligner.configuration.minConfidence)
    }
}
