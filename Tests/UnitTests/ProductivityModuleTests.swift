import Foundation
import SwiftData
import Testing
@testable import LensPrompt

private final class MockCalendarProvider: CalendarEventProviding, @unchecked Sendable {
    var permission: CalendarPermissionState = .granted
    var nextEvent: UpcomingCalendarEvent?
    var requestCount = 0

    func currentPermissionState() -> CalendarPermissionState {
        permission
    }

    func requestReadAccess() async -> CalendarPermissionState {
        requestCount += 1
        return permission
    }

    func fetchNextUpcomingEvent(from now: Date) -> UpcomingCalendarEvent? {
        nextEvent
    }
}

@Suite("Productivity Module")
@MainActor
struct ProductivityModuleTests {
    @Test
    func pomodoroTransitionsPhasesAndStopsTimerWhenPaused() {
        let config = PomodoroConfiguration(
            focusDuration: 10,
            shortBreakDuration: 5,
            longBreakDuration: 15,
            sessionsBeforeLongBreak: 2
        )
        let timer = PomodoroTimer(configuration: config)

        #expect(timer.phase == .focus)
        #expect(timer.remainingSeconds == 10)
        #expect(!timer.isTimerActive)

        timer.start()
        #expect(timer.isTimerActive)
        timer.tick(seconds: 4)
        #expect(timer.remainingSeconds == 6)
        #expect(timer.formattedRemaining == "00:06")

        timer.pause()
        #expect(!timer.isTimerActive)
        #expect(timer.runState == .paused)

        // Complete first focus session -> transitions to short break and stops timer.
        timer.start()
        timer.tick(seconds: 6)
        #expect(timer.phase == .shortBreak)
        #expect(timer.completedFocusSessions == 1)
        #expect(!timer.isTimerActive)

        // Skip short break -> second focus session -> skip -> long break!
        timer.skipPhase()
        #expect(timer.phase == .focus)
        timer.skipPhase()
        #expect(timer.phase == .longBreak)
        #expect(timer.remainingSeconds == 15)
    }

    @Test
    func formatsCalendarCountdownsCleanly() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(CalendarCountdownFormatter.formatCountdown(from: now, to: now) == "now")
        #expect(CalendarCountdownFormatter.formatCountdown(from: now, to: now.addingTimeInterval(45)) == "in 45s")
        #expect(CalendarCountdownFormatter.formatCountdown(from: now, to: now.addingTimeInterval(14 * 60)) == "in 14m")
        #expect(CalendarCountdownFormatter.formatCountdown(from: now, to: now.addingTimeInterval(2 * 3600)) == "in 2h")
        #expect(CalendarCountdownFormatter.formatCountdown(from: now, to: now.addingTimeInterval(2 * 3600 + 5 * 60)) == "in 2h 5m")
    }

    @Test
    func offByDefaultRequestsNoCalendarPermissionUntilCalendarItemSelected() async {
        let suiteName = "com.lensprompt.productivity.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.productivityModuleEnabled)

        let mock = MockCalendarProvider()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        mock.nextEvent = UpcomingCalendarEvent(
            title: "Design Review",
            startDate: now.addingTimeInterval(15 * 60),
            endDate: now.addingTimeInterval(45 * 60)
        )

        let engine = ProductivityEngine(calendarProvider: mock)
        engine.setPrompterVisible(true)
        #expect(!engine.isCalendarTimerActive)
        #expect(mock.requestCount == 0)

        // Enabling defaults to Pomodoro -> still no calendar permission requested!
        engine.setEnabled(true)
        #expect(engine.activeItem == .pomodoro)
        #expect(!engine.isCalendarTimerActive)
        #expect(mock.requestCount == 0)

        // Switching to Next Event activates calendar countdown.
        engine.selectItem(.calendar)
        #expect(engine.activeItem == .calendar)
        await engine.refreshCalendarNow(now: now)
        #expect(engine.nextEvent?.title == "Design Review")
        #expect(engine.countdownText == "in 15m")

        // When prompter starts reading, calendar refresh timer stops.
        engine.setPrompterReading(true)
        #expect(!engine.isCalendarTimerActive)

        // Permission denial clears event and stops timer.
        mock.permission = .denied
        engine.setPrompterReading(false)
        await engine.refreshCalendarNow(now: now)
        #expect(engine.calendarPermission == .denied)
        #expect(engine.nextEvent == nil)
        #expect(!engine.isCalendarTimerActive)
    }

    @Test
    func stopwatchAndCustomCountdownRunAndStopCleanly() {
        let stopwatch = StopwatchTimer()
        #expect(!stopwatch.isTimerActive)
        stopwatch.start()
        #expect(stopwatch.isTimerActive)
        stopwatch.tick(seconds: 65)
        #expect(stopwatch.formattedElapsed == "01:05")
        stopwatch.pause()
        #expect(!stopwatch.isTimerActive)
        stopwatch.reset()
        #expect(stopwatch.elapsedSeconds == 0)

        let countdown = CustomCountdownTimer(minutes: 5)
        var didComplete = false
        countdown.onCompleted = { didComplete = true }
        countdown.setDuration(minutes: 1)
        #expect(countdown.formattedRemaining == "01:00")
        countdown.start()
        countdown.tick(seconds: 60)
        #expect(didComplete)
        #expect(countdown.remainingSeconds == 0)
        #expect(!countdown.isTimerActive)
    }

    @Test
    func calculatesDailyFocusStatsAndStreaksAndPersistsInSwiftData() throws {
        let container = try ScriptStorageService.makeModelContainer(inMemory: true)
        let context = container.mainContext

        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: now)!
        let fourDaysAgo = calendar.date(byAdding: .day, value: -4, to: now)!

        let s1 = FocusSessionRecord(phase: .focus, durationSeconds: 1500, completedAt: now)
        let s2 = FocusSessionRecord(phase: .focus, durationSeconds: 1500, completedAt: now.addingTimeInterval(-300))
        let s3 = FocusSessionRecord(phase: .shortBreak, durationSeconds: 300, completedAt: now)
        let s4 = FocusSessionRecord(phase: .focus, durationSeconds: 1500, completedAt: yesterday)
        let s5 = FocusSessionRecord(phase: .focus, durationSeconds: 1500, completedAt: twoDaysAgo)
        let s6 = FocusSessionRecord(phase: .focus, durationSeconds: 1500, completedAt: fourDaysAgo)

        for session in [s1, s2, s3, s4, s5, s6] {
            context.insert(session)
        }
        let task = QuickTask(title: "Record intro")
        context.insert(task)
        try context.save()

        let fetchedSessions = try context.fetch(FetchDescriptor<FocusSessionRecord>())
        let fetchedTasks = try context.fetch(FetchDescriptor<QuickTask>())

        #expect(fetchedTasks.count == 1)
        #expect(ProductivityStatsCalculator.completedFocusSessionsToday(from: fetchedSessions, now: now, calendar: calendar) == 2)
        #expect(ProductivityStatsCalculator.focusMinutesToday(from: fetchedSessions, now: now, calendar: calendar) == 50)
        #expect(ProductivityStatsCalculator.currentStreakDays(from: fetchedSessions, now: now, calendar: calendar) == 3)
    }
}
