import Foundation

/// Enums are stored as their `String` raw values. Unknown stored values read as `.unknown`
/// where the enum has it, so a newer build's data never crashes an older one.
public protocol StoredEnum: RawRepresentable, CaseIterable, Sendable, Hashable, Codable where RawValue == String {
    static var fallback: Self { get }
}

extension StoredEnum {
    public init(stored raw: String?) {
        self = raw.flatMap(Self.init(rawValue:)) ?? Self.fallback
    }
}

public enum TransportMode: String, StoredEnum {
    case walk, run, cycle, automotive, flight, train, bus, tram, subway, ferry, other, unknown
    public static let fallback = TransportMode.unknown

    /// Modes the user can choose when relabelling a leg.
    public static let userChoices: [TransportMode] = [
        .walk, .run, .cycle, .automotive, .train, .bus, .tram, .subway, .ferry, .flight, .other,
    ]

    /// Modes the phone detects on its own.
    public var isDetectable: Bool {
        switch self {
        case .walk, .run, .cycle, .automotive, .flight, .unknown: true
        default: false
        }
    }

    /// Modes whose distance comes from HealthKit or the pedometer.
    public var isOnFoot: Bool { self == .walk || self == .run }
}

public enum MotionType: String, StoredEnum {
    case stationary, walking, running, cycling, automotive, unknown
    public static let fallback = MotionType.unknown

    public var transportMode: TransportMode? {
        switch self {
        case .walking: .walk
        case .running: .run
        case .cycling: .cycle
        case .automotive: .automotive
        case .stationary, .unknown: nil
        }
    }
}

public enum Confidence: String, StoredEnum, Comparable {
    case low, medium, high
    public static let fallback = Confidence.low

    private var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        }
    }

    public static func < (a: Confidence, b: Confidence) -> Bool { a.rank < b.rank }
}

public enum DataSource: String, StoredEnum {
    case native, imported
    // An unreadable source is treated as imported, so the timeline builder never deletes it.
    public static let fallback = DataSource.imported
}

public enum GapReason: String, StoredEnum {
    case noData, locationMissing, permissionRevoked, recordingPaused
    public static let fallback = GapReason.noData
}

public enum DistanceMethod: String, StoredEnum {
    case health, pedometer, pathLength, greatCircle, google, none
    public static let fallback = DistanceMethod.none
}

public enum PlaceKind: String, StoredEnum {
    case home, work, other
    public static let fallback = PlaceKind.other
}

public enum RawLocationSource: String, StoredEnum {
    case visitArrival, visitDeparture, significantChange, gps
    public static let fallback = RawLocationSource.significantChange
}

public enum StatusEventKind: String, StoredEnum {
    case recordingPaused, recordingResumed, permissionRevoked, permissionRestored
    public static let fallback = StatusEventKind.recordingResumed
}

public enum JobState: String, StoredEnum {
    case pending, done, noResult, failedPermanently
    public static let fallback = JobState.pending
}

public enum TripSamplingPolicy: String, StoredEnum {
    case none, driving
    public static let fallback = TripSamplingPolicy.none
}

public enum NotificationKind: String, StoredEnum {
    case city, friend, weeklyRecap
    public static let fallback = NotificationKind.city
}

public enum HealthDistanceKind: String, Sendable {
    case walkingRunning, cycling
}
