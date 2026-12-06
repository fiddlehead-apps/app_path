import Domain
import Foundation

/// The timeline builder ("Timeline builder"): a pure function from raw data and existing rows
/// to rows to upsert and rows to delete.
///
/// Rules that keep other data safe (fix for review round 2, Blocker B1):
/// - Only rows from this phone (`native`) that aren't pinned and start inside the window are replaced or deleted.
/// - Pinned rows keep their ID and times; an ongoing pinned row may get its end.
/// - Imported rows and rows that start before the window are anchors: legs run between them, nothing replaces them.
public struct TimelineBuilder: Sendable {
    public let config: TimelineConfig

    public init(config: TimelineConfig = .standard) {
        self.config = config
    }

    public func build(_ input: TimelineInput) -> TimelineOutput {
        var output = TimelineOutput()
        let window = input.window

        // Rows the builder may replace, and rows it must keep.
        let replaceableVisits = input.existingVisits.filter { isReplaceable($0.source, $0.isPinned, $0.start, window) }
        let keptVisits = input.existingVisits.filter { !isReplaceable($0.source, $0.isPinned, $0.start, window) }
        let replaceableLegs = input.existingLegs.filter { isReplaceable($0.source, $0.isPinned, $0.start, window) }
        let keptLegs = input.existingLegs.filter { !isReplaceable($0.source, $0.isPinned, $0.start, window) }

        // 1. Visits.
        let detected = VisitDetector(config: config).detect(input)
        let (candidates, pinnedVisitEnds) = resolveAgainstKept(detected, kept: keptVisits, now: input.now)
        output.pinnedEnds.merge(pinnedVisitEnds) { a, _ in a }
        let visitDrafts = IdentityMatcher(config: config).matchVisits(candidates, existing: replaceableVisits,
                                                                      now: input.now)
        output.visits = visitDrafts

        // Anchors: kept visits (with any new end) and new drafts, in time order.
        var anchors = keptVisits.map { v in
            Anchor(id: v.id, start: v.start, end: pinnedVisitEnds[v.id] ?? v.end, centre: v.centre,
                   timeZoneID: input.defaultTimeZoneID)
        }
        anchors += visitDrafts.map { Anchor(id: $0.id, start: $0.start, end: $0.end, centre: $0.centre,
                                            timeZoneID: $0.timeZoneID) }
        anchors.sort { $0.start < $1.start }

        // 4. Gaps from status events, then the stretches between visits.
        let gapDetector = GapDetector(config: config)
        var gaps = gapDetector.statusGaps(input)
        let stretches = self.stretches(anchors: anchors, input: input)

        // Kept legs block time; an ongoing pinned leg runs on to the next visit (its one allowed change).
        var blocked: [TimeRange] = []
        for leg in keptLegs {
            var end = leg.end
            if leg.isPinned, leg.source == .native, leg.toVisitID == nil,
               let next = anchors.first(where: { $0.start >= leg.end }) ?? nil {
                end = max(end, next.start)
                if end > leg.end { output.pinnedEnds[leg.id] = end }
            }
            blocked.append(TimeRange(start: leg.start, end: end))
        }

        // 2–3. Legs.
        let segmenter = LegSegmenter(config: config)
        var candidateLegs: [CandidateLeg] = []
        for stretch in stretches {
            let dataGaps = gapDetector.dataGaps(in: stretch.interval, input: input)
            gaps += dataGaps
            let holes = blocked + gaps.map { TimeRange(start: $0.start, end: $0.end) }
            let pieces = subtract(holes, from: stretch.interval)
            candidateLegs += segmenter.legs(between: stretch.from, and: stretch.to, interval: stretch.interval,
                                            pieces: pieces, input: input)
        }
        output.legs = IdentityMatcher(config: config).matchLegs(candidateLegs, existing: replaceableLegs)

        // Gaps keep name-based IDs; only gaps that start inside the window are replaced.
        output.gaps = Array(Set(gaps.filter { $0.end > $0.start })).sorted { $0.start < $1.start }
        let newGapIDs = Set(output.gaps.map(\.id))
        output.deleteGapIDs = Set(input.existingGaps.filter { $0.start >= window.start && !newGapIDs.contains($0.id) }
            .map(\.id))

        // 9. Replaceable rows that weren't reused are deleted.
        let keptVisitIDs = Set(output.visits.map(\.id))
        output.deleteVisitIDs = Set(replaceableVisits.map(\.id)).subtracting(keptVisitIDs)
        let keptLegIDs = Set(output.legs.map(\.id))
        output.deleteLegIDs = Set(replaceableLegs.map(\.id)).subtracting(keptLegIDs)
        return output
    }

    private func isReplaceable(_ source: DataSource, _ pinned: Bool, _ start: Date, _ window: TimeRange) -> Bool {
        source == .native && !pinned && start >= window.start
    }

    /// Drops detected visits that a kept visit already covers, trims those that partly overlap one,
    /// and finds the end of an ongoing pinned visit.
    private func resolveAgainstKept(_ detected: [CandidateVisit], kept: [ExistingVisit], now: Date)
        -> ([CandidateVisit], [UUID: Date]) {
        var ends: [UUID: Date] = [:]
        var result: [CandidateVisit] = []
        for var c in detected {
            var dropped = false
            for k in kept {
                let kRange = TimeRange(start: k.start, end: k.end ?? max(now, k.start))
                let cRange = c.range(now: now)
                guard kRange.intersects(cRange) else { continue }
                let same = overlapRatio(kRange, cRange) >= config.identityOverlap
                    && k.centre.distance(to: c.centre) <= config.identityDistance
                if same {
                    if k.isPinned, k.source == .native, k.end == nil, let end = c.end { ends[k.id] = end }
                    dropped = true
                    break
                }
                // Partial overlap: keep the part outside the kept visit.
                if cRange.start < kRange.start {
                    c.end = kRange.start
                } else if k.end != nil {
                    c.start = kRange.end
                } else {
                    dropped = true
                    break
                }
            }
            guard !dropped else { continue }
            if let end = c.end, end.timeIntervalSince(c.start) < config.minimumStay { continue }
            result.append(c)
        }
        return (result, ends)
    }

    struct Stretch {
        var from: Anchor?
        var to: Anchor?
        var interval: TimeRange
    }

    /// The time between consecutive visits inside the window, plus the edges:
    /// before the first visit (if the window starts outside one) and after the last ended visit.
    private func stretches(anchors: [Anchor], input: TimelineInput) -> [Stretch] {
        let window = input.window
        var result: [Stretch] = []
        let lastData = ([input.points.map(\.time).max(), input.motion.map(\.start).max()].compactMap { $0 }.max())
            .map { min($0, input.now) }

        if let first = anchors.first {
            if first.start > window.start, first.start.timeIntervalSince(window.start) > 0,
               !anchors.contains(where: { ($0.end ?? input.now) >= window.start && $0.start <= window.start }) {
                result.append(Stretch(from: nil, to: first, interval: TimeRange(start: window.start, end: first.start)))
            }
        } else if let lastData, lastData > window.start {
            result.append(Stretch(from: nil, to: nil, interval: TimeRange(start: window.start, end: lastData)))
        }
        for (a, b) in zip(anchors, anchors.dropFirst()) {
            guard let aEnd = a.end, b.start > aEnd else { continue }
            let start = max(aEnd, window.start)
            guard b.start > start else { continue }
            result.append(Stretch(from: start == aEnd ? a : nil, to: b, interval: TimeRange(start: start, end: b.start)))
        }
        if let last = anchors.last, let lastEnd = last.end, let lastData, lastData > lastEnd {
            let start = max(lastEnd, window.start)
            if lastData > start {
                result.append(Stretch(from: start == lastEnd ? last : nil, to: nil,
                                      interval: TimeRange(start: start, end: lastData)))
            }
        }
        return result
    }
}
