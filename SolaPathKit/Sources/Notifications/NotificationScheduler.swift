import Domain
import Foundation
import Store
#if canImport(UserNotifications)
import UserNotifications

/// Delivers planned notifications through `UNUserNotificationCenter` and logs them, so each is sent once.
public final class NotificationScheduler: Sendable {
    public static let recapIdentifier = "weekly-recap"
    public static let routeKey = "route"

    let writer: StoreWriter
    let texts: NotificationTexts

    public init(writer: StoreWriter, texts: NotificationTexts = NotificationTexts()) {
        self.writer = writer
        self.texts = texts
    }

    var center: UNUserNotificationCenter { .current() }

    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    public func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    public func deliver(_ plan: NotificationPlanner.Plan) async throws {
        let status = await authorizationStatus()
        let allowed = status == .authorized || status == .provisional
        for n in plan.send {
            // Logged even when notifications are off, so turning them on later doesn't flood old ones.
            try await writer.logNotification(kind: n.kind, key: n.key)
            guard allowed else { continue }
            let content = UNMutableNotificationContent()
            content.title = n.title
            content.body = n.body
            content.threadIdentifier = n.kind.rawValue
            content.userInfo = [Self.routeKey: n.kind.rawValue]
            try await center.add(UNNotificationRequest(identifier: n.key, content: content, trigger: nil))
        }
        if let recap = plan.recap, allowed {
            let content = UNMutableNotificationContent()
            content.title = texts.recapTitle()
            content.body = recap.body
            content.threadIdentifier = NotificationKind.weeklyRecap.rawValue
            content.userInfo = [Self.routeKey: "recap", "weekStart": recap.weekStart.timeIntervalSince1970]
            let trigger = UNCalendarNotificationTrigger(dateMatching: recap.fireDate, repeats: false)
            try await center.add(UNNotificationRequest(identifier: Self.recapIdentifier, content: content,
                                                       trigger: trigger))
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [Self.recapIdentifier])
        }
    }
}
#endif
