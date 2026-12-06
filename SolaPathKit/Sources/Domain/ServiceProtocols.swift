import Foundation

// Service protocols that let modules reach each other without importing each other.
// AppEnvironment (app target) creates the concrete types and injects them ("Wiring rule").

public enum RunReason: String, Sendable, Codable {
    case locationEvent, appOpened, userRefresh, backgroundRefresh, processing, importFinished
    case protectedDataAvailable, settingsChanged, diagnostics

    /// Processing passes may run past the 10-second wake budget and include retention.
    public var isProcessing: Bool { self == .processing }
}

public protocol PipelineTriggering: Sendable {
    /// Asks for a pipeline pass. A request during a pass causes exactly one follow-up pass.
    func requestRun(reason: RunReason) async
}

/// Passed to every stage of one pass.
public struct StageContext: Sendable {
    public var reason: RunReason
    public var now: Date
    /// All stages in a wake pass share one deadline. `nil` for processing passes.
    public var deadline: Date?

    public init(reason: RunReason, now: Date, deadline: Date?) {
        self.reason = reason
        self.now = now
        self.deadline = deadline
    }

    public var isProcessing: Bool { reason.isProcessing }

    public func hasTime(_ clock: any TimeSource = SystemTime(), reserve: TimeInterval = 0) -> Bool {
        guard let deadline else { return !Task.isCancelled }
        return clock.now.addingTimeInterval(reserve) < deadline && !Task.isCancelled
    }

    /// Job queues start no new job with less than this left, so later stages (notifications) still run.
    public static let jobReserve: TimeInterval = 2
}

public protocol PipelineStage: Sendable {
    var name: String { get }
    func run(_ context: StageContext) async throws
}

// MARK: - Import

public struct ImportProgress: Sendable, Hashable {
    public var fraction: Double
    public var visits: Int
    public var legs: Int

    public init(fraction: Double, visits: Int, legs: Int) {
        self.fraction = fraction
        self.visits = visits
        self.legs = legs
    }
}

public struct ImportReport: Sendable, Hashable, Codable {
    public var fileName: String
    public var elementsRead: Int
    public var visitsCreated: Int
    public var legsCreated: Int
    public var skippedRecent: Int
    public var skippedInvalid: Int
    public var homeSuggestion: Coordinate?
    public var workSuggestion: Coordinate?

    public init(fileName: String, elementsRead: Int = 0, visitsCreated: Int = 0, legsCreated: Int = 0,
                skippedRecent: Int = 0, skippedInvalid: Int = 0, homeSuggestion: Coordinate? = nil,
                workSuggestion: Coordinate? = nil) {
        self.fileName = fileName
        self.elementsRead = elementsRead
        self.visitsCreated = visitsCreated
        self.legsCreated = legsCreated
        self.skippedRecent = skippedRecent
        self.skippedInvalid = skippedInvalid
        self.homeSuggestion = homeSuggestion
        self.workSuggestion = workSuggestion
    }
}

public enum ImportError: Error, Sendable, Hashable {
    /// A zip archive; the user unzips it in Files first.
    case isArchive
    /// Legacy Takeout folders, `Records.json`, or anything without `semanticSegments`.
    case unsupportedStructure
    case unreadable(String)
}

public protocol ImportControlling: Sendable {
    func importFile(at url: URL, progress: @escaping @Sendable (ImportProgress) -> Void) async throws(ImportError)
        -> ImportReport
}

// MARK: - Permissions

public enum PermissionKind: String, Sendable, CaseIterable {
    case locationWhenInUse, locationAlways, motion, health, notifications
}

public enum PermissionState: String, Sendable {
    case notDetermined, granted, denied
    /// Location granted with approximate accuracy only, or "While Using" when "Always" was asked for.
    case limited
}

@MainActor
public protocol PermissionRequesting: AnyObject {
    func state(of kind: PermissionKind) async -> PermissionState
    func request(_ kind: PermissionKind) async -> PermissionState
}

// MARK: - Status and diagnostics

public struct RecordingStatus: Sendable, Hashable {
    public var isRecording: Bool
    public var isPaused: Bool
    public var problems: [String]
    public var lastWake: Date?
    public var lastPass: Date?
    public var pendingGeocodes: Int
    public var pendingDistances: Int
    public var samplingPolicy: TripSamplingPolicy

    public init(isRecording: Bool, isPaused: Bool, problems: [String], lastWake: Date?, lastPass: Date?,
                pendingGeocodes: Int, pendingDistances: Int, samplingPolicy: TripSamplingPolicy) {
        self.isRecording = isRecording
        self.isPaused = isPaused
        self.problems = problems
        self.lastWake = lastWake
        self.lastPass = lastPass
        self.pendingGeocodes = pendingGeocodes
        self.pendingDistances = pendingDistances
        self.samplingPolicy = samplingPolicy
    }
}

public struct WakeEntry: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var time: Date
    public var reason: String
    public var durationMs: Int
    public var result: String

    public init(id: UUID, time: Date, reason: String, durationMs: Int, result: String) {
        self.id = id
        self.time = time
        self.reason = reason
        self.durationMs = durationMs
        self.result = result
    }
}

public protocol StatusProviding: Sendable {
    func status() async -> RecordingStatus
}

/// Signals whether files with `completeUntilFirstUserAuthentication` protection are readable.
public protocol ProtectedDataSignal: Sendable {
    var isAvailable: Bool { get }
}

public struct AlwaysAvailable: ProtectedDataSignal {
    public init() {}
    public var isAvailable: Bool { true }
}
