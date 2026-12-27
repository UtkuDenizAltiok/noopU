#if os(iOS)
import Foundation
import UserNotifications

/// One passive request. Scheduling never asks for notification permission.
/// Keep Notification Center IPC off the UI thread, including removal when
/// the preference is off. Even removal can wait for a synchronous XPC reply.
@MainActor
enum SyncReminder {
    private static var updates = SyncReminderUpdates()
    private static var armLogged = false
    private static var failureLogged = false
    private static var report: ((String) -> Void)?
    private static let delivery = DispatchQueue(label: "com.noopapp.sync-reminder", qos: .utility)

    static func rearm(enabled: Bool, lastSyncedAt: TimeInterval?, foreground: Bool,
                      log: @escaping (String) -> Void) {
        let fire = SyncReminderPolicy.fireDate(enabled: enabled, lastSyncedAt: lastSyncedAt, now: Date())
        report = fire == nil ? nil : log
        if let work = updates.submit(fire: fire, foreground: foreground) { send(work) }
    }

    private static func send(_ work: SyncReminderUpdates.Work) {
        delivery.async {
            let center = UNUserNotificationCenter.current()
            let id = SyncReminderPolicy.identifier
            if work.clearDelivered { center.removeDeliveredNotifications(withIdentifiers: [id]) }
            guard let fire = work.fire else {
                center.removePendingNotificationRequests(withIdentifiers: [id])
                Task { @MainActor in finished(work, success: true) }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Strap not synced")
            content.body = String(localized: "noopU hasn't synced your strap in the last 3 hours. Open noopU to resume syncing.")
            content.interruptionLevel = .passive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fire.timeIntervalSinceNow), repeats: false)
            let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            center.add(request) { error in
                let success = error == nil
                Task { @MainActor in finished(work, success: success) }
            }
        }
    }

    /// Wait for the previous add to complete before applying a newer date or
    /// withdrawal. Otherwise a late add could outlive the user's opt-out.
    private static func finished(_ work: SyncReminderUpdates.Work, success: Bool) {
        if let next = updates.finished() {
            send(next)
            return
        }
        defer { report = nil }
        guard let fire = work.fire else { return }
        if !success {
            if !failureLogged { report?("Sync reminder could not be scheduled.") }
            failureLogged = true
        } else if !armLogged {
            armLogged = true
            let time = fire.formatted(date: .omitted, time: .shortened)
            report?("Sync reminder armed for \(time). Each sync moves it 3 hours ahead.")
        }
    }

    /// Called only when the wearer explicitly enables the switch.
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }
}
#endif
