import Domain
import Foundation

/// A visit the legs run between: a new draft or a row the builder must keep (pinned, imported,
/// or starting before the window).
struct Anchor: Hashable {
    var id: UUID
    var start: Date
    var end: Date?
    var centre: Coordinate
    var timeZoneID: String
}

/// A leg before identity matching.
struct CandidateLeg: Hashable {
    var range: TimeRange
    var fromVisitID: UUID?
    var toVisitID: UUID?
    var mode: TransportMode
    var confidence: Confidence
    var path: [Coordinate]
    var timeZoneID: String
}

/// Steps 2–3 of "Timeline builder": split the time between two visits by motion, and detect flights.
struct LegSegmenter {
    let config: TimelineConfig

    /// Legs for one stretch of time between `from` and `to` (either may be `nil` at the edges).
    /// `pieces` is the stretch with gaps and kept legs already removed.
    func legs(between from: Anchor?, and to: Anchor?, interval: TimeRange, pieces: [TimeRange],
              input: TimelineInput) -> [CandidateLeg] {
        let tz = from?.timeZoneID ?? to?.timeZoneID ?? input.defaultTimeZoneID
        if let from, let to, isFlight(from: from, to: to, interval: interval) {
            return pieces.map { piece in
                CandidateLeg(range: piece, fromVisitID: piece.start == interval.start ? from.id : nil,
                             toVisitID: piece.end == interval.end ? to.id : nil, mode: .flight,
                             confidence: .medium, path: [from.centre, to.centre], timeZoneID: tz)
            }
        }
        return pieces.flatMap { piece -> [CandidateLeg] in
            let fromID = piece.start == interval.start ? from : nil
            let toID = piece.end == interval.end ? to : nil
            return segments(in: piece, motion: input.motion, now: input.now).compactMap { seg in
                let points = input.points
                    .filter { seg.range.contains($0.time) && $0.coordinate.isValid }
                    .sorted { $0.time < $1.time }
                    .map(\.coordinate)
                var path = points
                let isFirst = seg.range.start == piece.start, isLast = seg.range.end == piece.end
                if isFirst, let f = fromID { path.insert(f.centre, at: 0) }
                if isLast, let t = toID { path.append(t.centre) }
                if seg.mode == .unknown, pathLength(path) < config.minimumUnknownLegDistance { return nil }
                return CandidateLeg(range: seg.range, fromVisitID: isFirst ? fromID?.id : nil,
                                    toVisitID: isLast ? toID?.id : nil, mode: seg.mode,
                                    confidence: seg.confidence, path: path, timeZoneID: tz)
            }
        }
    }

    func isFlight(from: Anchor, to: Anchor, interval: TimeRange) -> Bool {
        let distance = from.centre.distance(to: to.centre)
        guard distance >= config.flightMinimumDistance, interval.duration > 0 else { return false }
        return distance / interval.duration > config.flightSpeed
    }

    struct Segment: Hashable {
        var range: TimeRange
        var mode: TransportMode
        var confidence: Confidence
    }

    /// Motion activities clipped to `range`, short or unsure ones absorbed by their neighbours,
    /// and neighbours with the same mode merged.
    func segments(in range: TimeRange, motion: [RawMotion], now: Date) -> [Segment] {
        var segs: [Segment] = motion.intervals(until: max(now, range.end)).compactMap { iv in
            guard let r = iv.range.clamped(to: range) else { return nil }
            let mode = iv.motion.confidence >= .medium ? (iv.motion.type.transportMode ?? .unknown) : .unknown
            return Segment(range: r, mode: mode, confidence: iv.motion.confidence)
        }
        // Time before the first activity counts as unknown.
        if let first = segs.first, first.range.start > range.start {
            segs.insert(Segment(range: TimeRange(start: range.start, end: first.range.start), mode: .unknown,
                                confidence: .low), at: 0)
        }
        if segs.isEmpty { return [Segment(range: range, mode: .unknown, confidence: .low)] }
        segs = mergeSame(segs)
        // Activities shorter than the minimum don't start a leg of their own.
        segs = segs.map { s in
            s.mode != .unknown && s.range.duration < config.minimumActivity
                ? Segment(range: s.range, mode: .unknown, confidence: .low) : s
        }
        segs = mergeSame(segs)
        // Unknown stretches join a known neighbour: the longer one.
        if segs.contains(where: { $0.mode != .unknown }) {
            var i = 0
            while i < segs.count {
                guard segs[i].mode == .unknown else { i += 1; continue }
                let prev = i > 0 ? segs[i - 1] : nil
                let next = i + 1 < segs.count ? segs[i + 1] : nil
                let target: Int
                switch (prev, next) {
                case let (p?, n?): target = p.range.duration >= n.range.duration ? i - 1 : i + 1
                case (_?, nil): target = i - 1
                case (nil, _?): target = i + 1
                default: target = i
                }
                if target == i - 1 {
                    segs[i - 1].range.end = segs[i].range.end
                    segs.remove(at: i)
                } else if target == i + 1 {
                    segs[i + 1].range.start = segs[i].range.start
                    segs.remove(at: i)
                } else {
                    i += 1
                }
            }
            segs = mergeSame(segs)
        }
        return segs
    }

    private func mergeSame(_ segs: [Segment]) -> [Segment] {
        var out: [Segment] = []
        for s in segs {
            if var last = out.last, last.mode == s.mode {
                last.range.end = s.range.end
                last.confidence = max(last.confidence, s.confidence)
                out[out.count - 1] = last
            } else {
                out.append(s)
            }
        }
        return out
    }
}
