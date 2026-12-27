import Foundation
import UserNotifications

/// One group of mutually exclusive requests (daily or per weekday).
/// A slow permission sheet must never undo a later edit or opt-out.
/// Keep system calls off the main thread, and wait for outstanding adds
/// before removing old IDs so a delayed add cannot resurrect a reminder.
@MainActor
final class NotificationReplacements {
    typealias Delivery = @Sendable ([UNNotificationRequest]) async -> Void

    private var revision: UInt64 = 0
    private var withdrawn = false
    private var queued: [UNNotificationRequest]?
    private var worker: Task<Void, Never>?
    private let deliver: Delivery

    init(ids: [String]) {
        deliver = { requests in
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: ids)
            for request in requests {
                try? await center.add(request)
            }
        }
    }

    init(deliver: @escaping Delivery) {
        self.deliver = deliver
    }

    func beginEdit() -> UInt64 {
        revision &+= 1
        return revision
    }

    func isCurrent(_ edit: UInt64) -> Bool { edit == revision }

    @discardableResult
    func replace(with requests: [UNNotificationRequest]) -> Task<Void, Never>? {
        if requests.isEmpty, withdrawn { return worker }
        withdrawn = requests.isEmpty
        queued = requests
        if let worker { return worker }
        let task = Task { [deliver] in
            while let batch = queued {
                queued = nil
                await Task.detached(priority: .utility) { await deliver(batch) }.value
            }
            worker = nil
        }
        worker = task
        return task
    }
}
