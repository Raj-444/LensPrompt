import AppKit
import EventKit
import Foundation

struct UpcomingCalendarEvent: Equatable, Sendable {
    let title: String
    let startDate: Date
    let endDate: Date
}

enum CalendarPermissionState: Equatable, Sendable {
    case unknown
    case granted
    case denied
    case restricted

    var isGranted: Bool {
        self == .granted
    }

    var userMessage: String? {
        switch self {
        case .unknown, .granted:
            nil
        case .denied:
            "Calendar access was denied. Enable LensPrompt in System Settings → Privacy & Security → Calendars."
        case .restricted:
            "Calendar access is restricted on this Mac."
        }
    }
}

protocol CalendarEventProviding: Sendable {
    func currentPermissionState() -> CalendarPermissionState
    func requestReadAccess() async -> CalendarPermissionState
    func fetchNextUpcomingEvent(from now: Date) -> UpcomingCalendarEvent?
}

/// Pure Swift helper for formatting countdowns to upcoming calendar events.
enum CalendarCountdownFormatter {
    static func formatCountdown(from now: Date, to startDate: Date) -> String {
        let interval = max(0, Int(ceil(startDate.timeIntervalSince(now))))
        if interval == 0 {
            return "now"
        }
        if interval < 60 {
            return "in \(interval)s"
        }
        let totalMinutes = (interval + 59) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return "in \(minutes)m"
        } else if minutes == 0 {
            return "in \(hours)h"
        } else {
            return "in \(hours)h \(minutes)m"
        }
    }
}

/// Read-only EventKit provider that fetches the next upcoming non-all-day calendar event within 24 hours.
final class EventKitCalendarProvider: CalendarEventProviding, @unchecked Sendable {
    private let eventStore = EKEventStore()

    func currentPermissionState() -> CalendarPermissionState {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            return .granted
        case .denied, .writeOnly:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .unknown
        @unknown default:
            return .unknown
        }
    }

    func requestReadAccess() async -> CalendarPermissionState {
        let current = currentPermissionState()
        if current != .unknown {
            return current
        }

        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            return granted ? .granted : .denied
        } catch {
            return .denied
        }
    }

    func fetchNextUpcomingEvent(from now: Date) -> UpcomingCalendarEvent? {
        guard currentPermissionState().isGranted else { return nil }

        let endWindow = now.addingTimeInterval(24 * 60 * 60)
        let predicate = eventStore.predicateForEvents(withStart: now, end: endWindow, calendars: nil)
        let events = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.startDate >= now }
            .sorted { $0.startDate < $1.startDate }

        guard let next = events.first else { return nil }
        let title = (next.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return UpcomingCalendarEvent(
            title: title.isEmpty ? "Upcoming Event" : title,
            startDate: next.startDate,
            endDate: next.endDate
        )
    }
}
