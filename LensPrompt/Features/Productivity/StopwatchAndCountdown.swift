import Foundation
import Observation

/// Lightweight stopwatch timer that runs zero timers while idle or paused.
@MainActor
@Observable
final class StopwatchTimer {
    private(set) var elapsedSeconds: Int = 0
    private(set) var isRunning = false

    private var timer: Timer?

    var isTimerActive: Bool {
        timer != nil
    }

    var formattedElapsed: String {
        let hours = elapsedSeconds / 3600
        let mins = (elapsedSeconds % 3600) / 60
        let secs = elapsedSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        newTimer.tolerance = 0.2
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    func pause() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    func reset() {
        pause()
        elapsedSeconds = 0
    }

    func tick(seconds: Int = 1) {
        guard isRunning, seconds > 0 else { return }
        elapsedSeconds += seconds
    }
}

/// Configurable custom countdown timer that runs zero timers while idle or paused.
@MainActor
@Observable
final class CustomCountdownTimer {
    static let presetMinutes: [Int] = [5, 10, 15, 30]

    private(set) var configuredSeconds: Int
    private(set) var remainingSeconds: Int
    private(set) var isRunning = false

    var onCompleted: (@MainActor () -> Void)?

    private var timer: Timer?

    var isTimerActive: Bool {
        timer != nil
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    init(minutes: Int = 10) {
        let clamped = max(1, min(minutes, 180)) * 60
        self.configuredSeconds = clamped
        self.remainingSeconds = clamped
    }

    func setDuration(minutes: Int) {
        pause()
        let clamped = max(1, min(minutes, 180)) * 60
        configuredSeconds = clamped
        remainingSeconds = clamped
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        if remainingSeconds == 0 {
            remainingSeconds = configuredSeconds
        }
        isRunning = true
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        newTimer.tolerance = 0.2
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    func pause() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    func reset() {
        pause()
        remainingSeconds = configuredSeconds
    }

    func tick(seconds: Int = 1) {
        guard isRunning, seconds > 0 else { return }
        if remainingSeconds > seconds {
            remainingSeconds -= seconds
        } else {
            remainingSeconds = 0
            pause()
            onCompleted?()
        }
    }
}
