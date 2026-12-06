import Foundation

// Data contracts between modules. Everything here is a plain Sendable value, so modules
// exchange data without importing each other ("Wiring rule").

// MARK: - Raw data (what the phone recorded)

public struct RawPoint: Sendable, Hashable, Codable {
    public var id: UUID
    public var time: Date
    public var coordinate: Coordinate
    public var accuracy: Double
    public var speed: Double?
    public var source: RawLocationSource
    public var timeZoneID: String

    public init(id: UUID = UUID(), time: Date, coordinate: Coordinate, accuracy: Double, speed: Double? = nil,
                source: RawLocationSource, timeZoneID: String) {
        self.id = id
        self.time = time
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.speed = speed
        self.source = source
        self.timeZoneID = timeZoneID
    }
}

/// A `CLVisit` as delivered. Open ends (`.distantPast`, `.distantFuture`) are stored as `nil`.
public struct RawVisit: Sendable, Hashable, Codable {
    public var id: UUID
    public var arrival: Date?
    public var departure: Date?
    public var coordinate: Coordinate
    public var accuracy: Double
    public var timeZoneID: String
    public var receivedAt: Date

    public init(id: UUID = UUID(), arrival: Date?, departure: Date?, coordinate: Coordinate, accuracy: Double,
                timeZoneID: String, receivedAt: Date) {
        self.id = id
        self.arrival = arrival
        self.departure = departure
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.timeZoneID = timeZoneID
        self.receivedAt = receivedAt
    }
}

/// One CoreMotion activity. It lasts until the next activity's start.
public struct RawMotion: Sendable, Hashable, Codable {
    public var id: UUID
    public var start: Date
    public var type: MotionType
    public var confidence: Confidence

    public init(id: UUID = UUID(), start: Date, type: MotionType, confidence: Confidence) {
        self.id = id
        self.start = start
        self.type = type
        self.confidence = confidence
    }
}

public struct RawSteps: Sendable, Hashable, Codable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var steps: Int
    public var distance: Double?

    public init(id: UUID = UUID(), start: Date, end: Date, steps: Int, distance: Double?) {
        self.id = id
        self.start = start
        self.end = end
        self.steps = steps
        self.distance = distance
    }
}

public struct RawStatus: Sendable, Hashable, Codable {
    public var id: UUID
    public var time: Date
    public var kind: StatusEventKind

    public init(id: UUID = UUID(), time: Date, kind: StatusEventKind) {
        self.id = id
        self.time = time
        self.kind = kind
    }
}

/// Everything recorded in a time range; the raw-trace export and `PathReplay` use this format.
public struct RawTrace: Sendable, Codable {
    public var points: [RawPoint]
    public var visits: [RawVisit]
    public var motion: [RawMotion]
    public var steps: [RawSteps]
    public var status: [RawStatus]

    public init(points: [RawPoint] = [], visits: [RawVisit] = [], motion: [RawMotion] = [],
                steps: [RawSteps] = [], status: [RawStatus] = []) {
        self.points = points
        self.visits = visits
        self.motion = motion
        self.steps = steps
        self.status = status
    }
}

// MARK: - Timeline builder input and output

/// An existing visit as the builder sees it.
public struct ExistingVisit: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var end: Date?
    public var centre: Coordinate
    public var source: DataSource
    /// Has an edit (including a merge) or at least one tag.
    public var isPinned: Bool

    public init(id: UUID, start: Date, end: Date?, centre: Coordinate, source: DataSource, isPinned: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.centre = centre
        self.source = source
        self.isPinned = isPinned
    }
}

public struct ExistingLeg: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var fromVisitID: UUID?
    public var toVisitID: UUID?
    public var source: DataSource
    public var isPinned: Bool

    public init(id: UUID, start: Date, end: Date, fromVisitID: UUID?, toVisitID: UUID?, source: DataSource,
                isPinned: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.fromVisitID = fromVisitID
        self.toVisitID = toVisitID
        self.source = source
        self.isPinned = isPinned
    }
}

public struct ExistingGap: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var end: Date

    public init(id: UUID, start: Date, end: Date) {
        self.id = id
        self.start = start
        self.end = end
    }
}

public struct TimelineInput: Sendable {
    /// The window to rebuild. Rows of this phone (`native`, unpinned) that start inside it may be replaced.
    public var window: TimeRange
    public var now: Date
    public var points: [RawPoint]
    public var visitEvents: [RawVisit]
    public var motion: [RawMotion]
    public var status: [RawStatus]
    /// Existing rows that overlap the window, of any source.
    public var existingVisits: [ExistingVisit]
    public var existingLegs: [ExistingLeg]
    public var existingGaps: [ExistingGap]
    public var defaultTimeZoneID: String

    public init(window: TimeRange, now: Date, points: [RawPoint] = [], visitEvents: [RawVisit] = [],
                motion: [RawMotion] = [], status: [RawStatus] = [], existingVisits: [ExistingVisit] = [],
                existingLegs: [ExistingLeg] = [], existingGaps: [ExistingGap] = [],
                defaultTimeZoneID: String = TimeZone.current.identifier) {
        self.window = window
        self.now = now
        self.points = points
        self.visitEvents = visitEvents
        self.motion = motion
        self.status = status
        self.existingVisits = existingVisits
        self.existingLegs = existingLegs
        self.existingGaps = existingGaps
        self.defaultTimeZoneID = defaultTimeZoneID
    }
}

public struct VisitDraft: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    /// `nil` while the visit is ongoing.
    public var end: Date?
    public var centre: Coordinate
    public var timeZoneID: String

    public init(id: UUID, start: Date, end: Date?, centre: Coordinate, timeZoneID: String) {
        self.id = id
        self.start = start
        self.end = end
        self.centre = centre
        self.timeZoneID = timeZoneID
    }
}

public struct LegDraft: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var fromVisitID: UUID?
    public var toVisitID: UUID?
    public var mode: TransportMode
    public var confidence: Confidence
    public var path: [Coordinate]
    public var timeZoneID: String

    public init(id: UUID, start: Date, end: Date, fromVisitID: UUID?, toVisitID: UUID?, mode: TransportMode,
                confidence: Confidence, path: [Coordinate], timeZoneID: String) {
        self.id = id
        self.start = start
        self.end = end
        self.fromVisitID = fromVisitID
        self.toVisitID = toVisitID
        self.mode = mode
        self.confidence = confidence
        self.path = path
        self.timeZoneID = timeZoneID
    }
}

public struct GapDraft: Sendable, Hashable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var reason: GapReason

    public init(start: Date, end: Date, reason: GapReason) {
        self.id = StableID.gap(start: start, reason: reason)
        self.start = start
        self.end = end
        self.reason = reason
    }
}

public struct TimelineOutput: Sendable {
    public var visits: [VisitDraft] = []
    public var legs: [LegDraft] = []
    public var gaps: [GapDraft] = []
    public var deleteVisitIDs: Set<UUID> = []
    public var deleteLegIDs: Set<UUID> = []
    public var deleteGapIDs: Set<UUID> = []
    /// Ongoing pinned visits or legs whose end is now known (the one change allowed on a pinned row).
    public var pinnedEnds: [UUID: Date] = [:]

    public init() {}
}

// MARK: - Import

public struct ImportedVisit: Sendable, Hashable {
    public var start: Date
    public var end: Date
    public var centre: Coordinate
    public var googlePlaceID: String?
    public var timeZoneID: String

    public init(start: Date, end: Date, centre: Coordinate, googlePlaceID: String?, timeZoneID: String) {
        self.start = start
        self.end = end
        self.centre = centre
        self.googlePlaceID = googlePlaceID
        self.timeZoneID = timeZoneID
    }

    public var id: UUID { StableID.imported(kind: "visit", start: start, end: end) }
}

public struct ImportedLeg: Sendable, Hashable {
    public var start: Date
    public var end: Date
    public var from: Coordinate
    public var to: Coordinate
    public var mode: TransportMode
    public var distance: Double?
    public var timeZoneID: String

    public init(start: Date, end: Date, from: Coordinate, to: Coordinate, mode: TransportMode, distance: Double?,
                timeZoneID: String) {
        self.start = start
        self.end = end
        self.from = from
        self.to = to
        self.mode = mode
        self.distance = distance
        self.timeZoneID = timeZoneID
    }

    public var id: UUID { StableID.imported(kind: "leg", start: start, end: end) }
}

public struct FrequentPlaceHint: Sendable, Hashable {
    public var googlePlaceID: String
    public var coordinate: Coordinate
    public var kind: PlaceKind

    public init(googlePlaceID: String, coordinate: Coordinate, kind: PlaceKind) {
        self.googlePlaceID = googlePlaceID
        self.coordinate = coordinate
        self.kind = kind
    }
}

// MARK: - Effective timeline (what screens, statistics and notifications read)

public struct PersonInfo: Sendable, Hashable, Identifiable, Codable {
    public var id: UUID
    public var displayName: String

    public init(id: UUID, displayName: String) {
        self.id = id
        self.displayName = displayName
    }
}

public struct CityInfo: Sendable, Hashable, Identifiable, Codable {
    public var id: UUID
    public var key: String
    public var displayName: String
    public var countryCode: String

    public init(id: UUID, key: String, displayName: String, countryCode: String) {
        self.id = id
        self.key = key
        self.displayName = displayName
        self.countryCode = countryCode
    }
}

public struct PlaceInfo: Sendable, Hashable, Identifiable {
    public var id: UUID
    /// The user's name if set, otherwise the business name or address from Apple, otherwise `nil` ("Unnamed place").
    public var name: String?
    public var systemName: String?
    public var userName: String?
    public var kind: PlaceKind
    public var centre: Coordinate
    public var radius: Double
    public var city: CityInfo?
    public var countryCode: String?
    public var poiCategory: String?
    public var googlePlaceID: String?
    /// People who live here ("Mark as <name>'s place").
    public var residents: [PersonInfo]
    /// The geocode job is still pending.
    public var isAwaitingName: Bool

    public init(id: UUID, name: String?, systemName: String?, userName: String?, kind: PlaceKind, centre: Coordinate,
                radius: Double, city: CityInfo?, countryCode: String?, poiCategory: String?, googlePlaceID: String?,
                residents: [PersonInfo], isAwaitingName: Bool) {
        self.id = id
        self.name = name
        self.systemName = systemName
        self.userName = userName
        self.kind = kind
        self.centre = centre
        self.radius = radius
        self.city = city
        self.countryCode = countryCode
        self.poiCategory = poiCategory
        self.googlePlaceID = googlePlaceID
        self.residents = residents
        self.isAwaitingName = isAwaitingName
    }
}

public struct VisitItem: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var start: Date
    public var end: Date?
    public var timeZoneID: String
    public var centre: Coordinate
    public var place: PlaceInfo?
    public var source: DataSource
    public var people: [PersonInfo]
    public var isEdited: Bool

    public init(id: UUID, start: Date, end: Date?, timeZoneID: String, centre: Coordinate, place: PlaceInfo?,
                source: DataSource, people: [PersonInfo], isEdited: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.timeZoneID = timeZoneID
        self.centre = centre
        self.place = place
        self.source = source
        self.people = people
        self.isEdited = isEdited
    }

    public func range(now: Date) -> TimeRange { TimeRange(start: start, end: end ?? max(now, start)) }
    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

public struct LegItem: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var timeZoneID: String
    public var mode: TransportMode
    public var detectedMode: TransportMode
    public var confidence: Confidence
    public var distance: Double?
    public var distanceMethod: DistanceMethod
    public var path: [Coordinate]
    public var source: DataSource
    public var fromVisitID: UUID?
    public var toVisitID: UUID?
    public var isEdited: Bool

    public init(id: UUID, start: Date, end: Date, timeZoneID: String, mode: TransportMode, detectedMode: TransportMode,
                confidence: Confidence, distance: Double?, distanceMethod: DistanceMethod, path: [Coordinate],
                source: DataSource, fromVisitID: UUID?, toVisitID: UUID?, isEdited: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.timeZoneID = timeZoneID
        self.mode = mode
        self.detectedMode = detectedMode
        self.confidence = confidence
        self.distance = distance
        self.distanceMethod = distanceMethod
        self.path = path
        self.source = source
        self.fromVisitID = fromVisitID
        self.toVisitID = toVisitID
        self.isEdited = isEdited
    }

    public var range: TimeRange { TimeRange(start: start, end: end) }
    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

public struct GapItem: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var reason: GapReason

    public init(id: UUID, start: Date, end: Date, reason: GapReason) {
        self.id = id
        self.start = start
        self.end = end
        self.reason = reason
    }
}

public enum TimelineItem: Sendable, Hashable, Identifiable {
    case visit(VisitItem)
    case leg(LegItem)
    case gap(GapItem)

    public var id: UUID {
        switch self {
        case .visit(let v): v.id
        case .leg(let l): l.id
        case .gap(let g): g.id
        }
    }

    public var start: Date {
        switch self {
        case .visit(let v): v.start
        case .leg(let l): l.start
        case .gap(let g): g.start
        }
    }
}

/// What changed in the store, so screens re-query only when it matters.
public struct StoreChange: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case raw, timeline, places, people, edits, jobs, settings, everything
    }

    public var kinds: Set<Kind>
    public var range: TimeRange?

    public init(kinds: Set<Kind>, range: TimeRange? = nil) {
        self.kinds = kinds
        self.range = range
    }
}
