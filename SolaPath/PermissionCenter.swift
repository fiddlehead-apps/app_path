import Capture
import CoreLocation
import CoreMotion
import Domain
import Enrichment
import Notifications
import UserNotifications

/// Combines the permission requests of Capture (location, motion), Enrichment (Health) and
/// Notifications behind `PermissionRequesting`.
@MainActor
final class PermissionCenter: PermissionRequesting {
    weak var capture: LocationCapture?
    var health: HealthKitDistance?
    var scheduler: NotificationScheduler?

    func state(of kind: PermissionKind) async -> PermissionState {
        switch kind {
        case .locationWhenInUse, .locationAlways:
            switch capture?.authorization ?? .notDetermined {
            case .authorizedAlways: return capture?.isApproximate == true ? .limited : .granted
            case .authorizedWhenInUse: return kind == .locationAlways ? .limited : .granted
            case .notDetermined: return .notDetermined
            default: return .denied
            }
        case .motion:
            switch CMMotionActivityManager.authorizationStatus() {
            case .authorized: return .granted
            case .notDetermined: return .notDetermined
            default: return .denied
            }
        case .health:
            // HealthKit doesn't reveal read access; "asked" is all we know.
            return await (health?.hasAsked() ?? false) ? .granted : .notDetermined
        case .notifications:
            switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
            case .authorized, .provisional, .ephemeral: return .granted
            case .notDetermined: return .notDetermined
            default: return .denied
            }
        }
    }

    func request(_ kind: PermissionKind) async -> PermissionState {
        switch kind {
        case .locationWhenInUse: _ = await capture?.requestWhenInUse()
        case .locationAlways: _ = await capture?.requestAlways()
        case .motion: _ = await MotionCopyStage.requestPermission()
        case .health: _ = await (health ?? HealthKitDistance()).requestAuthorization()
        case .notifications: _ = await (scheduler?.requestAuthorization() ?? false)
        }
        return await state(of: kind)
    }

    nonisolated static func motionProblems() -> [String] {
        let status = CMMotionActivityManager.authorizationStatus()
        return status == .denied || status == .restricted ? ["motion.denied"] : []
    }
}
