import Foundation
import SwiftData

@Model
final class QuickTask {
    var id: UUID
    var title: String
    var isCompleted: Bool
    var createdAt: Date
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        createdAt: Date = .now,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

@Model
final class FocusSessionRecord {
    var id: UUID
    var phaseRaw: String
    var durationSeconds: Int
    var completedAt: Date

    init(
        id: UUID = UUID(),
        phase: PomodoroPhase = .focus,
        durationSeconds: Int,
        completedAt: Date = .now
    ) {
        self.id = id
        self.phaseRaw = phase.rawValue
        self.durationSeconds = max(0, durationSeconds)
        self.completedAt = completedAt
    }

    var phase: PomodoroPhase {
        PomodoroPhase(rawValue: phaseRaw) ?? .focus
    }
}

/// Pure Swift calculator for daily focus goals, minutes, and consecutive-day streaks.
enum ProductivityStatsCalculator {
    static func completedFocusSessionsToday(
        from sessions: [FocusSessionRecord],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        sessions.filter {
            $0.phase == .focus && calendar.isDate($0.completedAt, inSameDayAs: now)
        }.count
    }

    static func focusMinutesToday(
        from sessions: [FocusSessionRecord],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let totalSeconds = sessions
            .filter { $0.phase == .focus && calendar.isDate($0.completedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.durationSeconds }
        return totalSeconds / 60
    }

    /// Counts consecutive calendar days (ending today, or yesterday if today has none yet)
    /// that have at least one completed focus session.
    static func currentStreakDays(
        from sessions: [FocusSessionRecord],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let focusDays = Set(
            sessions
                .filter { $0.phase == .focus }
                .map { calendar.startOfDay(for: $0.completedAt) }
        )
        guard !focusDays.isEmpty else { return 0 }

        let today = calendar.startOfDay(for: now)
        var cursor: Date
        if focusDays.contains(today) {
            cursor = today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
                  focusDays.contains(yesterday) {
            cursor = yesterday
        } else {
            return 0
        }

        var streak = 0
        while focusDays.contains(cursor) {
            streak += 1
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }
            cursor = previousDay
        }
        return streak
    }
}
