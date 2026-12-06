import Domain
import Foundation
import Store

/// "Job queue": names places (geocoding) and measures legs (distance), in priority order,
/// within the pass's time budget.
public struct JobQueue: Sendable {
    public static let maxAttempts = 8
    public static let fixedLocale = Locale(identifier: "en_US_POSIX")

    let writer: StoreWriter
    let geocoder: any ReverseGeocoder
    let placeNames: (any PlaceNameProvider)?
    let distances: DistanceCalculator
    let network: any NetworkStatus
    let limiter: RateLimiter
    let businessNames: @Sendable () -> Bool
    let healthAvailable: @Sendable () -> Bool
    let clock: any TimeSource
    let displayLocale: Locale

    public init(writer: StoreWriter, geocoder: any ReverseGeocoder, placeNames: (any PlaceNameProvider)?,
                distances: DistanceCalculator, network: any NetworkStatus, limiter: RateLimiter,
                businessNames: @escaping @Sendable () -> Bool, healthAvailable: @escaping @Sendable () -> Bool,
                clock: any TimeSource = SystemTime(), displayLocale: Locale = .current) {
        self.writer = writer
        self.geocoder = geocoder
        self.placeNames = placeNames
        self.distances = distances
        self.network = network
        self.limiter = limiter
        self.businessNames = businessNames
        self.healthAvailable = healthAvailable
        self.clock = clock
        self.displayLocale = displayLocale
    }

    /// Delay before retrying a job that failed `attempts` times: doubling from 2 s, at most 10 min.
    static func retryDelay(attempts: Int) -> TimeInterval {
        min(600, 2 * pow(2, Double(max(0, attempts - 1))))
    }

    // MARK: Geocoding

    /// Runs due geocode jobs until the budget ends, the queue is empty, or the network is gone.
    @discardableResult
    public func runGeocodes(_ context: StageContext) async throws -> Int {
        var done = 0
        while context.hasTime(clock, reserve: StageContext.jobReserve) {
            // Offline: pause the whole queue; nothing is counted as an attempt (fix for B3).
            guard network.isOnline else { break }
            let jobs = try await writer.dueGeocodeJobs(now: clock.now, limit: 10)
            if jobs.isEmpty { break }
            for job in jobs {
                guard context.hasTime(clock, reserve: StageContext.jobReserve), network.isOnline else { return done }
                if try await geocode(job) { done += 1 } else { return done }
            }
        }
        return done
    }

    /// Returns `false` when the queue should stop for this pass (offline or throttled).
    func geocode(_ job: GeocodeTask) async throws -> Bool {
        do {
            try await limiter.acquire()
            guard let result = try await geocoder.geocode(job.centre, locale: Self.fixedLocale) else {
                await limiter.reportSuccess()
                try await writer.completeGeocode(jobID: job.jobID, placeID: job.placeID, update: nil)
                return true
            }
            await limiter.reportSuccess()
            var city: CityInfo?
            if let cc = result.countryCode, let context = result.cityWithContext ?? result.cityName {
                let key = CityKey.make(countryCode: cc, city: context)
                if let existing = try await writer.city(forKey: key) {
                    city = existing
                } else {
                    // One request per city, in the device's language, for the display name.
                    try await limiter.acquire()
                    let local = try await geocoder.geocode(job.centre, locale: displayLocale)
                    await limiter.reportSuccess()
                    let name = local?.cityName ?? result.cityName ?? context
                    city = try await writer.createCity(key: key, displayName: name, countryCode: cc.uppercased(),
                                                       centre: job.centre)
                }
            }
            var poi: POIResult?
            if businessNames(), let placeNames {
                try await limiter.acquire()
                poi = try await placeNames.nearestPOI(job.centre, radius: 50)
                await limiter.reportSuccess()
            }
            try await writer.completeGeocode(
                jobID: job.jobID, placeID: job.placeID,
                update: PlaceGeocodeUpdate(address: result.address, countryCode: result.countryCode?.uppercased(),
                                           city: city, poi: poi))
            return true
        } catch let error as GeocodeError {
            let next: Date
            switch error {
            case .throttled:
                await limiter.reportThrottled()
                next = await limiter.nextSlot
            case .network:
                next = clock.now.addingTimeInterval(60)
            case .other:
                next = clock.now.addingTimeInterval(Self.retryDelay(attempts: job.attempts + 1))
            }
            try await writer.rescheduleGeocode(jobID: job.jobID, error: error, nextAttempt: next,
                                               maxAttempts: Self.maxAttempts)
            return error.countsAsAttempt
        }
    }

    // MARK: Distances

    @discardableResult
    public func runDistances(_ context: StageContext) async throws -> Int {
        var done = 0
        let health = healthAvailable()
        while context.hasTime(clock, reserve: StageContext.jobReserve) {
            let tasks = try await writer.dueDistanceJobs(now: clock.now, limit: 20, healthAvailable: health)
            if tasks.isEmpty { break }
            for task in tasks {
                guard context.hasTime(clock, reserve: StageContext.jobReserve) else { return done }
                let steps = task.mode.isOnFoot ? try await writer.steps(overlapping: task.range) : []
                if let (meters, method) = await distances.distance(for: task, steps: steps) {
                    try await writer.setDistance(legID: task.legID, meters: meters, method: method)
                } else {
                    try await writer.setDistance(legID: task.legID, meters: task.currentDistance,
                                                 method: task.currentMethod)
                }
                done += 1
            }
        }
        return done
    }
}
