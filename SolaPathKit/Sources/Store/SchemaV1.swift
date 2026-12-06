import Domain
import Foundation
import SwiftData

// The SwiftData schema ("Data model"). Enums are stored as String raw values; coordinates as two Doubles.
// Until the first App Store release, schema changes must be additive (new optional fields or new models),
// so a TestFlight store is never wiped.

public enum SchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            RawLocationSample.self, RawVisitEvent.self, RawMotionActivity.self, RawPedometerInterval.self,
            RawStatusEvent.self,
            Visit.self, Leg.self, Gap.self, Place.self, City.self,
            VisitEdit.self, LegEdit.self, PlaceEdit.self,
            Person.self, VisitPerson.self, PlacePerson.self, PersonContactLink.self,
            GeocodeJob.self, DistanceJob.self, ImportJob.self, NotificationLog.self, WakeLog.self, MetricDay.self,
            PipelineState.self,
        ]
    }
}

public enum SolaPathMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}

// MARK: - Raw data (this phone only, deleted after 365 days)

@Model public final class RawLocationSample {
    #Index<RawLocationSample>([\.time])
    @Attribute(.unique) public var id: UUID
    public var time: Date
    public var latitude: Double
    public var longitude: Double
    public var horizontalAccuracy: Double
    public var speed: Double?
    public var sourceRaw: String
    public var timeZoneID: String

    public init(_ p: RawPoint) {
        id = p.id
        time = p.time
        latitude = p.coordinate.latitude
        longitude = p.coordinate.longitude
        horizontalAccuracy = p.accuracy
        speed = p.speed
        sourceRaw = p.source.rawValue
        timeZoneID = p.timeZoneID
    }

    public var value: RawPoint {
        RawPoint(id: id, time: time, coordinate: Coordinate(latitude: latitude, longitude: longitude),
                 accuracy: horizontalAccuracy, speed: speed, source: RawLocationSource(stored: sourceRaw),
                 timeZoneID: timeZoneID)
    }
}

@Model public final class RawVisitEvent {
    #Index<RawVisitEvent>([\.receivedAt])
    @Attribute(.unique) public var id: UUID
    public var arrival: Date?
    public var departure: Date?
    public var latitude: Double
    public var longitude: Double
    public var horizontalAccuracy: Double
    public var timeZoneID: String
    public var receivedAt: Date

    public init(_ v: RawVisit) {
        id = v.id
        arrival = v.arrival
        departure = v.departure
        latitude = v.coordinate.latitude
        longitude = v.coordinate.longitude
        horizontalAccuracy = v.accuracy
        timeZoneID = v.timeZoneID
        receivedAt = v.receivedAt
    }

    public var value: RawVisit {
        RawVisit(id: id, arrival: arrival, departure: departure,
                 coordinate: Coordinate(latitude: latitude, longitude: longitude), accuracy: horizontalAccuracy,
                 timeZoneID: timeZoneID, receivedAt: receivedAt)
    }
}

@Model public final class RawMotionActivity {
    #Index<RawMotionActivity>([\.start])
    @Attribute(.unique) public var id: UUID
    public var start: Date
    public var typeRaw: String
    public var confidenceRaw: String

    public init(_ m: RawMotion) {
        id = m.id
        start = m.start
        typeRaw = m.type.rawValue
        confidenceRaw = m.confidence.rawValue
    }

    public var value: RawMotion {
        RawMotion(id: id, start: start, type: MotionType(stored: typeRaw), confidence: Confidence(stored: confidenceRaw))
    }
}

@Model public final class RawPedometerInterval {
    #Index<RawPedometerInterval>([\.start])
    @Attribute(.unique) public var id: UUID
    public var start: Date
    public var end: Date
    public var steps: Int
    public var distanceMeters: Double?

    public init(_ s: RawSteps) {
        id = s.id
        start = s.start
        end = s.end
        steps = s.steps
        distanceMeters = s.distance
    }

    public var value: RawSteps { RawSteps(id: id, start: start, end: end, steps: steps, distance: distanceMeters) }
}

@Model public final class RawStatusEvent {
    #Index<RawStatusEvent>([\.time])
    @Attribute(.unique) public var id: UUID
    public var time: Date
    public var kindRaw: String

    public init(_ s: RawStatus) {
        id = s.id
        time = s.time
        kindRaw = s.kind.rawValue
    }

    public var value: RawStatus { RawStatus(id: id, time: time, kind: StatusEventKind(stored: kindRaw)) }
}

// MARK: - Computed data

@Model public final class Visit {
    #Index<Visit>([\.startUTC], [\.placeID])
    @Attribute(.unique) public var id: UUID
    public var startUTC: Date
    /// `nil` while ongoing.
    public var endUTC: Date?
    public var timeZoneID: String
    public var latitude: Double
    public var longitude: Double
    public var placeID: UUID?
    public var googlePlaceID: String?
    public var sourceRaw: String
    public var algorithmVersion: Int
    public var modifiedAt: Date

    public init(id: UUID, startUTC: Date, endUTC: Date?, timeZoneID: String, centre: Coordinate, placeID: UUID? = nil,
                googlePlaceID: String? = nil, source: DataSource, algorithmVersion: Int, modifiedAt: Date) {
        self.id = id
        self.startUTC = startUTC
        self.endUTC = endUTC
        self.timeZoneID = timeZoneID
        self.latitude = centre.latitude
        self.longitude = centre.longitude
        self.placeID = placeID
        self.googlePlaceID = googlePlaceID
        self.sourceRaw = source.rawValue
        self.algorithmVersion = algorithmVersion
        self.modifiedAt = modifiedAt
    }

    public var centre: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
    public var source: DataSource { DataSource(stored: sourceRaw) }
}

@Model public final class Leg {
    #Index<Leg>([\.startUTC])
    @Attribute(.unique) public var id: UUID
    public var startUTC: Date
    public var endUTC: Date
    public var timeZoneID: String
    public var fromVisitID: UUID?
    public var toVisitID: UUID?
    public var modeRaw: String
    public var modeConfidenceRaw: String
    public var distanceMeters: Double?
    public var distanceMethodRaw: String
    /// Encoded polyline, precision 1e-5, at most 500 points.
    public var path: Data
    public var sourceRaw: String
    public var algorithmVersion: Int
    public var modifiedAt: Date

    public init(id: UUID, startUTC: Date, endUTC: Date, timeZoneID: String, fromVisitID: UUID?, toVisitID: UUID?,
                mode: TransportMode, confidence: Confidence, distanceMeters: Double?, distanceMethod: DistanceMethod,
                path: [Coordinate], source: DataSource, algorithmVersion: Int, modifiedAt: Date) {
        self.id = id
        self.startUTC = startUTC
        self.endUTC = endUTC
        self.timeZoneID = timeZoneID
        self.fromVisitID = fromVisitID
        self.toVisitID = toVisitID
        self.modeRaw = mode.rawValue
        self.modeConfidenceRaw = confidence.rawValue
        self.distanceMeters = distanceMeters
        self.distanceMethodRaw = distanceMethod.rawValue
        self.path = Polyline.encode(path)
        self.sourceRaw = source.rawValue
        self.algorithmVersion = algorithmVersion
        self.modifiedAt = modifiedAt
    }

    public var mode: TransportMode { TransportMode(stored: modeRaw) }
    public var source: DataSource { DataSource(stored: sourceRaw) }
    public var pathCoordinates: [Coordinate] { Polyline.decode(path) }
}

@Model public final class Gap {
    #Index<Gap>([\.startUTC])
    @Attribute(.unique) public var id: UUID
    public var startUTC: Date
    public var endUTC: Date
    public var reasonRaw: String
    public var algorithmVersion: Int
    public var modifiedAt: Date

    public init(_ g: GapDraft, algorithmVersion: Int, modifiedAt: Date) {
        id = g.id
        startUTC = g.start
        endUTC = g.end
        reasonRaw = g.reason.rawValue
        self.algorithmVersion = algorithmVersion
        self.modifiedAt = modifiedAt
    }
}

@Model public final class Place {
    #Index<Place>([\.googlePlaceID])
    @Attribute(.unique) public var id: UUID
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double
    public var systemName: String?
    public var poiCategory: String?
    public var mapItemIdentifier: String?
    public var cityID: UUID?
    public var countryCode: String?
    public var googlePlaceID: String?
    public var modifiedAt: Date

    public init(id: UUID = UUID(), centre: Coordinate, radiusMeters: Double, googlePlaceID: String?, modifiedAt: Date) {
        self.id = id
        self.latitude = centre.latitude
        self.longitude = centre.longitude
        self.radiusMeters = radiusMeters
        self.googlePlaceID = googlePlaceID
        self.modifiedAt = modifiedAt
    }

    public var centre: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
}

@Model public final class City {
    @Attribute(.unique) public var key: String
    public var id: UUID
    public var displayName: String
    public var countryCode: String
    public var latitude: Double
    public var longitude: Double
    public var modifiedAt: Date

    public init(id: UUID = UUID(), key: String, displayName: String, countryCode: String, centre: Coordinate,
                modifiedAt: Date) {
        self.id = id
        self.key = key
        self.displayName = displayName
        self.countryCode = countryCode
        self.latitude = centre.latitude
        self.longitude = centre.longitude
        self.modifiedAt = modifiedAt
    }

    public var info: CityInfo { CityInfo(id: id, key: key, displayName: displayName, countryCode: countryCode) }
}

// MARK: - Edits (id == the target's id; edits always win)

@Model public final class VisitEdit {
    @Attribute(.unique) public var id: UUID
    public var startUTC: Date?
    public var endUTC: Date?
    public var placeID: UUID?
    public var mergedIntoVisitID: UUID?
    /// Kept for v1.1 delete; nothing in v1 sets it.
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(id: UUID, modifiedAt: Date) {
        self.id = id
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

@Model public final class LegEdit {
    @Attribute(.unique) public var id: UUID
    public var modeRaw: String?
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(id: UUID, modifiedAt: Date) {
        self.id = id
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

@Model public final class PlaceEdit {
    @Attribute(.unique) public var id: UUID
    public var name: String?
    public var kindRaw: String?
    public var mergedIntoPlaceID: UUID?
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(id: UUID, modifiedAt: Date) {
        self.id = id
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

// MARK: - People

@Model public final class Person {
    @Attribute(.unique) public var id: UUID
    public var displayName: String
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(id: UUID = UUID(), displayName: String, modifiedAt: Date) {
        self.id = id
        self.displayName = displayName
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

@Model public final class VisitPerson {
    #Index<VisitPerson>([\.visitID], [\.personID])
    @Attribute(.unique) public var id: UUID
    public var visitID: UUID
    public var personID: UUID
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(visitID: UUID, personID: UUID, modifiedAt: Date) {
        self.id = StableID.visitPerson(visit: visitID, person: personID)
        self.visitID = visitID
        self.personID = personID
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

@Model public final class PlacePerson {
    #Index<PlacePerson>([\.placeID])
    @Attribute(.unique) public var id: UUID
    public var placeID: UUID
    public var personID: UUID
    public var isRemoved: Bool
    public var modifiedAt: Date

    public init(placeID: UUID, personID: UUID, modifiedAt: Date) {
        self.id = StableID.placePerson(place: placeID, person: personID)
        self.placeID = placeID
        self.personID = personID
        self.isRemoved = false
        self.modifiedAt = modifiedAt
    }
}

@Model public final class PersonContactLink {
    @Attribute(.unique) public var personID: UUID
    public var contactIdentifier: String

    public init(personID: UUID, contactIdentifier: String) {
        self.personID = personID
        self.contactIdentifier = contactIdentifier
    }
}

// MARK: - Local working data

@Model public final class GeocodeJob {
    @Attribute(.unique) public var id: UUID
    public var placeID: UUID
    /// 0 for native places, 1 for imported ones.
    public var priority: Int
    public var createdAt: Date
    public var attempts: Int
    public var nextAttemptAt: Date
    public var stateRaw: String
    public var lastError: String?
    /// The start of the visit that created the place: places are named newest history first.
    public var sortTime: Date?

    public init(placeID: UUID, priority: Int, createdAt: Date, sortTime: Date? = nil) {
        self.id = UUID()
        self.placeID = placeID
        self.priority = priority
        self.sortTime = sortTime
        self.createdAt = createdAt
        self.attempts = 0
        self.nextAttemptAt = createdAt
        self.stateRaw = JobState.pending.rawValue
    }
}

@Model public final class DistanceJob {
    @Attribute(.unique) public var legID: UUID
    public var id: UUID
    public var needsHealth: Bool
    public var createdAt: Date
    public var attempts: Int
    public var nextAttemptAt: Date
    public var stateRaw: String
    public var lastError: String?

    public init(legID: UUID, needsHealth: Bool, createdAt: Date) {
        self.id = UUID()
        self.legID = legID
        self.needsHealth = needsHealth
        self.createdAt = createdAt
        self.attempts = 0
        self.nextAttemptAt = createdAt
        self.stateRaw = JobState.pending.rawValue
    }
}

@Model public final class ImportJob {
    @Attribute(.unique) public var id: UUID
    public var fileName: String
    public var fileSize: Int
    public var startedAt: Date
    public var finishedAt: Date?
    public var visitsCreated: Int
    public var legsCreated: Int
    public var skippedRecent: Int
    public var skippedInvalid: Int
    public var result: String?

    public init(fileName: String, fileSize: Int, startedAt: Date) {
        self.id = UUID()
        self.fileName = fileName
        self.fileSize = fileSize
        self.startedAt = startedAt
        self.visitsCreated = 0
        self.legsCreated = 0
        self.skippedRecent = 0
        self.skippedInvalid = 0
    }
}

@Model public final class NotificationLog {
    @Attribute(.unique) public var subjectKey: String
    public var id: UUID
    public var kindRaw: String
    public var sentAt: Date

    public init(kind: NotificationKind, subjectKey: String, sentAt: Date) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.subjectKey = subjectKey
        self.sentAt = sentAt
    }
}

@Model public final class WakeLog {
    #Index<WakeLog>([\.time])
    @Attribute(.unique) public var id: UUID
    public var time: Date
    public var reason: String
    public var durationMs: Int
    public var result: String

    public init(time: Date, reason: String, durationMs: Int, result: String) {
        self.id = UUID()
        self.time = time
        self.reason = reason
        self.durationMs = durationMs
        self.result = result
    }
}

@Model public final class MetricDay {
    @Attribute(.unique) public var id: UUID
    public var day: Date
    public var payload: Data

    public init(day: Date, payload: Data) {
        self.id = UUID()
        self.day = day
        self.payload = payload
    }
}

@Model public final class PipelineState {
    @Attribute(.unique) public var key: String
    public var dateValue: Date?
    public var intValue: Int?

    public init(key: String) {
        self.key = key
    }
}

/// Keys of `PipelineState`.
public enum StateKey: String, Sendable {
    /// CoreMotion history is copied up to here.
    case motionCopiedUntil
    /// The first raw event this phone recorded. The timeline builder never reaches before it.
    case rawCoverageStart
    /// The earliest raw row time inserted since the last timeline pass (late motion copies, the drained buffer).
    case pendingRawStart
    case lastTimelinePass
    case lastRetentionRun
    /// Raw data before this was deleted by retention; no window starts earlier (round 3, M4).
    case rawRetainedFrom
    case lastWake
}
