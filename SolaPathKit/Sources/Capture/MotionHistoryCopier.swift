import Domain
import Foundation
import Store
#if os(iOS)
import CoreMotion

/// Copies CoreMotion activity history (kept by iOS for 7 days) and per-interval pedometer data into raw rows,
/// from the `motionCopiedUntil` watermark. A pipeline stage, so it runs within the pass's budget.
public struct MotionCopyStage: PipelineStage {
    public let name = "motion"
    let writer: StoreWriter

    public init(writer: StoreWriter) {
        self.writer = writer
    }

    public static var isAuthorized: Bool { CMMotionActivityManager.authorizationStatus() == .authorized }

    /// Triggers the Motion & Fitness prompt with a tiny query.
    public static func requestPermission() async -> Bool {
        guard CMMotionActivityManager.isActivityAvailable() else { return false }
        let manager = CMMotionActivityManager()
        let now = Date()
        return await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: now.addingTimeInterval(-60), to: now, to: .main) { _, error in
                cont.resume(returning: error == nil)
            }
        }
    }

    public func run(_ context: StageContext) async throws {
        guard CMMotionActivityManager.isActivityAvailable(), Self.isAuthorized else { return }
        let now = context.now
        let from = max(try await writer.date(.motionCopiedUntil) ?? .distantPast, now.addingTimeInterval(-7 * 86400))
        let activities = await Self.activities(from: from, to: now)
        guard !activities.isEmpty else { return }
        var trace = RawTrace(motion: activities)
        // Pedometer data for each walking or running interval.
        let sorted = activities.sorted { $0.start < $1.start }
        for (i, m) in sorted.enumerated() where m.type == .walking || m.type == .running {
            let end = i + 1 < sorted.count ? sorted[i + 1].start : now
            guard end.timeIntervalSince(m.start) >= 60, context.hasTime() else { continue }
            if let steps = await Self.steps(from: m.start, to: end) { trace.steps.append(steps) }
        }
        try await writer.append(trace)
        // The last activity may still be running; copy it again next time (its ID is stable).
        try await writer.setDate(.motionCopiedUntil, sorted.last?.start ?? now)
    }

    static func activities(from: Date, to: Date) async -> [RawMotion] {
        let manager = CMMotionActivityManager()
        return await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: from, to: to, to: OperationQueue()) { acts, _ in
                let mapped = (acts ?? []).map { a -> RawMotion in
                    let type = MotionMapping.type(automotive: a.automotive, cycling: a.cycling, running: a.running,
                                                  walking: a.walking, stationary: a.stationary)
                    let confidence: Confidence = switch a.confidence {
                    case .high: .high
                    case .medium: .medium
                    default: .low
                    }
                    return RawMotion(id: MotionMapping.id(start: a.startDate, type: type), start: a.startDate,
                                     type: type, confidence: confidence)
                }
                cont.resume(returning: mapped)
            }
        }
    }

    static func steps(from: Date, to: Date) async -> RawSteps? {
        guard CMPedometer.isStepCountingAvailable() else { return nil }
        let pedometer = CMPedometer()
        return await withCheckedContinuation { cont in
            pedometer.queryPedometerData(from: from, to: to) { data, _ in
                guard let data else { return cont.resume(returning: nil) }
                cont.resume(returning: RawSteps(id: MotionMapping.stepsID(start: from, end: to), start: from, end: to,
                                                steps: data.numberOfSteps.intValue,
                                                distance: data.distance?.doubleValue))
            }
        }
    }
}
#endif
