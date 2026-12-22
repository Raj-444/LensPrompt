import CoreGraphics
import Foundation

enum HandGestureAction: String, CaseIterable, Identifiable, Equatable, Sendable {
    case playPause
    case previousSection
    case nextSection
    case faster
    case slower
    case toggleFocusMode
    case hideOverlay

    var id: String { rawValue }

    var label: String {
        switch self {
        case .playPause: "Play / Pause"
        case .previousSection: "Previous Section"
        case .nextSection: "Next Section"
        case .faster: "Faster Scroll"
        case .slower: "Slower Scroll"
        case .toggleFocusMode: "Toggle Focus Mode"
        case .hideOverlay: "Hide Overlay"
        }
    }

    var feedbackLabel: String {
        switch self {
        case .playPause: "Palm · Play/Pause"
        case .previousSection: "Swipe Left · Prev"
        case .nextSection: "Next Section"
        case .faster: "Thumb Up · Faster"
        case .slower: "Thumb Down · Slower"
        case .toggleFocusMode: "Pinch · Focus Mode"
        case .hideOverlay: "Fist · Hide"
        }
    }
}

struct HandGestureMapping: Equatable, Sendable {
    var openPalm: HandGestureAction = .playPause
    var twoFingers: HandGestureAction = .nextSection
    var pinch: HandGestureAction = .toggleFocusMode
    var closedFist: HandGestureAction = .hideOverlay
    var thumbUp: HandGestureAction = .faster
    var thumbDown: HandGestureAction = .slower
    var swipeLeft: HandGestureAction = .previousSection
    var swipeRight: HandGestureAction = .nextSection

    static let `default` = HandGestureMapping()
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
    /// How long a static pose must be held before firing.
    var holdDuration: TimeInterval = 0.45
    /// Cooldown after any gesture fires before another gesture can trigger.
    var cooldownDuration: TimeInterval = 1.20
    /// Maximum time window over which a horizontal swipe is evaluated.
    var swipeWindow: TimeInterval = 0.50
    /// Minimum horizontal travel (in normalized 0...1 frame coordinates) for a swipe.
    var minSwipeDistance: CGFloat = 0.18
    /// Maximum vertical-to-horizontal ratio allowed for a horizontal swipe.
    var maxSwipeVerticalRatio: CGFloat = 0.65
    /// Maximum normalized distance between thumb tip and index tip for a pinch gesture.
    var maxPinchDistance: CGFloat = 0.055
    /// Customizable mapping from detected gestures to teleprompter actions.
    var mapping: HandGestureMapping = .default

    static let `default` = HandGestureConfiguration()
}

/// Pure Swift hand gesture classifier with confidence gating, short-hold filtering,
/// horizontal swipe detection, custom action mapping, and post-trigger cooldown.
struct HandGestureClassifier: Sendable {
    enum StaticPose: Equatable, Sendable {
        case openPalm
        case twoFingers
        case pinch
        case closedFist
        case thumbUp
        case thumbDown
    }

    var configuration: HandGestureConfiguration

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

    mutating func processNoHand(at timestamp: TimeInterval) {
        activeStaticPose = nil
        staticPoseStartTime = nil
        wristHistory.removeAll { timestamp - $0.timestamp > configuration.swipeWindow }
    }

    mutating func process(_ sample: HandPoseSample) -> HandGestureAction? {
        if let lastTriggerTime, sample.timestamp - lastTriggerTime < configuration.cooldownDuration {
            return nil
        }

        guard sample.wrist.confidence >= configuration.minConfidence else {
            activeStaticPose = nil
            staticPoseStartTime = nil
            return nil
        }

        if let swipeAction = detectSwipe(wrist: sample.wrist.point, timestamp: sample.timestamp) {
            recordTrigger(at: sample.timestamp)
            return swipeAction
        }

        guard let detectedPose = classifyStaticPose(sample) else {
            activeStaticPose = nil
            staticPoseStartTime = nil
            return nil
        }

        if activeStaticPose == detectedPose, let start = staticPoseStartTime {
            if sample.timestamp - start >= configuration.holdDuration {
                recordTrigger(at: sample.timestamp)
                return mappedAction(for: detectedPose)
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

        // 1. Pinch: thumb tip and index tip touching while remaining fingers are extended/relaxed.
        let pinchDist = distance(sample.thumbTip.point, sample.indexTip.point)
        if pinchDist <= configuration.maxPinchDistance && (middleExtended || ringExtended || littleExtended) {
            return .pinch
        }

        // 2. Open palm: all 4 fingers extended and thumb spread outward.
        let thumbSpread = distance(sample.thumbTip.point, sample.indexMCP.point) > distance(sample.thumbIP.point, sample.indexMCP.point) * 0.95
            && distance(sample.thumbTip.point, wrist) > distance(sample.thumbMP.point, wrist) * 1.05
        if indexExtended && middleExtended && ringExtended && littleExtended && thumbSpread {
            return .openPalm
        }

        // 3. Two fingers (index + middle extended, ring + little curled).
        if indexExtended && middleExtended && ringCurled && littleCurled {
            return .twoFingers
        }

        // 4. Four fingers curled -> Thumb Up, Thumb Down, or Closed Fist.
        let fourFingersCurled = indexCurled && middleCurled && ringCurled && littleCurled
        guard fourFingersCurled else { return nil }

        let thumbDX = abs(sample.thumbTip.point.x - sample.thumbMP.point.x)
        let thumbDY = sample.thumbTip.point.y - sample.thumbMP.point.y
        let thumbExtended = distance(sample.thumbTip.point, wrist) > distance(sample.thumbIP.point, wrist) * 1.05

        if thumbExtended, abs(thumbDY) > 0.06, abs(thumbDY) > thumbDX * 1.1 {
            if thumbDY > 0 && sample.thumbTip.point.y > sample.indexMCP.point.y {
                return .thumbUp
            }
            if thumbDY < 0 && sample.thumbTip.point.y < sample.littleMCP.point.y {
                return .thumbDown
            }
        }

        // Thumb tucked in near the curled fingers -> Closed Fist.
        if distance(sample.thumbTip.point, sample.indexPIP.point) < 0.14 || !thumbExtended {
            return .closedFist
        }

        return nil
    }

    private func mappedAction(for pose: StaticPose) -> HandGestureAction {
        switch pose {
        case .openPalm: configuration.mapping.openPalm
        case .twoFingers: configuration.mapping.twoFingers
        case .pinch: configuration.mapping.pinch
        case .closedFist: configuration.mapping.closedFist
        case .thumbUp: configuration.mapping.thumbUp
        case .thumbDown: configuration.mapping.thumbDown
        }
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

        return dx < 0 ? configuration.mapping.swipeLeft : configuration.mapping.swipeRight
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
