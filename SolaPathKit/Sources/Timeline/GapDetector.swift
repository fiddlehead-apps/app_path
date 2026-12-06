import Domain
import Foundation

/// Step 4 of "Timeline builder": periods with no usable data.
struct GapDetector {
    let config: TimelineConfig

    /// Gaps from status events (recording paused, permission revoked), whatever their length.
    /// Status events before the window are included so an open pause still counts.
    func statusGaps(_ input: TimelineInput) -> [GapDraft] {
        var gaps: [GapDraft] = []
        var pausedAt: Date?, revokedAt: Date?
        for event in input.status.sorted(by: { $0.time < $1.time }) {
            switch event.kind {
            case .recordingPaused: pausedAt = pausedAt ?? event.time
            case .recordingResumed:
                if let s = pausedAt { gaps.append(GapDraft(start: s, end: event.time, reason: .recordingPaused)) }
                pausedAt = nil
            case .permissionRevoked: revokedAt = revokedAt ?? event.time
            case .permissionRestored:
                if let s = revokedAt { gaps.append(GapDraft(start: s, end: event.time, reason: .permissionRevoked)) }
                revokedAt = nil
            }
        }
        if let s = pausedAt { gaps.append(GapDraft(start: s, end: input.now, reason: .recordingPaused)) }
        if let s = revokedAt { gaps.append(GapDraft(start: s, end: input.now, reason: .permissionRevoked)) }
        return gaps.compactMap { g in
            guard let r = TimeRange(start: g.start, end: g.end).clamped(to: input.window) else { return nil }
            return GapDraft(start: r.start, end: r.end, reason: g.reason)
        }
    }

    /// Stretches inside `interval` longer than the threshold without a location point.
    /// `locationMissing` when motion data exists in the stretch, otherwise `noData`.
    func dataGaps(in interval: TimeRange, input: TimelineInput) -> [GapDraft] {
        let times = input.points.map(\.time) + input.visitEvents.flatMap { [$0.arrival, $0.departure].compactMap { $0 } }
        let inside = times.filter { interval.contains($0) }.sorted()
        let marks = [interval.start] + inside + [interval.end]
        var gaps: [GapDraft] = []
        for (a, b) in zip(marks, marks.dropFirst()) where b.timeIntervalSince(a) > config.gapThreshold {
            let hasMotion = input.motion.contains { $0.start > a && $0.start < b }
            gaps.append(GapDraft(start: a, end: b, reason: hasMotion ? .locationMissing : .noData))
        }
        return gaps
    }
}
