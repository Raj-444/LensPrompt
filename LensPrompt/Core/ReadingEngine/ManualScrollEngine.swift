import Foundation
import QuartzCore
import Observation

enum ManualPlaybackState: Equatable, Sendable {
    case paused
    case countdown(Int)
    case playing
}

/// Time-based manual teleprompter scrolling engine.
/// Keeps CPU usage near zero when paused, hovered, or idle by tearing down
/// the scroll timer whenever motion is not active.
@MainActor
@Observable
final class ManualScrollEngine {
    static let defaultCountdownSeconds = 3

    private(set) var scrollOffset: CGFloat = 0
    private(set) var maxScrollOffset: CGFloat = 0
    private var lastViewportHeight: CGFloat = 120
    private(set) var playbackState: ManualPlaybackState = .paused
    private(set) var isHoverPaused = false
    private(set) var speedPreset: ScrollSpeedPreset = .normal
    private(set) var customSpeed: Double = 48

    private var scrollTimer: Timer?
    private var lastTickTimestamp: CFTimeInterval?
    private var countdownTask: Task<Void, Never>?
    private var pendingRestoredOffset: CGFloat?

    /// Invoked whenever the user pauses, restarts, or scrubs so callers can persist the reading position.
    var onReadingPositionChanged: ((CGFloat) -> Void)?

    /// Controls whether starting playback uses the 3-second countdown.
    var isCountdownEnabled = true

    var effectiveSpeed: Double {
        speedPreset.defaultPointsPerSecond ?? customSpeed
    }

    var isActivelyScrolling: Bool {
        playbackState == .playing && !isHoverPaused
    }

    /// Exposed for unit testing to verify no timer runs while paused or hovered.
    var isScrollTimerActive: Bool {
        scrollTimer != nil
    }

    var isPlayingOrCountingDown: Bool {
        playbackState != .paused
    }

    func play(countdownSeconds: Int = defaultCountdownSeconds) {
        guard playbackState == .paused else { return }

        if maxScrollOffset > 0 && scrollOffset >= maxScrollOffset {
            scrollOffset = 0
        }

        if countdownSeconds > 0 {
            startCountdown(from: countdownSeconds)
        } else {
            enterPlayingState()
        }
    }

    func pause() {
        cancelCountdown()
        stopScrollTimer()
        playbackState = .paused
        onReadingPositionChanged?(scrollOffset)
    }

    func togglePlayPause() {
        switch playbackState {
        case .paused:
            play(countdownSeconds: isCountdownEnabled ? Self.defaultCountdownSeconds : 0)
        case .countdown, .playing:
            pause()
        }
    }

    func restart() {
        cancelCountdown()
        stopScrollTimer()
        pendingRestoredOffset = nil
        scrollOffset = 0
        playbackState = .paused
        onReadingPositionChanged?(0)
    }

    /// Resets playback and queues a saved scroll offset to be restored once the new script's geometry is measured.
    func prepareForScript(restoringOffset offset: CGFloat) {
        cancelCountdown()
        stopScrollTimer()
        playbackState = .paused
        maxScrollOffset = 0
        let target = max(0, offset)
        pendingRestoredOffset = target
        scrollOffset = target
    }

    func selectSpeedPreset(_ preset: ScrollSpeedPreset) {
        if preset == .custom {
            customSpeed = ScrollSpeedPreset.clamp(effectiveSpeed)
        }
        speedPreset = preset
    }

    func setCustomSpeed(_ pointsPerSecond: Double) {
        customSpeed = ScrollSpeedPreset.clamp(pointsPerSecond)
        speedPreset = .custom
    }

    func increaseSpeed() {
        setCustomSpeed(effectiveSpeed + ScrollSpeedPreset.hotkeyStep)
    }

    func decreaseSpeed() {
        setCustomSpeed(effectiveSpeed - ScrollSpeedPreset.hotkeyStep)
    }

    func setHovering(_ hovering: Bool) {
        guard isHoverPaused != hovering else { return }
        isHoverPaused = hovering

        if playbackState == .playing {
            if hovering {
                stopScrollTimer()
            } else {
                startScrollTimer()
            }
        }
    }

    func updateContentMetrics(contentHeight: CGFloat, viewportHeight: CGFloat) {
        lastViewportHeight = max(60, viewportHeight)
        let newMax = max(0, contentHeight - viewportHeight)
        let hadPendingRestore = pendingRestoredOffset != nil

        guard hadPendingRestore || abs(newMax - maxScrollOffset) > 0.5 else { return }
        maxScrollOffset = newMax

        if let pending = pendingRestoredOffset {
            scrollOffset = clampOffset(pending)
            pendingRestoredOffset = nil
        } else {
            scrollOffset = clampOffset(scrollOffset)
        }

        if playbackState == .playing && maxScrollOffset > 0 && scrollOffset >= maxScrollOffset {
            pause()
        }
    }

    /// Applies vertical trackpad or mouse-wheel scroll deltas (positive delta scrolls up, negative scrolls down).
    func applyTrackpadScroll(deltaY: CGFloat, isPrecise: Bool) {
        pendingRestoredOffset = nil
        let scaledDelta = isPrecise ? deltaY : deltaY * 10
        let updated = clampOffset(scrollOffset - scaledDelta)
        guard abs(updated - scrollOffset) > 0.01 else { return }
        scrollOffset = updated
        onReadingPositionChanged?(scrollOffset)
    }

    func jumpToPreviousSection() {
        pendingRestoredOffset = nil
        let step = max(60, lastViewportHeight * 0.8)
        scrollOffset = clampOffset(scrollOffset - step)
        onReadingPositionChanged?(scrollOffset)
    }

    func jumpToNextSection() {
        pendingRestoredOffset = nil
        let step = max(60, lastViewportHeight * 0.8)
        scrollOffset = clampOffset(scrollOffset + step)
        onReadingPositionChanged?(scrollOffset)
    }

    /// Advances scroll position by an explicit time interval (used by the timer and unit tests).
    func advance(by deltaTime: TimeInterval) {
        guard isActivelyScrolling, deltaTime > 0 else { return }

        // Cap delta so waking from sleep or frame stalls never jump the script far ahead.
        let clampedDelta = min(deltaTime, 0.1)
        let nextOffset = scrollOffset + CGFloat(clampedDelta * effectiveSpeed)

        if maxScrollOffset > 0 && nextOffset >= maxScrollOffset {
            scrollOffset = maxScrollOffset
            pause()
        } else {
            scrollOffset = clampOffset(nextOffset)
        }
    }

    private func startCountdown(from seconds: Int) {
        cancelCountdown()
        playbackState = .countdown(seconds)

        countdownTask = Task { @MainActor [weak self] in
            var remaining = seconds
            while remaining > 0 {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                guard let self, !Task.isCancelled else { return }
                remaining -= 1
                if remaining > 0 {
                    self.playbackState = .countdown(remaining)
                }
            }

            guard let self, !Task.isCancelled else { return }
            self.countdownTask = nil
            self.enterPlayingState()
        }
    }

    private func enterPlayingState() {
        playbackState = .playing
        if !isHoverPaused {
            startScrollTimer()
        }
    }

    private func startScrollTimer() {
        guard scrollTimer == nil else { return }
        lastTickTimestamp = CACurrentMediaTime()

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTimerTick()
            }
        }
        timer.tolerance = 0.002
        RunLoop.main.add(timer, forMode: .common)
        scrollTimer = timer
    }

    private func stopScrollTimer() {
        scrollTimer?.invalidate()
        scrollTimer = nil
        lastTickTimestamp = nil
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
    }

    private func handleTimerTick() {
        guard isActivelyScrolling else {
            stopScrollTimer()
            return
        }

        let now = CACurrentMediaTime()
        let delta = lastTickTimestamp.map { now - $0 } ?? (1.0 / 60.0)
        lastTickTimestamp = now
        advance(by: delta)
    }

    private func clampOffset(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), maxScrollOffset)
    }
}
