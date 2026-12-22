import EventKit
import Foundation

struct ReminderSummary: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let dueDate: Date?
}

protocol RemindersProviding: Sendable {
    func requestReadAccess() async -> Bool
    func fetchIncompleteReminders() async -> [ReminderSummary]
}

/// Read-only EventKit Reminders provider with nonisolated callback bridging for Swift 6.
final class EventKitRemindersProvider: RemindersProviding, @unchecked Sendable {
    private let store = EKEventStore()

    func requestReadAccess() async -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return true
        case .denied, .restricted, .writeOnly:
            return false
        case .notDetermined:
            return (try? await store.requestFullAccessToReminders()) ?? false
        @unknown default:
            return false
        }
    }

    func fetchIncompleteReminders() async -> [ReminderSummary] {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            return []
        }
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil,
            ending: nil,
            calendars: nil
        )
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let mapped = (reminders ?? [])
                    .prefix(10)
                    .map { reminder in
                        ReminderSummary(
                            id: reminder.calendarItemIdentifier,
                            title: reminder.title ?? "Reminder",
                            dueDate: reminder.dueDateComponents?.date
                        )
                    }
                continuation.resume(returning: Array(mapped))
            }
        }
    }
}
