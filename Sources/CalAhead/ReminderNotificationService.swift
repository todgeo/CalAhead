import Foundation
import UserNotifications
import CalAheadCore

@MainActor
protocol ReminderNotificationService {
    func pendingIDs() async -> Set<String>
    func deliveredIDs() async -> Set<String>
    func schedule(_ request: ReminderRequest, privacy: Bool) async -> Bool
    func removePending(_ ids: [String])
    func removeDelivered(_ ids: [String])
    func cancelAll()
}

@MainActor
struct SystemReminderNotifications: ReminderNotificationService {
    let center: UNUserNotificationCenter
    func pendingIDs() async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { @Sendable requests in
                continuation.resume(returning: Set(requests.map(\.identifier)))
            }
        }
    }
    func deliveredIDs() async -> Set<String> {
        await withCheckedContinuation { continuation in
            center.getDeliveredNotifications { @Sendable notifications in
                continuation.resume(returning: Set(notifications.map { $0.request.identifier }))
            }
        }
    }
    func schedule(_ request: ReminderRequest, privacy: Bool) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = privacy ? "Meeting starting soon" : request.event.title
        content.body = "\(request.event.startDate.formatted(date: .omitted, time: .shortened)) · Join when you are ready"
        content.categoryIdentifier = "meeting"
        content.sound = .default
        content.userInfo = ["occurrence": request.id]
        let notification = UNNotificationRequest(identifier: request.id, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, request.fireDate.timeIntervalSinceNow), repeats: false))
        return await withCheckedContinuation { continuation in
            center.add(notification) { @Sendable error in continuation.resume(returning: error == nil) }
        }
    }
    func removePending(_ ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }
    func removeDelivered(_ ids: [String]) { center.removeDeliveredNotifications(withIdentifiers: ids) }
    func cancelAll() { center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications() }
}
