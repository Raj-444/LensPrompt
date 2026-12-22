import Foundation
import UserNotifications

/// Sends local macOS break and countdown reminder notifications via UserNotifications.
/// Never requests notification permission unless the user enables Productivity reminders.
enum ProductivityNotificationService {
    static func requestPermissionIfNeeded() async -> Bool {
        // Avoid prompting during unit test runs.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        @unknown default:
            return false
        }
    }

    static func sendReminder(title: String, body: String) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }
        Task {
            let allowed = await requestPermissionIfNeeded()
            guard allowed else { return }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "lensprompt.productivity.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            try? await UNUserNotificationCenter.current().add(request)
        }
    }
}
