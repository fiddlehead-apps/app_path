import Domain
import Foundation

/// A visit before identity matching.
struct CandidateVisit: Hashable {
    var start: Date
    var end: Date?
    var centre: Coordinate
    var timeZoneID: String

    func range(now: Date) -> TimeRange { TimeRange(start: start, end: end ?? max(now, start)) }
}

/// Step 1 of "Timeline builder": visits from visit events and from point clusters, refined with motion.
struct VisitDetector {
    let config: TimelineConfig

    func detect(_ input: TimelineInput) -> [CandidateVisit] {
        var candidates = fromVisitEvents(input) + fromClusters(input)
        candidates = merge(candidates, now: input.now)
        candidates = candidates.map { refine($0, motion: input.motion, input: input) }
        candidates = merge(candidates, now: input.now)
        return candidates.filter { c in
            guard let end = c.end else { return true }
            return end.timeIntervalSince(c.start) >= config.minimumStay
        }
    }

    // MARK: Visit events

    private func fromVisitEvents(_ input: TimelineInput) -> [CandidateVisit] {
        var groups: [[RawVisit]] = []
        let events = input.visitEvents
            .filter { $0.coordinate.isValid }
            .sorted { ($0.arrival ?? $0.departure ?? $0.receivedAt) < ($1.arrival ?? $1.departure ?? $1.receivedAt) }
        for event in events {
            if let i = groups.lastIndex(where: { sameVisit($0, event) }) {
                groups[i].append(event)
            } else {
                groups.append([event])
            }
        }
        return groups.compactMap { group in
            let arrivals = group.compactMap(\.arrival)
            let departures = group.compactMap(\.departure)
            let end = departures.max()
            // Unknown arrival: the stay began before monitoring started, so it reaches back to the window start.
            guard let start = arrivals.min() ?? (end != nil ? input.window.start : nil) else { return nil }
            let best = group.min { $0.accuracy < $1.accuracy }!
            let clippedStart = max(start, input.window.start)
            if let end, end <= clippedStart { return nil }
            return CandidateVisit(start: clippedStart, end: end, centre: best.coordinate, timeZoneID: best.timeZoneID)
        }
    }

    private func sameVisit(_ group: [RawVisit], _ event: RawVisit) -> Bool {
        guard let first = group.first, first.coordinate.distance(to: event.coordinate) <= config.mergeDistance else {
            return false
        }
        let groupArrival = group.compactMap(\.arrival).min()
        if let a = groupArrival, let b = event.arrival { return abs(a.timeIntervalSince(b)) < 120 }
        // A departure-only event belongs to the open visit at the same place.
        return event.arrival == nil && group.allSatisfy { $0.departure == nil }
    }

    // MARK: Clusters of points

    private func fromClusters(_ input: TimelineInput) -> [CandidateVisit] {
        let points = input.points.filter { $0.coordinate.isValid && $0.accuracy <= 1000 }.sorted { $0.time < $1.time }
        let moving = input.motion.intervals(until: input.now).filter { iv in
            iv.motion.type.transportMode != nil && iv.motion.confidence >= .medium
        }
        var result: [CandidateVisit] = []
        var i = 0
        while i < points.count {
            var cluster = [points[i]]
            var j = i + 1
            while j < points.count {
                let centre = Coordinate.centre(of: cluster.map(\.coordinate))!
                guard points[j].coordinate.distance(to: centre) <= config.clusterRadius else { break }
                cluster.append(points[j])
                j += 1
            }
            let range = TimeRange(start: cluster.first!.time, end: cluster.last!.time)
            let movingTime = moving.reduce(0) { $0 + $1.range.overlap(with: range) }
            if range.duration >= config.minimumStay, movingTime < range.duration / 2 {
                let isLast = j >= points.count
                let hasLaterMovement = moving.contains { $0.range.start >= range.end }
                result.append(CandidateVisit(
                    start: range.start,
                    end: (isLast && !hasLaterMovement) ? nil : range.end,
                    centre: Coordinate.centre(of: cluster.map(\.coordinate))!,
                    timeZoneID: cluster.first!.timeZoneID))
            }
            i = j
        }
        return result
    }

    // MARK: Merging and motion refinement

    func merge(_ visits: [CandidateVisit], now: Date) -> [CandidateVisit] {
        var out: [CandidateVisit] = []
        for v in visits.sorted(by: { $0.start < $1.start }) {
            guard var last = out.last else { out.append(v); continue }
            let lastRange = last.range(now: now)
            let close = last.centre.distance(to: v.centre) <= config.mergeDistance
            let touching = v.start.timeIntervalSince(lastRange.end) <= config.mergeGap
            let overlapping = v.start < lastRange.end
            if close && (overlapping || touching) {
                if let lastEnd = last.end {
                    last.end = v.end.map { max($0, lastEnd) }
                }
                out[out.count - 1] = last
            } else if overlapping {
                // Two overlapping stays far apart: the earlier one wins, the later one starts when it ends.
                guard last.end != nil else {
                    // An open stay followed by a stay elsewhere: the open one ended when the next began.
                    last.end = v.start
                    out[out.count - 1] = last
                    out.append(v)
                    continue
                }
                var trimmed = v
                trimmed.start = lastRange.end
                if trimmed.end.map({ $0 > trimmed.start }) ?? true { out.append(trimmed) }
            } else {
                out.append(v)
            }
        }
        return out
    }

    private func refine(_ visit: CandidateVisit, motion: [RawMotion], input: TimelineInput) -> CandidateVisit {
        var v = visit
        let intervals = motion.intervals(until: input.now)
        let window = config.motionRefineWindow
        // Start: where the last confident movement before the visit ended.
        let arrivals = intervals.filter { iv in
            iv.motion.type.transportMode != nil && iv.motion.confidence >= .medium
                && abs(iv.range.end.timeIntervalSince(visit.start)) <= window
        }
        if let arrival = arrivals.max(by: { $0.range.end < $1.range.end }) {
            v.start = max(arrival.range.end, input.window.start)
        }
        // End: where the first confident movement after the stay began.
        if let end = visit.end {
            let departures = intervals.filter { iv in
                iv.motion.type.transportMode != nil && iv.motion.confidence >= .medium
                    && abs(iv.range.start.timeIntervalSince(end)) <= window && iv.range.start > v.start
            }
            if let departure = departures.min(by: { $0.range.start < $1.range.start }) {
                v.end = departure.range.start
            }
        }
        return v
    }
}
