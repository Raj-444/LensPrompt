import CoreGraphics
import Foundation
import Testing
@testable import LensPrompt

@Suite("Hand Gesture Classifier")
struct HandGestureClassifierTests {
    // MARK: - Synthetic Pose Fixtures (Normalized Vision Coordinates, origin bottom-left)

    private func makeOpenPalm(timestamp: TimeInterval, wristX: CGFloat = 0.50, confidence: Float = 0.95) -> HandPoseSample {
        HandPoseSample(
            timestamp: timestamp,
            wrist: HandLandmark(x: wristX, y: 0.20, confidence: confidence),
            thumbMP: HandLandmark(x: wristX - 0.08, y: 0.30, confidence: confidence),
            thumbIP: HandLandmark(x: wristX - 0.14, y: 0.38, confidence: confidence),
            thumbTip: HandLandmark(x: wristX - 0.20, y: 0.46, confidence: confidence),
            indexMCP: HandLandmark(x: wristX - 0.06, y: 0.42, confidence: confidence),
            indexPIP: HandLandmark(x: wristX - 0.07, y: 0.56, confidence: confidence),
            indexTip: HandLandmark(x: wristX - 0.08, y: 0.72, confidence: confidence),
            middleMCP: HandLandmark(x: wristX, y: 0.44, confidence: confidence),
            middlePIP: HandLandmark(x: wristX, y: 0.60, confidence: confidence),
            middleTip: HandLandmark(x: wristX, y: 0.78, confidence: confidence),
            ringMCP: HandLandmark(x: wristX + 0.06, y: 0.42, confidence: confidence),
            ringPIP: HandLandmark(x: wristX + 0.07, y: 0.56, confidence: confidence),
            ringTip: HandLandmark(x: wristX + 0.08, y: 0.70, confidence: confidence),
            littleMCP: HandLandmark(x: wristX + 0.11, y: 0.38, confidence: confidence),
            littlePIP: HandLandmark(x: wristX + 0.13, y: 0.50, confidence: confidence),
            littleTip: HandLandmark(x: wristX + 0.15, y: 0.62, confidence: confidence)
        )
    }

    private func makeThumbUp(timestamp: TimeInterval, confidence: Float = 0.95) -> HandPoseSample {
        // Side-profile fist with thumb pointing straight up.
        HandPoseSample(
            timestamp: timestamp,
            wrist: HandLandmark(x: 0.50, y: 0.30, confidence: confidence),
            thumbMP: HandLandmark(x: 0.50, y: 0.42, confidence: confidence),
            thumbIP: HandLandmark(x: 0.50, y: 0.54, confidence: confidence),
            thumbTip: HandLandmark(x: 0.50, y: 0.68, confidence: confidence),
            indexMCP: HandLandmark(x: 0.56, y: 0.44, confidence: confidence),
            indexPIP: HandLandmark(x: 0.62, y: 0.44, confidence: confidence),
            indexTip: HandLandmark(x: 0.54, y: 0.42, confidence: confidence),
            middleMCP: HandLandmark(x: 0.56, y: 0.38, confidence: confidence),
            middlePIP: HandLandmark(x: 0.62, y: 0.38, confidence: confidence),
            middleTip: HandLandmark(x: 0.54, y: 0.36, confidence: confidence),
            ringMCP: HandLandmark(x: 0.56, y: 0.33, confidence: confidence),
            ringPIP: HandLandmark(x: 0.61, y: 0.33, confidence: confidence),
            ringTip: HandLandmark(x: 0.54, y: 0.32, confidence: confidence),
            littleMCP: HandLandmark(x: 0.55, y: 0.28, confidence: confidence),
            littlePIP: HandLandmark(x: 0.60, y: 0.28, confidence: confidence),
            littleTip: HandLandmark(x: 0.53, y: 0.28, confidence: confidence)
        )
    }

    private func makeThumbDown(timestamp: TimeInterval, confidence: Float = 0.95) -> HandPoseSample {
        // Side-profile fist with thumb pointing straight down.
        HandPoseSample(
            timestamp: timestamp,
            wrist: HandLandmark(x: 0.50, y: 0.60, confidence: confidence),
            thumbMP: HandLandmark(x: 0.50, y: 0.48, confidence: confidence),
            thumbIP: HandLandmark(x: 0.50, y: 0.36, confidence: confidence),
            thumbTip: HandLandmark(x: 0.50, y: 0.22, confidence: confidence),
            indexMCP: HandLandmark(x: 0.56, y: 0.58, confidence: confidence),
            indexPIP: HandLandmark(x: 0.62, y: 0.58, confidence: confidence),
            indexTip: HandLandmark(x: 0.54, y: 0.58, confidence: confidence),
            middleMCP: HandLandmark(x: 0.56, y: 0.52, confidence: confidence),
            middlePIP: HandLandmark(x: 0.62, y: 0.52, confidence: confidence),
            middleTip: HandLandmark(x: 0.54, y: 0.52, confidence: confidence),
            ringMCP: HandLandmark(x: 0.56, y: 0.47, confidence: confidence),
            ringPIP: HandLandmark(x: 0.61, y: 0.47, confidence: confidence),
            ringTip: HandLandmark(x: 0.54, y: 0.47, confidence: confidence),
            littleMCP: HandLandmark(x: 0.55, y: 0.42, confidence: confidence),
            littlePIP: HandLandmark(x: 0.60, y: 0.42, confidence: confidence),
            littleTip: HandLandmark(x: 0.53, y: 0.42, confidence: confidence)
        )
    }

    // MARK: - Tests

    @Test
    func openPalmRequiresHoldBeforeTriggeringPlayPause() {
        var classifier = HandGestureClassifier()

        #expect(classifier.process(makeOpenPalm(timestamp: 0.0)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.20)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.40)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.50)) == .playPause)
    }

    @Test
    func thumbUpAndThumbDownTriggerFasterAndSlowerAfterHold() {
        var classifier = HandGestureClassifier()

        #expect(classifier.process(makeThumbUp(timestamp: 1.0)) == nil)
        #expect(classifier.process(makeThumbUp(timestamp: 1.3)) == nil)
        #expect(classifier.process(makeThumbUp(timestamp: 1.5)) == .faster)

        // Wait past cooldown (1.2s), then hold thumb down.
        #expect(classifier.process(makeThumbDown(timestamp: 3.0)) == nil)
        #expect(classifier.process(makeThumbDown(timestamp: 3.3)) == nil)
        #expect(classifier.process(makeThumbDown(timestamp: 3.5)) == .slower)
    }

    @Test
    func detectsSwipeLeftAndSwipeRight() {
        var classifier = HandGestureClassifier()

        // Swipe left: x moves from 0.70 -> 0.58 -> 0.45 (dx = -0.25)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.0, wristX: 0.70)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.1, wristX: 0.58)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.2, wristX: 0.45)) == .previousSection)

        // After cooldown, swipe right: x moves from 0.30 -> 0.44 -> 0.56 (dx = +0.26)
        #expect(classifier.process(makeOpenPalm(timestamp: 2.0, wristX: 0.30)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 2.1, wristX: 0.44)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 2.2, wristX: 0.56)) == .nextSection)
    }

    @Test
    func ignoresLowConfidenceLandmarks() {
        var classifier = HandGestureClassifier()

        #expect(classifier.process(makeOpenPalm(timestamp: 0.0, confidence: 0.35)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.3, confidence: 0.35)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.6, confidence: 0.35)) == nil)
    }

    @Test
    func enforcesCooldownAfterTrigger() {
        var classifier = HandGestureClassifier()

        #expect(classifier.process(makeOpenPalm(timestamp: 0.0)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 0.5)) == .playPause)

        // Within 1.2s cooldown -> suppressed even if held continuously.
        #expect(classifier.process(makeOpenPalm(timestamp: 0.7)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 1.2)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 1.6)) == nil)

        // Past cooldown (0.5 + 1.2 = 1.7) -> new hold starts at 1.8 and fires at 2.3.
        #expect(classifier.process(makeOpenPalm(timestamp: 1.8)) == nil)
        #expect(classifier.process(makeOpenPalm(timestamp: 2.3)) == .playPause)
    }

    @Test
    @MainActor
    func handGesturesModuleIsOffByDefaultAndUsesNoCameraWhenDisabled() {
        let suiteName = "com.lensprompt.handgestures.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.handGesturesEnabled)

        let engine = HandGestureEngine()
        engine.setPrompterVisible(true)
        #expect(!engine.isCameraActive)
        #expect(engine.permissionState == .unknown)
    }

    @Test
    func detectsTwoFingersPinchClosedFistAndCustomMapping() {
        var config = HandGestureConfiguration.default
        config.mapping.pinch = .playPause
        var classifier = HandGestureClassifier(configuration: config)

        // Two fingers (index + middle extended, ring + little curled)
        let twoFingers = HandPoseSample(
            timestamp: 0.0,
            wrist: HandLandmark(x: 0.50, y: 0.20),
            thumbMP: HandLandmark(x: 0.45, y: 0.30),
            thumbIP: HandLandmark(x: 0.48, y: 0.34),
            thumbTip: HandLandmark(x: 0.50, y: 0.35),
            indexMCP: HandLandmark(x: 0.46, y: 0.42),
            indexPIP: HandLandmark(x: 0.45, y: 0.56),
            indexTip: HandLandmark(x: 0.44, y: 0.72),
            middleMCP: HandLandmark(x: 0.52, y: 0.44),
            middlePIP: HandLandmark(x: 0.53, y: 0.58),
            middleTip: HandLandmark(x: 0.54, y: 0.74),
            ringMCP: HandLandmark(x: 0.57, y: 0.40),
            ringPIP: HandLandmark(x: 0.58, y: 0.44),
            ringTip: HandLandmark(x: 0.56, y: 0.36),
            littleMCP: HandLandmark(x: 0.61, y: 0.36),
            littlePIP: HandLandmark(x: 0.62, y: 0.40),
            littleTip: HandLandmark(x: 0.59, y: 0.33)
        )
        #expect(classifier.classifyStaticPose(twoFingers) == .twoFingers)

        // Pinch (thumb tip & index tip touching, middle/ring/little extended)
        let pinch = HandPoseSample(
            timestamp: 0.0,
            wrist: HandLandmark(x: 0.50, y: 0.20),
            thumbMP: HandLandmark(x: 0.44, y: 0.32),
            thumbIP: HandLandmark(x: 0.45, y: 0.40),
            thumbTip: HandLandmark(x: 0.47, y: 0.48),
            indexMCP: HandLandmark(x: 0.46, y: 0.42),
            indexPIP: HandLandmark(x: 0.46, y: 0.47),
            indexTip: HandLandmark(x: 0.48, y: 0.49),
            middleMCP: HandLandmark(x: 0.52, y: 0.44),
            middlePIP: HandLandmark(x: 0.53, y: 0.58),
            middleTip: HandLandmark(x: 0.54, y: 0.74),
            ringMCP: HandLandmark(x: 0.57, y: 0.42),
            ringPIP: HandLandmark(x: 0.58, y: 0.56),
            ringTip: HandLandmark(x: 0.59, y: 0.70),
            littleMCP: HandLandmark(x: 0.61, y: 0.38),
            littlePIP: HandLandmark(x: 0.63, y: 0.50),
            littleTip: HandLandmark(x: 0.65, y: 0.62)
        )
        #expect(classifier.classifyStaticPose(pinch) == .pinch)
        #expect(classifier.process(pinch) == nil)
        let pinchHeld = HandPoseSample(
            timestamp: 0.55,
            wrist: pinch.wrist,
            thumbMP: pinch.thumbMP, thumbIP: pinch.thumbIP, thumbTip: pinch.thumbTip,
            indexMCP: pinch.indexMCP, indexPIP: pinch.indexPIP, indexTip: pinch.indexTip,
            middleMCP: pinch.middleMCP, middlePIP: pinch.middlePIP, middleTip: pinch.middleTip,
            ringMCP: pinch.ringMCP, ringPIP: pinch.ringPIP, ringTip: pinch.ringTip,
            littleMCP: pinch.littleMCP, littlePIP: pinch.littlePIP, littleTip: pinch.littleTip
        )
        #expect(classifier.process(pinchHeld) == .playPause)

        // Closed fist (all 4 fingers curled, thumb tucked)
        let fist = HandPoseSample(
            timestamp: 2.0,
            wrist: HandLandmark(x: 0.50, y: 0.25),
            thumbMP: HandLandmark(x: 0.45, y: 0.34),
            thumbIP: HandLandmark(x: 0.47, y: 0.39),
            thumbTip: HandLandmark(x: 0.50, y: 0.38),
            indexMCP: HandLandmark(x: 0.47, y: 0.42),
            indexPIP: HandLandmark(x: 0.48, y: 0.46),
            indexTip: HandLandmark(x: 0.48, y: 0.37),
            middleMCP: HandLandmark(x: 0.51, y: 0.43),
            middlePIP: HandLandmark(x: 0.52, y: 0.47),
            middleTip: HandLandmark(x: 0.51, y: 0.37),
            ringMCP: HandLandmark(x: 0.55, y: 0.41),
            ringPIP: HandLandmark(x: 0.56, y: 0.45),
            ringTip: HandLandmark(x: 0.55, y: 0.36),
            littleMCP: HandLandmark(x: 0.59, y: 0.38),
            littlePIP: HandLandmark(x: 0.60, y: 0.42),
            littleTip: HandLandmark(x: 0.59, y: 0.34)
        )
        #expect(classifier.classifyStaticPose(fist) == .closedFist)
    }
}
