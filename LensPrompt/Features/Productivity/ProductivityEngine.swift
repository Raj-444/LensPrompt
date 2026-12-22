import AppKit
import Foundation
import Observation

enum ProductivityItemKind: String, CaseIterable, Equatable, Sendable {
    case pomodoro
    case calendar

    var label: String {
        switch self {
        case .pomodoro: "Pomodoro"
        case .calendar: "Next Event"
        }
    }

    var toggled: ProductivityItemKind {
        switch self {
        case .pomodoro: .calendar
        case .calendar: .pomodoro
        }
    }
}

/// Optional Productivity module (off by default) combining a Pomodoro timer and a
/// read-only EventKit next-meeting countdown, displaying strictly one compact item at a time.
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

    private(set) var activeItem: ProductivityItemKind = .pomodoro
    private(set) var calendarPermission: CalendarPermissionState = .unknown
    private(set) var nextEvent: UpcomingCalendarEvent?
    private(set) var countdownText: String = ""

    private let calendarProvider: any CalendarEventProviding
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
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled

        if !enabled {
            pomodoro.pause()
            stopCalendarRefresh()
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
