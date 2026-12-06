import Domain
import Enrichment
import Foundation
import Notifications
import Stats
import Store
import Timeline

/// Rebuilds the live window ("Timeline builder") and writes the result.
public struct TimelineStage: PipelineStage {
    public let name = "timeline"
    let writer: StoreWriter
    let builder: TimelineBuilder

    public init(writer: StoreWriter, builder: TimelineBuilder = TimelineBuilder()) {
        self.writer = writer
        self.builder = builder
    }

    public func run(_ context: StageContext) async throws {
        guard let window = try await writer.timelineWindow(now: context.now) else { return }
        try await rebuild(window, now: context.now)
    }

    /// Diagnostics range rebuild: the same builder over older windows, 48 hours at a time, never before
    /// this phone's first raw event (decision A3).
    public func rebuild(range: TimeRange, now: Date) async throws {
        guard let coverage = try await writer.date(.rawCoverageStart) else { return }
        var start = max(range.start, coverage)
        while start < range.end {
            let end = min(range.end, start.addingTimeInterval(StoreWriter.liveWindow), now)
            try await rebuild(TimeRange(start: start, end: end), now: end)
            start = end
            try Task.checkCancellation()
        }
    }

    func rebuild(_ window: TimeRange, now: Date) async throws {
        let input = try await writer.timelineInput(window: window, now: now)
        let output = builder.build(input)
        try await writer.apply(output, algorithmVersion: TimelineConfig.algorithmVersion, window: window)
    }
}

public struct PlaceStage: PipelineStage {
    public let name = "places"
    let matcher: PlaceMatcher

    public init(writer: StoreWriter) {
        matcher = PlaceMatcher(writer: writer)
    }

    public func run(_ context: StageContext) async throws {
        try await matcher.run()
    }
}

public struct GeocodeStage: PipelineStage {
    public let name = "geocode"
    let queue: JobQueue

    public init(queue: JobQueue) {
        self.queue = queue
    }

    public func run(_ context: StageContext) async throws {
        try await queue.runGeocodes(context)
    }
}

public struct DistanceStage: PipelineStage {
    public let name = "distance"
    let queue: JobQueue

    public init(queue: JobQueue) {
        self.queue = queue
    }

    public func run(_ context: StageContext) async throws {
        try await queue.runDistances(context)
    }
}

public struct RetentionStage: PipelineStage {
    public let name = "retention"
    let writer: StoreWriter

    public init(writer: StoreWriter) {
        self.writer = writer
    }

    public func run(_ context: StageContext) async throws {
        try await writer.runRetention(now: context.now)
    }
}

#if canImport(UserNotifications)
/// Plans and delivers notifications at the end of each pass ("Notifications").
public struct NotificationStage: PipelineStage {
    public let name = "notifications"
    let writer: StoreWriter
    let reader: StoreReader
    let stats: StatsQueries
    let planner: NotificationPlanner
    let scheduler: NotificationScheduler
    let settings: AppSettings

    public init(writer: StoreWriter, reader: StoreReader, scheduler: NotificationScheduler, settings: AppSettings,
                planner: NotificationPlanner = NotificationPlanner()) {
        self.writer = writer
        self.reader = reader
        self.stats = StatsQueries(reader: reader)
        self.planner = planner
        self.scheduler = scheduler
        self.settings = settings
    }

    public func run(_ context: StageContext) async throws {
        guard settings.onboardingCompleted else { return }
        let now = context.now
        let flags = NotificationPlanner.Settings(newCity: settings.notifyNewCity, friend: settings.notifyFriend,
                                                 weeklyRecap: settings.notifyWeeklyRecap)
        // Load all visits only when a recent visit could cause a message; counting needs the whole history.
        let recent = try await reader.visits(in: TimeRange(start: now.addingTimeInterval(-2 * 86400), end: now), now: now)
        let probe = NotificationPlanner.Input(now: now, allVisits: recent, home: nil, alreadySent: [], settings: flags,
                                              importNamingPending: false, recap: nil)
        let keys = NotificationPlanner.candidateKeys(probe)
        var sent: Set<String> = []
        for key in keys where try await writer.wasNotified(key) { sent.insert(key) }
        let needsHistory = (flags.newCity || flags.friend) && !Set(keys).isSubset(of: sent)
        let all = needsHistory ? try await reader.visits(in: nil, now: now) : recent
        let recap = flags.weeklyRecap ? try await stats.recap(weekContaining: now, now: now) : nil
        let input = NotificationPlanner.Input(
            now: now, allVisits: all, home: try await reader.home(), alreadySent: sent, settings: flags,
            importNamingPending: try await writer.hasPendingImportedGeocodes(), recap: recap)
        var plan = planner.plan(input)
        // Keys computed from the full history can differ from the probe's; check the log once more.
        var fresh: [NotificationPlanner.Planned] = []
        for n in plan.send where try await !writer.wasNotified(n.key) { fresh.append(n) }
        plan.send = fresh
        try await scheduler.deliver(plan)
    }
}
#endif
