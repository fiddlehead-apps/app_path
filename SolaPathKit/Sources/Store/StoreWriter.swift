import Domain
import Foundation
import SwiftData

/// The only write path into the store. One actor with its own `ModelContext`; every public method
/// saves before it returns and publishes a `StoreChange`.
public actor StoreWriter: ModelActor {
    public nonisolated let modelExecutor: any ModelExecutor
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let changes: ChangeHub
    let clock: any TimeSource

    /// The live window: the last 48 hours ("Timeline builder").
    public static let liveWindow: TimeInterval = 48 * 3600

    public init(container: ModelContainer, changes: ChangeHub = ChangeHub(), clock: any TimeSource = SystemTime()) {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        modelContainer = container
        self.changes = changes
        self.clock = clock
    }

    var context: ModelContext { modelContext }

    func save(_ kinds: Set<StoreChange.Kind>, range: TimeRange? = nil) throws {
        guard context.hasChanges else { return }
        try context.save()
        changes.publish(StoreChange(kinds: kinds, range: range))
    }

    // MARK: - Pipeline state

    public func date(_ key: StateKey) -> Date? { stateRow(key, create: false)?.dateValue }
    public func int(_ key: StateKey) -> Int? { stateRow(key, create: false)?.intValue }

    public func setDate(_ key: StateKey, _ value: Date?) throws {
        stateRow(key, create: true)?.dateValue = value
        try context.save()
    }

    public func setInt(_ key: StateKey, _ value: Int?) throws {
        stateRow(key, create: true)?.intValue = value
        try context.save()
    }

    func stateRow(_ key: StateKey, create: Bool) -> PipelineState? {
        let raw = key.rawValue
        var d = FetchDescriptor<PipelineState>(predicate: #Predicate { $0.key == raw })
        d.fetchLimit = 1
        if let row = try? context.fetch(d).first { return row }
        guard create else { return nil }
        let row = PipelineState(key: raw)
        context.insert(row)
        return row
    }

    // MARK: - Raw data

    /// Appends raw rows. Rows whose ID already exists are replaced with identical content, so draining
    /// the pre-unlock buffer twice creates no duplicates.
    @discardableResult
    public func append(_ trace: RawTrace) throws -> Int {
        for p in trace.points { context.insert(RawLocationSample(p)) }
        for v in trace.visits { context.insert(RawVisitEvent(v)) }
        for m in trace.motion { context.insert(RawMotionActivity(m)) }
        for s in trace.steps { context.insert(RawPedometerInterval(s)) }
        for s in trace.status { context.insert(RawStatusEvent(s)) }

        // Coverage starts with the first location or status event (motion history copied from before
        // the install doesn't count).
        let locationTimes = trace.points.map(\.time) + trace.visits.map { $0.arrival ?? $0.departure ?? $0.receivedAt }
            + trace.status.map(\.time)
        if date(.rawCoverageStart) == nil, let first = locationTimes.min() {
            stateRow(.rawCoverageStart, create: true)?.dateValue = first
        }
        let allTimes = locationTimes + trace.motion.map(\.start) + trace.steps.map(\.start)
        if let earliest = allTimes.min() {
            let row = stateRow(.pendingRawStart, create: true)
            row?.dateValue = min(row?.dateValue ?? earliest, earliest)
        }
        let count = trace.points.count + trace.visits.count + trace.motion.count + trace.steps.count
            + trace.status.count
        try save([.raw])
        return count
    }

    public func rawTrace(in range: TimeRange) throws -> RawTrace {
        let s = range.start, e = range.end
        let points = try context.fetch(FetchDescriptor<RawLocationSample>(
            predicate: #Predicate { $0.time >= s && $0.time <= e }, sortBy: [SortDescriptor(\.time)]))
        let visits = try context.fetch(FetchDescriptor<RawVisitEvent>(
            predicate: #Predicate { $0.receivedAt >= s && $0.receivedAt <= e }, sortBy: [SortDescriptor(\.receivedAt)]))
        let motion = try context.fetch(FetchDescriptor<RawMotionActivity>(
            predicate: #Predicate { $0.start >= s && $0.start <= e }, sortBy: [SortDescriptor(\.start)]))
        let steps = try context.fetch(FetchDescriptor<RawPedometerInterval>(
            predicate: #Predicate { $0.start >= s && $0.start <= e }, sortBy: [SortDescriptor(\.start)]))
        let status = try context.fetch(FetchDescriptor<RawStatusEvent>(
            predicate: #Predicate { $0.time >= s && $0.time <= e }, sortBy: [SortDescriptor(\.time)]))
        return RawTrace(points: points.map(\.value), visits: visits.map(\.value), motion: motion.map(\.value),
                        steps: steps.map(\.value), status: status.map(\.value))
    }

    public func steps(overlapping range: TimeRange) throws -> [RawSteps] {
        let s = range.start.addingTimeInterval(-3600), e = range.end
        let rows = try context.fetch(FetchDescriptor<RawPedometerInterval>(
            predicate: #Predicate { $0.start >= s && $0.start <= e }))
        return rows.map(\.value).filter { TimeRange(start: $0.start, end: $0.end).intersects(range) }
    }

    // MARK: - Timeline window and input

    /// The window for this pass (fix for review round 2, Blocker B1):
    /// the earlier of "now − 48 h" and the earliest raw row inserted since the last pass,
    /// never before `rawCoverageStart`, extended back to the start of a visit crossing its start.
    /// `nil` before this phone has recorded anything.
    public func timelineWindow(now: Date) throws -> TimeRange? {
        guard let coverage = buildFloor(), coverage < now else { return nil }
        var start = now.addingTimeInterval(-Self.liveWindow)
        if let pending = date(.pendingRawStart) { start = min(start, pending) }
        start = max(start, coverage)
        let s = start
        let native = DataSource.native.rawValue
        let crossing = try context.fetch(FetchDescriptor<Visit>(
            predicate: #Predicate { $0.startUTC < s && $0.sourceRaw == native }))
            .filter { ($0.endUTC ?? .distantFuture) > s }
        if let earliest = crossing.map(\.startUTC).min(), earliest >= coverage { start = earliest }
        return TimeRange(start: start, end: now)
    }

    /// The earliest time the builder may touch: this phone's first raw event, or the retention cutoff
    /// once older raw data was deleted.
    public func buildFloor() -> Date? {
        guard let coverage = date(.rawCoverageStart) else { return nil }
        return max(coverage, date(.rawRetainedFrom) ?? coverage)
    }

    /// Raw data and existing rows for the builder.
    public func timelineInput(window: TimeRange, now: Date) throws -> TimelineInput {
        let s = window.start, e = window.end
        let lookback = s.addingTimeInterval(-7 * 86400)
        let points = try context.fetch(FetchDescriptor<RawLocationSample>(
            predicate: #Predicate { $0.time >= s && $0.time <= e })).map(\.value)
        let visitEvents = try context.fetch(FetchDescriptor<RawVisitEvent>(
            predicate: #Predicate { $0.receivedAt >= lookback && $0.receivedAt <= e })).map(\.value)
            .filter { ($0.departure ?? now) >= s }
        let motionStart = s.addingTimeInterval(-3600)
        var motion = try context.fetch(FetchDescriptor<RawMotionActivity>(
            predicate: #Predicate { $0.start >= motionStart && $0.start <= e })).map(\.value)
        motion.sort { $0.start < $1.start }
        // Keep only the activity running at the window start, not the hour before it.
        if let lastBefore = motion.last(where: { $0.start <= s }) {
            motion.removeAll { $0.start < s }
            motion.insert(RawMotion(id: lastBefore.id, start: s, type: lastBefore.type,
                                    confidence: lastBefore.confidence), at: 0)
        }
        let statusStart = s.addingTimeInterval(-30 * 86400)
        let status = try context.fetch(FetchDescriptor<RawStatusEvent>(
            predicate: #Predicate { $0.time >= statusStart && $0.time <= e })).map(\.value)

        let farPast = lookback
        let visits = try context.fetch(FetchDescriptor<Visit>(
            predicate: #Predicate { $0.startUTC < e && $0.startUTC >= farPast }))
            .filter { ($0.endUTC ?? .distantFuture) >= s }
        let legs = try context.fetch(FetchDescriptor<Leg>(
            predicate: #Predicate { $0.startUTC < e && $0.endUTC >= s }))
        let gaps = try context.fetch(FetchDescriptor<Gap>(
            predicate: #Predicate { $0.startUTC < e && $0.endUTC >= s }))

        let pinnedVisits = try pinnedVisitIDs(visits.map(\.id))
        let legIDs = legs.map(\.id)
        let pinnedLegs = Set(try context.fetch(FetchDescriptor<LegEdit>(
            predicate: #Predicate { legIDs.contains($0.id) })).map(\.id))

        return TimelineInput(
            window: window, now: now, points: points, visitEvents: visitEvents, motion: motion, status: status,
            existingVisits: visits.map { v in
                ExistingVisit(id: v.id, start: v.startUTC, end: v.endUTC, centre: v.centre, source: v.source,
                              isPinned: pinnedVisits.contains(v.id))
            },
            existingLegs: legs.map { l in
                ExistingLeg(id: l.id, start: l.startUTC, end: l.endUTC, fromVisitID: l.fromVisitID,
                            toVisitID: l.toVisitID, source: l.source, isPinned: pinnedLegs.contains(l.id))
            },
            existingGaps: gaps.map { ExistingGap(id: $0.id, start: $0.startUTC, end: $0.endUTC) },
            defaultTimeZoneID: TimeZone.current.identifier)
    }

    func pinnedVisitIDs(_ ids: [UUID]) throws -> Set<UUID> {
        let edited = try context.fetch(FetchDescriptor<VisitEdit>(predicate: #Predicate { ids.contains($0.id) }))
            .map(\.id)
        let tagged = try context.fetch(FetchDescriptor<VisitPerson>(
            predicate: #Predicate { ids.contains($0.visitID) && !$0.isRemoved })).map(\.visitID)
        return Set(edited).union(tagged)
    }

    /// Writes the builder's output and creates distance jobs for new or changed legs.
    /// Returns the IDs of those legs.
    @discardableResult
    public func apply(_ output: TimelineOutput, algorithmVersion: Int, window: TimeRange) throws -> [UUID] {
        let now = clock.now
        let native = DataSource.native.rawValue

        // Deletes: re-checked here so nothing imported or pinned can be deleted, whatever the builder says.
        let deleteVisits = Array(output.deleteVisitIDs)
        if !deleteVisits.isEmpty {
            let pinned = try pinnedVisitIDs(deleteVisits)
            for v in try context.fetch(FetchDescriptor<Visit>(
                predicate: #Predicate { deleteVisits.contains($0.id) && $0.sourceRaw == native }))
            where !pinned.contains(v.id) {
                context.delete(v)
            }
        }
        let deleteLegs = Array(output.deleteLegIDs)
        if !deleteLegs.isEmpty {
            let pinned = Set(try context.fetch(FetchDescriptor<LegEdit>(
                predicate: #Predicate { deleteLegs.contains($0.id) })).map(\.id))
            for l in try context.fetch(FetchDescriptor<Leg>(
                predicate: #Predicate { deleteLegs.contains($0.id) && $0.sourceRaw == native }))
            where !pinned.contains(l.id) {
                context.delete(l)
                if let job = try distanceJob(l.id) { context.delete(job) }
            }
        }
        let deleteGaps = Array(output.deleteGapIDs)
        if !deleteGaps.isEmpty {
            for g in try context.fetch(FetchDescriptor<Gap>(predicate: #Predicate { deleteGaps.contains($0.id) })) {
                context.delete(g)
            }
        }

        // Visits.
        let visitIDs = output.visits.map(\.id)
        let existingVisits = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Visit>(
            predicate: #Predicate { visitIDs.contains($0.id) })).map { ($0.id, $0) })
        var placeRadius: [UUID: (Coordinate, Double)] = [:]
        for draft in output.visits {
            if let v = existingVisits[draft.id] {
                guard v.source == .native else { continue }
                if v.startUTC != draft.start || v.endUTC != draft.end || v.centre != draft.centre {
                    v.startUTC = draft.start
                    v.endUTC = draft.end
                    // A visit that moved away from its place is matched again.
                    if let placeID = v.placeID {
                        if placeRadius[placeID] == nil, let p = try place(placeID) {
                            placeRadius[placeID] = (p.centre, p.radiusMeters)
                        }
                        if let (c, r) = placeRadius[placeID], c.distance(to: draft.centre) > r * 2 { v.placeID = nil }
                    }
                    v.latitude = draft.centre.latitude
                    v.longitude = draft.centre.longitude
                    v.algorithmVersion = algorithmVersion
                    v.modifiedAt = now
                }
            } else {
                context.insert(Visit(id: draft.id, startUTC: draft.start, endUTC: draft.end,
                                     timeZoneID: draft.timeZoneID, centre: draft.centre, source: .native,
                                     algorithmVersion: algorithmVersion, modifiedAt: now))
            }
        }

        // Legs.
        var changedLegs: [UUID] = []
        let legIDs = output.legs.map(\.id)
        let existingLegs = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Leg>(
            predicate: #Predicate { legIDs.contains($0.id) })).map { ($0.id, $0) })
        for draft in output.legs {
            if let l = existingLegs[draft.id] {
                guard l.source == .native else { continue }
                let encoded = Polyline.encode(draft.path)
                if l.startUTC != draft.start || l.endUTC != draft.end || l.modeRaw != draft.mode.rawValue
                    || l.path != encoded || l.fromVisitID != draft.fromVisitID || l.toVisitID != draft.toVisitID {
                    l.startUTC = draft.start
                    l.endUTC = draft.end
                    l.fromVisitID = draft.fromVisitID
                    l.toVisitID = draft.toVisitID
                    l.modeRaw = draft.mode.rawValue
                    l.modeConfidenceRaw = draft.confidence.rawValue
                    l.path = encoded
                    l.algorithmVersion = algorithmVersion
                    l.modifiedAt = now
                    changedLegs.append(l.id)
                }
            } else {
                context.insert(Leg(id: draft.id, startUTC: draft.start, endUTC: draft.end,
                                   timeZoneID: draft.timeZoneID, fromVisitID: draft.fromVisitID,
                                   toVisitID: draft.toVisitID, mode: draft.mode, confidence: draft.confidence,
                                   distanceMeters: nil, distanceMethod: .none, path: draft.path, source: .native,
                                   algorithmVersion: algorithmVersion, modifiedAt: now))
                changedLegs.append(draft.id)
            }
        }

        // Gaps.
        let gapIDs = output.gaps.map(\.id)
        let existingGaps = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Gap>(
            predicate: #Predicate { gapIDs.contains($0.id) })).map { ($0.id, $0) })
        for draft in output.gaps {
            if let g = existingGaps[draft.id] {
                if g.endUTC != draft.end {
                    g.endUTC = draft.end
                    g.modifiedAt = now
                }
            } else {
                context.insert(Gap(draft, algorithmVersion: algorithmVersion, modifiedAt: now))
            }
        }

        // The one change allowed on pinned rows: an ongoing row gets its end.
        for (id, end) in output.pinnedEnds {
            if let v = try visit(id), v.endUTC == nil { v.endUTC = end; v.modifiedAt = now }
            if let l = try leg(id), l.endUTC < end { l.endUTC = end; l.modifiedAt = now; changedLegs.append(id) }
        }

        for id in changedLegs { try queueDistanceJob(legID: id) }
        stateRow(.pendingRawStart, create: true)?.dateValue = nil
        stateRow(.lastTimelinePass, create: true)?.dateValue = now
        try save([.timeline, .jobs], range: window)
        return changedLegs
    }

    // MARK: - Lookups used by several extensions

    func visit(_ id: UUID) throws -> Visit? {
        var d = FetchDescriptor<Visit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func leg(_ id: UUID) throws -> Leg? {
        var d = FetchDescriptor<Leg>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func place(_ id: UUID) throws -> Place? {
        var d = FetchDescriptor<Place>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func distanceJob(_ legID: UUID) throws -> DistanceJob? {
        var d = FetchDescriptor<DistanceJob>(predicate: #Predicate { $0.legID == legID })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func queueDistanceJob(legID: UUID) throws {
        guard let leg = try leg(legID) else { return }
        let mode = try effectiveMode(of: leg)
        let needsHealth = mode.isOnFoot || mode == .cycle
        if let job = try distanceJob(legID) {
            job.stateRaw = JobState.pending.rawValue
            job.attempts = 0
            job.nextAttemptAt = clock.now
            job.needsHealth = needsHealth
        } else {
            context.insert(DistanceJob(legID: legID, needsHealth: needsHealth, createdAt: clock.now))
        }
    }

    func effectiveMode(of leg: Leg) throws -> TransportMode {
        let id = leg.id
        var d = FetchDescriptor<LegEdit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let raw = try context.fetch(d).first?.modeRaw { return TransportMode(stored: raw) }
        return leg.mode
    }
}
