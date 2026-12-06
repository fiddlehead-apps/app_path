import Domain
import Foundation
import Observation
import Stats
import Store

/// Controls the app target hands to the screens. They are closures so this module doesn't import Capture
/// or Pipeline ("Wiring rule").
public struct CaptureControls: Sendable {
    public var config: @Sendable () -> CaptureConfig
    public var setPaused: @MainActor @Sendable (Bool) -> Void
    public var setPolicy: @MainActor @Sendable (TripSamplingPolicy) -> Void

    public init(config: @escaping @Sendable () -> CaptureConfig, setPaused: @escaping @MainActor @Sendable (Bool) -> Void,
                setPolicy: @escaping @MainActor @Sendable (TripSamplingPolicy) -> Void) {
        self.config = config
        self.setPaused = setPaused
        self.setPolicy = setPolicy
    }
}

public struct DiagnosticsActions: Sendable {
    public var wakes: @Sendable () async -> [WakeEntry]
    public var jobErrors: @Sendable () async -> [String]
    public var importHistory: @Sendable () async -> [String]
    public var retryFailedJobs: @Sendable () async throws -> Void
    public var rawTrace: @Sendable (TimeRange) async throws -> Data
    public var rebuild: @Sendable (TimeRange) async throws -> Void
    public var geocoderProbe: @Sendable (TimeRange) async -> String

    public init(wakes: @escaping @Sendable () async -> [WakeEntry], jobErrors: @escaping @Sendable () async -> [String],
                importHistory: @escaping @Sendable () async -> [String],
                retryFailedJobs: @escaping @Sendable () async throws -> Void,
                rawTrace: @escaping @Sendable (TimeRange) async throws -> Data,
                rebuild: @escaping @Sendable (TimeRange) async throws -> Void,
                geocoderProbe: @escaping @Sendable (TimeRange) async -> String) {
        self.wakes = wakes
        self.jobErrors = jobErrors
        self.importHistory = importHistory
        self.retryFailedJobs = retryFailedJobs
        self.rawTrace = rawTrace
        self.rebuild = rebuild
        self.geocoderProbe = geocoderProbe
    }
}

/// Everything the screens need, created by `AppEnvironment` in the app target.
@MainActor @Observable
public final class AppModel {
    public let reader: StoreReader
    public let writer: StoreWriter
    public let stats: StatsQueries
    @ObservationIgnored public let pipeline: any PipelineTriggering
    @ObservationIgnored public let importer: any ImportControlling
    @ObservationIgnored public let permissions: any PermissionRequesting
    @ObservationIgnored public let status: any StatusProviding
    @ObservationIgnored public let diagnostics: DiagnosticsActions
    @ObservationIgnored public let capture: CaptureControls
    @ObservationIgnored public let settings: AppSettings
    /// Debug and TestFlight builds show Diagnostics.
    public var isTestBuild: Bool

    /// Increments on every store change; screens re-query when it changes.
    public private(set) var changeTick = 0
    public var onboardingCompleted: Bool
    /// Set when the weekly recap notification is tapped.
    public var openRecapWeek: Date?
    public var selectedTab: Tab = .timeline

    public enum Tab: Hashable { case timeline, places, stats, settings }

    public init(reader: StoreReader, writer: StoreWriter, pipeline: any PipelineTriggering,
                importer: any ImportControlling, permissions: any PermissionRequesting, status: any StatusProviding,
                diagnostics: DiagnosticsActions, capture: CaptureControls, settings: AppSettings, isTestBuild: Bool) {
        self.reader = reader
        self.writer = writer
        self.stats = StatsQueries(reader: reader)
        self.pipeline = pipeline
        self.importer = importer
        self.permissions = permissions
        self.status = status
        self.diagnostics = diagnostics
        self.capture = capture
        self.settings = settings
        self.isTestBuild = isTestBuild
        self.onboardingCompleted = settings.onboardingCompleted
        let stream = writer.changes.subscribe()
        Task { [weak self] in
            for await _ in stream { self?.changeTick += 1 }
        }
    }

    public func completeOnboarding() {
        settings.onboardingCompleted = true
        onboardingCompleted = true
        Task { await pipeline.requestRun(reason: .settingsChanged) }
    }

    public func refresh() async {
        await pipeline.requestRun(reason: .userRefresh)
    }

    public func showRecap(weekStart: Date) {
        openRecapWeek = weekStart
        selectedTab = .stats
    }
}
