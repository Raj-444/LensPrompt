import AppKit
import Foundation
import Observation
import SwiftData

enum ProductivityItemKind: String, CaseIterable, Equatable, Sendable {
    case pomodoro
    case countdown
    case stopwatch
    case calendar

    var label: String {
        switch self {
        case .pomodoro: "Pomodoro"
        case .countdown: "Countdown"
        case .stopwatch: "Stopwatch"
        case .calendar: "Next Event"
        }
    }

    var systemImage: String {
        switch self {
        case .pomodoro: "timer"
        case .countdown: "hourglass"
        case .stopwatch: "stopwatch"
        case .calendar: "calendar"
        }
    }

    var toggled: ProductivityItemKind {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .pomodoro }
        return all[(idx + 1) % all.count]
    }
}

/// Optional Productivity module (off by default) combining Pomodoro, Custom Countdown,
/// Stopwatch, Quick Tasks/Streaks (SwiftData), break reminders, and read-only EventKit
/// next-meeting countdown, displaying strictly one compact item at a time in the notch.
@MainActor
@Observable
final class ProductivityEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .productivity }

    func setModuleEnabled(_ enabled: Bool) {
        setEnabled(enabled)
    }

    func stopModuleWork() {
        stopAll()
    }

    let pomodoro: PomodoroTimer
    let countdown = CustomCountdownTimer(minutes: 10)
    let stopwatch = StopwatchTimer()

    private(set) var activeItem: ProductivityItemKind = .pomodoro
    private(set) var calendarPermission: CalendarPermissionState = .unknown
    private(set) var nextEvent: UpcomingCalendarEvent?
    private(set) var countdownText: String = ""

    var breakRemindersEnabled = true

    private let calendarProvider: any CalendarEventProviding
    private var modelContext: ModelContext?
    private var isEnabled = false
    private var isPrompterVisible = false
    private var isPrompterReading = false
    private var calendarRefreshTimer: Timer?
    private var permissionTask: Task<Void, Never>?

    var isCalendarTimerActive: Bool {
        calendarRefreshTimer != nil
    }

    init(
        pomodoro: PomodoroTimer = PomodoroTimer(),
        calendarProvider: any CalendarEventProviding = EventKitCalendarProvider()
    ) {
        self.pomodoro = pomodoro
        self.calendarProvider = calendarProvider

        self.pomodoro.onPhaseCompleted = { [weak self] finishedPhase, durationSeconds in
            self?.handlePomodoroPhaseCompleted(finishedPhase, durationSeconds: durationSeconds)
        }
        self.countdown.onCompleted = { [weak self] in
            self?.handleCustomCountdownCompleted()
        }
    }

    func attachModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled

        if !enabled {
            stopAll()
        } else {
            syncCalendarLifecycle()
        }
    }

    func setPrompterVisible(_ visible: Bool) {
        guard isPrompterVisible != visible else { return }
        isPrompterVisible = visible
        syncCalendarLifecycle()
    }

    func setPrompterReading(_ reading: Bool) {
        guard isPrompterReading != reading else { return }
        isPrompterReading = reading
        syncCalendarLifecycle()
    }

    func selectItem(_ item: ProductivityItemKind) {
        guard activeItem != item else { return }
        activeItem = item
        if item == .calendar && isEnabled {
            permissionTask?.cancel()
            permissionTask = Task { @MainActor [weak self] in
                await self?.refreshCalendarNow()
            }
        }
        syncCalendarLifecycle()
    }

    func toggleActiveItem() {
        selectItem(activeItem.toggled)
    }

    func stopAll() {
        pomodoro.pause()
        countdown.pause()
        stopwatch.pause()
        stopCalendarRefresh()
    }

    func refreshCalendarNow(now: Date = .now) async {
        guard isEnabled else { return }

        let status = await calendarProvider.requestReadAccess()
        calendarPermission = status
        guard status.isGranted else {
            nextEvent = nil
            countdownText = ""
            stopCalendarRefresh()
            return
        }

        nextEvent = calendarProvider.fetchNextUpcomingEvent(from: now)
        updateCountdownText(now: now)
    }

    func updateCountdownText(now: Date = .now) {
        guard let event = nextEvent else {
            countdownText = ""
            return
        }
        countdownText = CalendarCountdownFormatter.formatCountdown(from: now, to: event.startDate)
    }

    func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systemsettings:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    private func handlePomodoroPhaseCompleted(_ finishedPhase: PomodoroPhase, durationSeconds: Int) {
        if let modelContext {
            let record = FocusSessionRecord(
                phase: finishedPhase,
                durationSeconds: durationSeconds,
                completedAt: .now
            )
            modelContext.insert(record)
            try? modelContext.save()
        }

        guard breakRemindersEnabled else { return }
        if finishedPhase == .focus {
            ProductivityNotificationService.sendReminder(
                title: "Focus Session Complete",
                body: "Great work! Time for a \(pomodoro.phase.label.lowercased())."
            )
        } else {
            ProductivityNotificationService.sendReminder(
                title: "Break Complete",
                body: "Ready to start your next focus session?"
            )
        }
    }

    private func handleCustomCountdownCompleted() {
        guard breakRemindersEnabled else { return }
        ProductivityNotificationService.sendReminder(
            title: "Countdown Finished",
            body: "Your LensPrompt countdown timer has reached 00:00."
        )
    }

    private func syncCalendarLifecycle() {
        guard isEnabled && activeItem == .calendar && isPrompterVisible && !isPrompterReading else {
            stopCalendarRefresh()
            return
        }

        permissionTask?.cancel()
        permissionTask = Task { @MainActor [weak self] in
            await self?.refreshCalendarNow()
        }

        guard calendarRefreshTimer == nil else { return }
        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshCalendarNow()
            }
        }
        timer.tolerance = 2.0
        RunLoop.main.add(timer, forMode: .common)
        calendarRefreshTimer = timer
    }

    private func stopCalendarRefresh() {
        permissionTask?.cancel()
        permissionTask = nil
        calendarRefreshTimer?.invalidate()
        calendarRefreshTimer = nil
    }
}
