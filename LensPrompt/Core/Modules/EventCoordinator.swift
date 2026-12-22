import Foundation

/// Centralized publish/subscribe event coordinator for LensPrompt's Smart Interaction System.
/// Decouples modules so no module directly reaches into another module's internals.
@MainActor
final class EventCoordinator {
    typealias Handler = @MainActor (AppInteractionEvent) -> Void

    private var subscribers: [UUID: Handler] = [:]
    private(set) var recentEvents: [AppInteractionEvent] = []
    private let maxEventHistory: Int

    init(maxEventHistory: Int = 30) {
        self.maxEventHistory = maxEventHistory
    }

    @discardableResult
    func subscribe(_ handler: @escaping Handler) -> UUID {
        let token = UUID()
        subscribers[token] = handler
        return token
    }

    func unsubscribe(_ token: UUID) {
        subscribers.removeValue(forKey: token)
    }

    func post(_ event: AppInteractionEvent) {
        recentEvents.append(event)
        if recentEvents.count > maxEventHistory {
            recentEvents.removeFirst(recentEvents.count - maxEventHistory)
        }
        for handler in subscribers.values {
            handler(event)
        }
    }
}
