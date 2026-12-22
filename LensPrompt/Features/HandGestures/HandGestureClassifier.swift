import CoreGraphics
import Foundation

enum HandGestureAction: String, Equatable, Sendable {
    case playPause
    case previousSection
    case nextSection
    case faster
    case slower

    var feedbackLabel: String {
        switch self {
        case .playPause: "Palm · Play/Pause"
        case .previousSection: "Swipe Left · Prev"
        case .nextSection: "Swipe Right · Next"
        case .faster: "Thumb Up · Faster"
        case .slower: "Thumb Down · Slower"
        }
    }
}

struct HandLandmark: Equatable, Sendable {
    /// Normalized coordinates in [0, 1] with origin at bottom-left (Vision convention).
    let point: CGPoint
    let confidence: Float

    init(x: CGFloat, y: CGFloat, confidence: Float = 1.0) {
        self.point = CGPoint(x: x, y: y)
        self.confidence = confidence
    }

    init(point: CGPoint, confidence: Float) {
        self.point = point
        self.confidence = confidence
    }
}

struct HandPoseSample: Equatable, Sendable {
    let timestamp: TimeInterval
    let wrist: HandLandmark

    let thumbMP: HandLandmark
    let thumbIP: HandLandmark
    let thumbTip: HandLandmark

    let indexMCP: HandLandmark
    let indexPIP: HandLandmark
    let indexTip: HandLandmark

    let middleMCP: HandLandmark
    let middlePIP: HandLandmark
    let middleTip: HandLandmark

    let ringMCP: HandLandmark
    let ringPIP: HandLandmark
    let ringTip: HandLandmark

    let littleMCP: HandLandmark
    let littlePIP: HandLandmark
    let littleTip: HandLandmark

    var allLandmarks: [HandLandmark] {
        [
            wrist,
            thumbMP, thumbIP, thumbTip,
            indexMCP, indexPIP, indexTip,
            middleMCP, middlePIP, middleTip,
            ringMCP, ringPIP, ringTip,
            littleMCP, littlePIP, littleTip
        ]
    }
}

struct HandGestureConfiguration: Equatable, Sendable {
    /// Minimum Vision confidence required for landmarks to be accepted.
    var minConfidence: Float = 0.60
    /// How long a static pose (open palm, thumb up, thumb down) must be held before firing.
    var holdDuration: TimeInterval = 0.45
    /// Cooldown after any gesture fires before another gesture can trigger.
    var cooldownDuration: TimeInterval = 1.20
    /// Maximum time window over which a horizontal swipe is evaluated.
    var swipeWindow: TimeInterval = 0.50
    /// Minimum horizontal travel (in normalized 0...1 frame coordinates) for a swipe.
    var minSwipeDistance: CGFloat = 0.18
    /// Maximum vertical-to-horizontal ratio allowed for a horizontal swipe.
    var maxSwipeVerticalRatio: CGFloat = 0.65

    static let `default` = HandGestureConfiguration()
}

/// Pure Swift hand gesture classifier with confidence gating, short-hold filtering,
/// horizontal swipe detection, and post-trigger cooldown to prevent accidental activations.
struct HandGestureClassifier: Sendable {
    enum StaticPose: Equatable, Sendable {
        case openPalm
        case thumbUp
        case thumbDown
    }

    let configuration: HandGestureConfiguration

    private var activeStaticPose: StaticPose?
    private var staticPoseStartTime: TimeInterval?
    private var lastTriggerTime: TimeInterval?
    private var wristHistory: [(timestamp: TimeInterval, point: CGPoint)] = []

    init(configuration: HandGestureConfiguration = .default) {
        self.configuration = configuration
    }

    mutating func reset() {
        activeStaticPose = nil
        staticPoseStartTime = nil
        lastTriggerTime = nil
        wristHistory.removeAll()
    }

    /// Call when a frame contains no detected hand so incomplete holds/swipes reset cleanly.
    mutating func processNoHand(at timestamp: TimeInterval) {
        activeStaticPose = nil
        staticPoseStartTime = nil
        wristHistory.removeAll { timestamp - $0.timestamp > configuration.swipeWindow }
    }

    /// Evaluates a single hand pose sample and returns a gesture action only when
    /// confidence, hold/swipe thresholds, and cooldown requirements are all met.
    mutating func process(_ sample: HandPoseSample) -> HandGestureAction? {
        // 1. Cooldown check
        if let lastTriggerTime, sample.timestamp - lastTriggerTime < configuration.cooldownDuration {
            return nil
        }

        // 2. Wrist confidence gate (required for both swipe and static poses)
        guard sample.wrist.confidence >= configuration.minConfidence else {
            activeStaticPose = nil
            staticPoseStartTime = nil
            return nil
        }

        // 3. Evaluate horizontal swipe first (quick deliberate left/right wave)
        if let swipeAction = detectSwipe(wrist: sample.wrist.point, timestamp: sample.timestamp) {
            recordTrigger(at: sample.timestamp)
            return swipeAction
        }

        // 4. Evaluate static held poses (require all finger landmarks above confidence threshold)
        guard let detectedPose = classifyStaticPose(sample) else {
            activeStaticPose = nil
            staticPoseStartTime = nil
            return nil
        }

        if activeStaticPose == detectedPose, let start = staticPoseStartTime {
            if sample.timestamp - start >= configuration.holdDuration {
                recordTrigger(at: sample.timestamp)
                switch detectedPose {
                case .openPalm: return .playPause
                case .thumbUp: return .faster
                case .thumbDown: return .slower
                }
            }
        } else {
            activeStaticPose = detectedPose
            staticPoseStartTime = sample.timestamp
        }

        return nil
    }

    func classifyStaticPose(_ sample: HandPoseSample) -> StaticPose? {
        let minConf = configuration.minConfidence
        guard sample.allLandmarks.allSatisfy({ $0.confidence >= minConf }) else {
            return nil
        }

        let wrist = sample.wrist.point

        let indexExtended = isFingerExtended(tip: sample.indexTip.point, pip: sample.indexPIP.point, mcp: sample.indexMCP.point, wrist: wrist)
        let middleExtended = isFingerExtended(tip: sample.middleTip.point, pip: sample.middlePIP.point, mcp: sample.middleMCP.point, wrist: wrist)
        let ringExtended = isFingerExtended(tip: sample.ringTip.point, pip: sample.ringPIP.point, mcp: sample.ringMCP.point, wrist: wrist)
        let littleExtended = isFingerExtended(tip: sample.littleTip.point, pip: sample.littlePIP.point, mcp: sample.littleMCP.point, wrist: wrist)

        let indexCurled = isFingerCurled(tip: sample.indexTip.point, pip: sample.indexPIP.point, mcp: sample.indexMCP.point, wrist: wrist)
        let middleCurled = isFingerCurled(tip: sample.middleTip.point, pip: sample.middlePIP.point, mcp: sample.middleMCP.point, wrist: wrist)
        let ringCurled = isFingerCurled(tip: sample.ringTip.point, pip: sample.ringPIP.point, mcp: sample.ringMCP.point, wrist: wrist)
        let littleCurled = isFingerCurled(tip: sample.littleTip.point, pip: sample.littlePIP.point, mcp: sample.littleMCP.point, wrist: wrist)

        // Open palm: all 4 fingers extended and thumb extended outward away from the palm.
        let thumbSpread = distance(sample.thumbTip.point, sample.indexMCP.point) > distance(sample.thumbIP.point, sample.indexMCP.point) * 0.95
            && distance(sample.thumbTip.point, wrist) > distance(sample.thumbMP.point, wrist) * 1.05
        if indexExtended && middleExtended && ringExtended && littleExtended && thumbSpread {
            return .openPalm
        }

        // Thumb up / down: all 4 fingers curled, thumb strongly vertical.
        let fourFingersCurled = indexCurled && middleCurled && ringCurled && littleCurled
        guard fourFingersCurled else { return nil }

        let thumbDX = abs(sample.thumbTip.point.x - sample.thumbMP.point.x)
        let thumbDY = sample.thumbTip.point.y - sample.thumbMP.point.y
        let thumbExtended = distance(sample.thumbTip.point, wrist) > distance(sample.thumbIP.point, wrist) * 1.05

        guard thumbExtended, abs(thumbDY) > 0.06, abs(thumbDY) > thumbDX * 1.1 else {
            return nil
        }

        if thumbDY > 0 && sample.thumbTip.point.y > sample.indexMCP.point.y {
            return .thumbUp
        }
        if thumbDY < 0 && sample.thumbTip.point.y < sample.littleMCP.point.y {
            return .thumbDown
        }

        return nil
    }

    private mutating func detectSwipe(wrist: CGPoint, timestamp: TimeInterval) -> HandGestureAction? {
        wristHistory.append((timestamp: timestamp, point: wrist))
        wristHistory.removeAll { timestamp - $0.timestamp > configuration.swipeWindow }

        guard wristHistory.count >= 3, let oldest = wristHistory.first else {
            return nil
        }

        let dx = wrist.x - oldest.point.x
        let dy = abs(wrist.y - oldest.point.y)
        let absDX = abs(dx)

        guard absDX >= configuration.minSwipeDistance,
              dy <= absDX * configuration.maxSwipeVerticalRatio else {
            return nil
        }

        // Vision coordinates have x increasing left-to-right in the mirrored front-camera view.
        return dx < 0 ? .previousSection : .nextSection
    }

    private mutating func recordTrigger(at timestamp: TimeInterval) {
        lastTriggerTime = timestamp
        activeStaticPose = nil
        staticPoseStartTime = nil
        wristHistory.removeAll()
    }

    private func isFingerExtended(tip: CGPoint, pip: CGPoint, mcp: CGPoint, wrist: CGPoint) -> Bool {
        let tipDist = distance(tip, wrist)
        let pipDist = distance(pip, wrist)
        let mcpDist = distance(mcp, wrist)
        return tipDist > pipDist * 1.08 && pipDist > mcpDist * 1.02
    }

    private func isFingerCurled(tip: CGPoint, pip: CGPoint, mcp: CGPoint, wrist: CGPoint) -> Bool {
        let tipDist = distance(tip, wrist)
        let pipDist = distance(pip, wrist)
        return tipDist < pipDist * 1.02
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}
