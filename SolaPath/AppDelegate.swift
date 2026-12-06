import SolaPathUI
import UIKit
import UserNotifications

/// Runs the startup order from "Capture" and routes notification taps.
final class AppDelegate: NSObject, UIApplicationDelegate, @MainActor UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppEnvironment.shared.launch()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func applicationProtectedDataDidBecomeAvailable(_ application: UIApplication) {
        AppEnvironment.shared.protectedDataBecameAvailable()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if info["route"] as? String == "recap", let start = info["weekStart"] as? TimeInterval {
            AppEnvironment.shared.model?.showRecap(weekStart: Date(timeIntervalSince1970: start))
        } else if info["route"] != nil {
            AppEnvironment.shared.model?.selectedTab = .timeline
        }
    }
}
