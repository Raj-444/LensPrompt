import Foundation
import Observation

enum PomodoroPhase: String, Equatable, Sendable {
    case focus
    case shortBreak
    case longBreak

    var label: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Break"
        case .longBreak: "Long Break"
        }
    }
}

enum PomodoroRunState: Equatable, Sendable {
    case idle
    case running
    case paused
}

struct PomodoroConfiguration: Equatable, Sendable {
    var focusDuration: TimeInterval = 25 * 60
    var shortBreakDuration: TimeInterval = 5 * 60
    var longBreakDuration: TimeInterval = 15 * 60
    var sessionsBeforeLongBreak: Int = 4

    static let `default` = PomodoroConfiguration()
}

/// Lightweight Pomodoro timer that keeps CPU usage at zero whenever idle or paused.
@MainActor
@Observable
final class PomodoroTimer {
    let configuration: PomodoroConfiguration

    private(set) var phase: PomodoroPhase = .focus
    private(set) var runState: PomodoroRunState = .idle
    private(set) var remainingSeconds: Int
    private(set) var completedFocusSessions = 0

    var onPhaseCompleted: (@MainActor (_ finishedPhase: PomodoroPhase, _ durationSeconds: Int) -> Void)?

    private var timer: Timer?

    var isTimerActive: Bool {
        timer != nil
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    init(configuration: PomodoroConfiguration = .default) {
        self.configuration = configuration
        self.remainingSeconds = Int(configuration.focusDuration)
    }

    func toggleStartPause() {
        switch runState {
        case .idle, .paused:
            start()
        case .running:
            pause()
        }
    }

    func start() {
        guard runState != .running else { return }
        runState = .running
        startTimer()
    }

    func pause() {
        stopTimer()
        if runState == .running {
            runState = .paused
        }
    }

    func reset() {
        stopTimer()
        runState = .idle
        remainingSeconds = durationSeconds(for: phase)
    }

    func skipPhase() {
        stopTimer()
        runState = .idle
        advancePhase()
    }

    /// Deterministic tick used by the 1-second timer and unit tests.
    func tick(seconds: Int = 1) {
        guard runState == .running, seconds > 0 else { return }
        if remainingSeconds > seconds {
            remainingSeconds -= seconds
        } else {
            let finishedPhase = phase
            let finishedDuration = durationSeconds(for: finishedPhase)
            stopTimer()
            runState = .idle
            advancePhase()
            onPhaseCompleted?(finishedPhase, finishedDuration)
        }
    }

    private func advancePhase() {
        switch phase {
        case .focus:
            completedFocusSessions += 1
            if completedFocusSessions % configuration.sessionsBeforeLongBreak == 0 {
                phase = .longBreak
            } else {
                phase = .shortBreak
            }
        case .shortBreak, .longBreak:
            phase = .focus
        }
        remainingSeconds = durationSeconds(for: phase)
    }

    private func durationSeconds(for phase: PomodoroPhase) -> Int {
        switch phase {
        case .focus: Int(configuration.focusDuration)
        case .shortBreak: Int(configuration.shortBreakDuration)
        case .longBreak: Int(configuration.longBreakDuration)
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        newTimer.tolerance = 0.2
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
