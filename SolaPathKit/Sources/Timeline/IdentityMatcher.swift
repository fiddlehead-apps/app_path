import Domain
import Foundation

/// Steps 6–7 of "Timeline builder": unpinned rows keep their ID when the rebuilt row is the same one,
/// so tags, edits and screens that point at an ID survive a rebuild.
struct IdentityMatcher {
    let config: TimelineConfig

    func matchVisits(_ candidates: [CandidateVisit], existing: [ExistingVisit], now: Date) -> [VisitDraft] {
        var free = existing
        return candidates.map { c in
            let cRange = c.range(now: now)
            let best = free.enumerated()
                .map { i, e -> (Int, Double) in
                    let eRange = TimeRange(start: e.start, end: e.end ?? max(now, e.start))
                    return (i, overlapRatio(cRange, eRange))
                }
                .filter { i, ratio in
                    ratio >= config.identityOverlap && free[i].centre.distance(to: c.centre) <= config.identityDistance
                }
                .max { $0.1 < $1.1 }
            let id: UUID
            if let (index, _) = best {
                id = free[index].id
                free.remove(at: index)
            } else {
                id = UUID()
            }
            return VisitDraft(id: id, start: c.start, end: c.end, centre: c.centre, timeZoneID: c.timeZoneID)
        }
    }

    func matchLegs(_ candidates: [CandidateLeg], existing: [ExistingLeg]) -> [LegDraft] {
        var free = existing
        return candidates.map { c in
            let best = free.enumerated()
                .map { i, e in (i, overlapRatio(c.range, TimeRange(start: e.start, end: e.end))) }
                .filter { i, ratio in
                    ratio >= config.identityOverlap && free[i].fromVisitID == c.fromVisitID
                        && free[i].toVisitID == c.toVisitID
                }
                .max { $0.1 < $1.1 }
            let id: UUID
            if let (index, _) = best {
                id = free[index].id
                free.remove(at: index)
            } else {
                id = UUID()
            }
            return LegDraft(id: id, start: c.range.start, end: c.range.end, fromVisitID: c.fromVisitID,
                            toVisitID: c.toVisitID, mode: c.mode, confidence: c.confidence, path: c.path,
                            timeZoneID: c.timeZoneID)
        }
    }
}
