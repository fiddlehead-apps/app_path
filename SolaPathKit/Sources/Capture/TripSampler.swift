import Domain
import Foundation
#if os(iOS)
import CoreLocation
import CoreMotion

/// The `driving` trip sampling policy: standard location updates while motion says automotive, then stop.
/// Starts on a significant-change wake when the latest motion is automotive; stops once motion has been
/// non-automotive for 3 minutes, or when iOS pauses the updates. Phase 0 measures its battery cost.
@MainActor
final class TripSampler {
    static let stopAfter: TimeInterval = 3 * 60

    let manager: CLLocationManager
    let activity = CMMotionActivityManager()
    private(set) var isSampling = false
    private var nonAutomotiveSince: Date?

    init(manager: CLLocationManager) {
        self.manager = manager
    }

    func considerStarting() {
        guard !isSampling, CMMotionActivityManager.isActivityAvailable() else { return }
        let now = Date()
        activity.queryActivityStarting(from: now.addingTimeInterval(-300), to: now, to: .main) { [weak self] acts, _ in
            let automotive = acts?.last?.automotive ?? false
            MainActor.assumeIsolated {
                if automotive { self?.startSampling() }
            }
        }
    }

    private func startSampling() {
        isSampling = true
        nonAutomotiveSince = nil
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 200
        manager.activityType = .automotiveNavigation
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = true
        manager.startUpdatingLocation()
        activity.startActivityUpdates(to: .main) { [weak self] a in
            guard let a else { return }
            let automotive = a.automotive
            MainActor.assumeIsolated {
                guard let self else { return }
                if automotive { self.nonAutomotiveSince = nil } else if self.nonAutomotiveSince == nil {
                    self.nonAutomotiveSince = Date()
                }
                self.checkStop()
            }
        }
    }

    func checkStop() {
        guard isSampling, let since = nonAutomotiveSince, Date().timeIntervalSince(since) >= Self.stopAfter else { return }
        stop()
    }

    func stop() {
        guard isSampling else { return }
        isSampling = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        activity.stopActivityUpdates()
    }
}
#endif
