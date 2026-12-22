import Foundation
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
        engine.toggleActiveItem()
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
}
