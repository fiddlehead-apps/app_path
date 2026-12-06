import Domain
import Foundation
import SwiftData

// Writes and reads that the Enrichment module needs: place matching, geocode and distance jobs.

public struct VisitNeedingPlace: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var centre: Coordinate
    public var source: DataSource
    public var googlePlaceID: String?
}

public struct PlaceCandidate: Sendable, Hashable {
    public var id: UUID
    public var centre: Coordinate
    public var radius: Double
    public var googlePlaceID: String?
    /// The place this one was merged into, if any.
    public var mergedInto: UUID?

    public init(id: UUID, centre: Coordinate, radius: Double, googlePlaceID: String?, mergedInto: UUID?) {
        self.id = id
        self.centre = centre
        self.radius = radius
        self.googlePlaceID = googlePlaceID
        self.mergedInto = mergedInto
    }
}

public struct GeocodeTask: Sendable, Hashable {
    public var jobID: UUID
    public var placeID: UUID
    public var centre: Coordinate
    public var attempts: Int
}

public struct DistanceTask: Sendable, Hashable {
    public var legID: UUID
    public var range: TimeRange
    public var mode: TransportMode
    public var path: [Coordinate]
    public var source: DataSource
    public var attempts: Int
    public var needsHealth: Bool
    public var currentDistance: Double?
    public var currentMethod: DistanceMethod

    public init(legID: UUID, range: TimeRange, mode: TransportMode, path: [Coordinate], source: DataSource,
                attempts: Int, needsHealth: Bool, currentDistance: Double?, currentMethod: DistanceMethod) {
        self.legID = legID
        self.range = range
        self.mode = mode
        self.path = path
        self.source = source
        self.attempts = attempts
        self.needsHealth = needsHealth
        self.currentDistance = currentDistance
        self.currentMethod = currentMethod
    }
}

public struct PlaceGeocodeUpdate: Sendable {
    public var address: String?
    public var countryCode: String?
    public var city: CityInfo?
    public var poi: POIResult?

    public init(address: String?, countryCode: String?, city: CityInfo?, poi: POIResult?) {
        self.address = address
        self.countryCode = countryCode
        self.city = city
        self.poi = poi
    }
}

extension StoreWriter {
    // MARK: Place matching

    /// Visits without a place that aren't merged away, newest first.
    public func visitsNeedingPlace(limit: Int = 500) throws -> [VisitNeedingPlace] {
        var d = FetchDescriptor<Visit>(predicate: #Predicate { $0.placeID == nil },
                                       sortBy: [SortDescriptor(\.startUTC, order: .reverse)])
        d.fetchLimit = limit
        let visits = try context.fetch(d)
        let ids = visits.map(\.id)
        let merged = Set(try context.fetch(FetchDescriptor<VisitEdit>(
            predicate: #Predicate { ids.contains($0.id) && $0.mergedIntoVisitID != nil })).map(\.id))
        return visits.filter { !merged.contains($0.id) }.map {
            VisitNeedingPlace(id: $0.id, start: $0.startUTC, centre: $0.centre, source: $0.source,
                              googlePlaceID: $0.googlePlaceID)
        }
    }

    public func placeCandidates() throws -> [PlaceCandidate] {
        let edits = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<PlaceEdit>()).map { ($0.id, $0) })
        return try context.fetch(FetchDescriptor<Place>()).compactMap { p in
            if edits[p.id]?.isRemoved == true { return nil }
            return PlaceCandidate(id: p.id, centre: p.centre, radius: p.radiusMeters, googlePlaceID: p.googlePlaceID,
                                  mergedInto: edits[p.id]?.mergedIntoPlaceID)
        }
    }

    public func assignPlaces(_ assignments: [UUID: UUID]) throws {
        guard !assignments.isEmpty else { return }
        let ids = Array(assignments.keys)
        for v in try context.fetch(FetchDescriptor<Visit>(predicate: #Predicate { ids.contains($0.id) })) {
            v.placeID = assignments[v.id]
            v.modifiedAt = clock.now
        }
        try save([.places, .timeline])
    }

    /// Creates a place with a geocode job. Native places are named before imported ones.
    public func createPlace(centre: Coordinate, radius: Double, googlePlaceID: String?, source: DataSource,
                            visitTime: Date? = nil) throws -> UUID {
        let place = Place(centre: centre, radiusMeters: radius, googlePlaceID: googlePlaceID, modifiedAt: clock.now)
        context.insert(place)
        context.insert(GeocodeJob(placeID: place.id, priority: source == .native ? 0 : 1, createdAt: clock.now,
                                  sortTime: visitTime ?? clock.now))
        return place.id
    }

    public func savePlaces() throws { try save([.places, .jobs]) }

    // MARK: Geocode jobs

    /// Due jobs: native before imported, newest first within each group.
    public func dueGeocodeJobs(now: Date, limit: Int) throws -> [GeocodeTask] {
        let pending = JobState.pending.rawValue
        var d = FetchDescriptor<GeocodeJob>(
            predicate: #Predicate { $0.stateRaw == pending && $0.nextAttemptAt <= now },
            sortBy: [SortDescriptor(\.priority), SortDescriptor(\.sortTime, order: .reverse),
                     SortDescriptor(\.createdAt, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d).compactMap { job in
            guard let p = try place(job.placeID) else {
                context.delete(job)
                return nil
            }
            return GeocodeTask(jobID: job.id, placeID: job.placeID, centre: p.centre, attempts: job.attempts)
        }
    }

    public func city(forKey key: String) throws -> CityInfo? {
        var d = FetchDescriptor<City>(predicate: #Predicate { $0.key == key })
        d.fetchLimit = 1
        return try context.fetch(d).first?.info
    }

    public func createCity(key: String, displayName: String, countryCode: String, centre: Coordinate) throws -> CityInfo {
        if let existing = try city(forKey: key) { return existing }
        let city = City(key: key, displayName: displayName, countryCode: countryCode, centre: centre,
                        modifiedAt: clock.now)
        context.insert(city)
        try context.save()
        return city.info
    }

    public func completeGeocode(jobID: UUID, placeID: UUID, update: PlaceGeocodeUpdate?) throws {
        if let job = try geocodeJob(jobID) {
            job.stateRaw = (update == nil ? JobState.noResult : JobState.done).rawValue
            job.lastError = nil
        }
        if let update, let p = try place(placeID) {
            p.systemName = update.poi?.name ?? update.address
            p.poiCategory = update.poi?.category
            p.mapItemIdentifier = update.poi?.identifier
            p.countryCode = update.countryCode ?? update.city?.countryCode
            p.cityID = update.city?.id
            p.modifiedAt = clock.now
        }
        try save([.places, .jobs])
    }

    /// Records a failed attempt. Network and throttle errors don't count as attempts (fix for B3).
    public func rescheduleGeocode(jobID: UUID, error: GeocodeError, nextAttempt: Date, maxAttempts: Int) throws {
        guard let job = try geocodeJob(jobID) else { return }
        if error.countsAsAttempt { job.attempts += 1 }
        job.lastError = "\(error)"
        job.nextAttemptAt = nextAttempt
        if job.attempts >= maxAttempts { job.stateRaw = JobState.failedPermanently.rawValue }
        try save([.jobs])
    }

    func geocodeJob(_ id: UUID) throws -> GeocodeJob? {
        var d = FetchDescriptor<GeocodeJob>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    /// Diagnostics: give failed jobs another chance.
    public func retryFailedJobs() throws {
        let failed = JobState.failedPermanently.rawValue
        for job in try context.fetch(FetchDescriptor<GeocodeJob>(predicate: #Predicate { $0.stateRaw == failed })) {
            job.stateRaw = JobState.pending.rawValue
            job.attempts = 0
            job.nextAttemptAt = clock.now
        }
        for job in try context.fetch(FetchDescriptor<DistanceJob>(predicate: #Predicate { $0.stateRaw == failed })) {
            job.stateRaw = JobState.pending.rawValue
            job.attempts = 0
            job.nextAttemptAt = clock.now
        }
        try save([.jobs])
    }

    // MARK: Distance jobs

    public func dueDistanceJobs(now: Date, limit: Int, healthAvailable: Bool) throws -> [DistanceTask] {
        let pending = JobState.pending.rawValue
        var d = FetchDescriptor<DistanceJob>(
            predicate: #Predicate { $0.stateRaw == pending && $0.nextAttemptAt <= now },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d).compactMap { job in
            if job.needsHealth && !healthAvailable { return nil }
            guard let leg = try leg(job.legID) else {
                context.delete(job)
                return nil
            }
            return DistanceTask(legID: leg.id, range: TimeRange(start: leg.startUTC, end: leg.endUTC),
                                mode: try effectiveMode(of: leg), path: leg.pathCoordinates, source: leg.source,
                                attempts: job.attempts, needsHealth: job.needsHealth,
                                currentDistance: leg.distanceMeters,
                                currentMethod: DistanceMethod(stored: leg.distanceMethodRaw))
        }
    }

    public func setDistance(legID: UUID, meters: Double?, method: DistanceMethod) throws {
        if let leg = try leg(legID) {
            leg.distanceMeters = meters
            leg.distanceMethodRaw = method.rawValue
            leg.modifiedAt = clock.now
        }
        if let job = try distanceJob(legID) {
            job.stateRaw = JobState.done.rawValue
        }
        try save([.timeline, .jobs])
    }

    public func pendingJobCounts() throws -> (geocode: Int, distance: Int) {
        let pending = JobState.pending.rawValue
        let g = try context.fetchCount(FetchDescriptor<GeocodeJob>(predicate: #Predicate { $0.stateRaw == pending }))
        let d = try context.fetchCount(FetchDescriptor<DistanceJob>(predicate: #Predicate { $0.stateRaw == pending }))
        return (g, d)
    }

    /// True while any imported place is still waiting for its name ("New city" notifications wait for this).
    public func hasPendingImportedGeocodes() throws -> Bool {
        let pending = JobState.pending.rawValue
        var d = FetchDescriptor<GeocodeJob>(predicate: #Predicate { $0.stateRaw == pending && $0.priority == 1 })
        d.fetchLimit = 1
        return try context.fetchCount(d) > 0
    }

    public func jobErrors(limit: Int = 50) throws -> [String] {
        var d = FetchDescriptor<GeocodeJob>(predicate: #Predicate { $0.lastError != nil },
                                            sortBy: [SortDescriptor(\.nextAttemptAt, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d).map { "\($0.stateRaw) · \($0.attempts) · \($0.lastError ?? "")" }
    }
}
