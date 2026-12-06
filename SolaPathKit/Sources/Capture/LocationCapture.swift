import Domain
import Foundation
import Store
#if os(iOS)
import CoreLocation
import UIKit

/// The location side of Capture: visit and significant-change monitoring, trip sampling, the location
/// permission, and status events when "Always" is revoked or recording is paused ("Capture").
@MainActor
public final class LocationCapture: NSObject, CLLocationManagerDelegate {
    let manager = CLLocationManager()
    let sink: CaptureSink
    let configDirectory: URL
    let sampler: TripSampler
    private var session: CLServiceSession?
    private var authWaiters: [CheckedContinuation<CLAuthorizationStatus, Never>] = []
    public private(set) var config: CaptureConfig

    public init(sink: CaptureSink, configDirectory: URL = UnprotectedFiles.directory()) {
        self.sink = sink
        self.configDirectory = configDirectory
        self.config = CaptureConfig.load(from: configDirectory)
        self.sampler = TripSampler(manager: manager)
        super.init()
        manager.delegate = self
        manager.pausesLocationUpdatesAutomatically = true
        manager.activityType = .other
    }

    // MARK: Start and stop

    /// Called at every launch, including background relaunches for location events.
    public func start() {
        config = CaptureConfig.load(from: configDirectory)
        if manager.authorizationStatus == .authorizedAlways {
            session = session ?? CLServiceSession(authorization: .always)
        }
        applyMonitoring()
    }

    func applyMonitoring() {
        let allowed = manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse
        if allowed && !config.recordingPaused {
            manager.startMonitoringVisits()
            manager.startMonitoringSignificantLocationChanges()
        } else {
            manager.stopMonitoringVisits()
            manager.stopMonitoringSignificantLocationChanges()
            sampler.stop()
        }
    }

    public func setPaused(_ paused: Bool) {
        guard config.recordingPaused != paused else { return }
        config.recordingPaused = paused
        try? config.save(to: configDirectory)
        applyMonitoring()
        let status = RawStatus(time: Date(), kind: paused ? .recordingPaused : .recordingResumed)
        Task { [sink] in
            await sink.record(RawTrace(status: [status]))
            await sink.wake(.settingsChanged)
        }
    }

    public func setSamplingPolicy(_ policy: TripSamplingPolicy) {
        config.samplingPolicy = policy
        try? config.save(to: configDirectory)
        if policy == .none { sampler.stop() }
    }

    // MARK: Permission

    public var authorization: CLAuthorizationStatus { manager.authorizationStatus }
    public var isApproximate: Bool { manager.accuracyAuthorization == .reducedAccuracy }

    public func requestWhenInUse() async -> CLAuthorizationStatus {
        guard manager.authorizationStatus == .notDetermined else { return manager.authorizationStatus }
        manager.requestWhenInUseAuthorization()
        return await withCheckedContinuation { authWaiters.append($0) }
    }

    /// Asks for "Always". iOS may show the upgrade prompt later instead of now; the call returns after
    /// a short wait either way.
    public func requestAlways() async -> CLAuthorizationStatus {
        guard manager.authorizationStatus != .authorizedAlways else { return .authorizedAlways }
        session = CLServiceSession(authorization: .always)
        let before = manager.authorizationStatus
        manager.requestAlwaysAuthorization()
        // The prompt may not appear at all; poll for a few seconds instead of waiting for a callback.
        for _ in 0..<40 where manager.authorizationStatus == before {
            try? await Task.sleep(for: .milliseconds(250))
        }
        return manager.authorizationStatus
    }

    /// Problems for the Status screen; empty when recording works.
    public func problems() -> [String] {
        var out: [String] = []
        switch manager.authorizationStatus {
        case .authorizedAlways: break
        case .authorizedWhenInUse: out.append("location.whenInUse")
        case .notDetermined: out.append("location.notDetermined")
        default: out.append("location.denied")
        }
        if isApproximate { out.append("location.approximate") }
        if !CLLocationManager.significantLocationChangeMonitoringAvailable() { out.append("location.slcUnavailable") }
        if UIApplication.shared.backgroundRefreshStatus != .available { out.append("backgroundRefresh.off") }
        return out
    }

    // MARK: Delegate

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            let waiters = authWaiters
            authWaiters.removeAll()
            for w in waiters { w.resume(returning: status) }
            let always = status == .authorizedAlways
            if always { session = session ?? CLServiceSession(authorization: .always) }
            // A status event when "Always" is lost or comes back, so the timeline shows a gap.
            let wasAlways = UserDefaults.standard.object(forKey: "capture.wasAlways") as? Bool
            if let wasAlways, wasAlways != always {
                let event = RawStatus(time: Date(), kind: always ? .permissionRestored : .permissionRevoked)
                Task { [sink] in await sink.record(RawTrace(status: [event])) }
            }
            if status != .notDetermined { UserDefaults.standard.set(always, forKey: "capture.wasAlways") }
            applyMonitoring()
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let arrival = visit.arrivalDate == .distantPast ? nil : visit.arrivalDate
        let departure = visit.departureDate == .distantFuture ? nil : visit.departureDate
        let raw = RawVisit(arrival: arrival, departure: departure,
                           coordinate: Coordinate(latitude: visit.coordinate.latitude, longitude: visit.coordinate.longitude),
                           accuracy: visit.horizontalAccuracy, timeZoneID: TimeZone.current.identifier, receivedAt: Date())
        MainActor.assumeIsolated { handleWake(RawTrace(visits: [raw]), source: nil) }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let tz = TimeZone.current.identifier
        MainActor.assumeIsolated {
            let isGPS = sampler.isSampling
            let points = locations.filter { $0.horizontalAccuracy >= 0 }.map { l in
                RawPoint(time: l.timestamp, coordinate: Coordinate(latitude: l.coordinate.latitude,
                                                                   longitude: l.coordinate.longitude),
                         accuracy: l.horizontalAccuracy, speed: l.speed >= 0 ? l.speed : nil,
                         source: isGPS ? .gps : .significantChange, timeZoneID: tz)
            }
            handleWake(RawTrace(points: points), source: isGPS ? .gps : .significantChange)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated public func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { sampler.stop() }
    }

    /// Records the event inside a background task, applies the sampling policy, and asks for a pass.
    func handleWake(_ trace: RawTrace, source: RawLocationSource?) {
        guard !config.recordingPaused else { return }
        let app = UIApplication.shared
        var taskID = UIBackgroundTaskIdentifier.invalid
        taskID = app.beginBackgroundTask(withName: "SolaPath.capture") {
            app.endBackgroundTask(taskID)
            taskID = .invalid
        }
        if source == .significantChange, config.samplingPolicy == .driving { sampler.considerStarting() }
        if source == .gps { sampler.checkStop() }
        let id = taskID
        Task { [sink] in
            await sink.record(trace)
            // GPS fixes while driving don't each need a pass.
            if source != .gps { await sink.wake(.locationEvent) }
            await MainActor.run {
                if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
            }
        }
    }
}
#endif
