import Domain
import Foundation

/// Removes `holes` from `range` and returns what's left, in order.
func subtract(_ holes: [TimeRange], from range: TimeRange) -> [TimeRange] {
    var pieces = [range]
    for hole in holes.sorted(by: { $0.start < $1.start }) {
        pieces = pieces.flatMap { piece -> [TimeRange] in
            guard piece.intersects(hole) else { return [piece] }
            var out: [TimeRange] = []
            if hole.start > piece.start { out.append(TimeRange(start: piece.start, end: hole.start)) }
            if hole.end < piece.end { out.append(TimeRange(start: hole.end, end: piece.end)) }
            return out
        }
    }
    return pieces.filter { $0.duration > 0 }
}

extension Array where Element == RawMotion {
    /// Motion activities as intervals: each lasts until the next one starts, the last until `end`.
    func intervals(until end: Date) -> [(range: TimeRange, motion: RawMotion)] {
        let sorted = self.sorted { $0.start < $1.start }
        return sorted.enumerated().compactMap { i, m in
            let next = i + 1 < sorted.count ? sorted[i + 1].start : end
            guard next > m.start else { return nil }
            return (TimeRange(start: m.start, end: next), m)
        }
    }
}
