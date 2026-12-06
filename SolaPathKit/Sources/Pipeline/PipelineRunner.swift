import Domain
import Foundation
import Store

/// Runs the stages in order, one pass at a time ("Pipeline"). A request during a pass causes exactly one
/// follow-up pass. Wake passes share one 10-second budget across all stages; processing passes run until
/// cancelled. Each pass is logged to `WakeLog`.
public actor PipelineRunner: PipelineTriggering {
    public static let wakeBudget: TimeInterval = 10

    let writer: StoreWriter
    let stages: [any PipelineStage]
    let processingStages: [any PipelineStage]
    let protectedData: any ProtectedDataSignal
    let clock: any TimeSource

    private var running = false
    private var followUp: RunReason?
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []
    public private(set) var lastErrors: [String] = []

    public init(writer: StoreWriter, stages: [any PipelineStage], processingStages: [any PipelineStage] = [],
                protectedData: any ProtectedDataSignal = AlwaysAvailable(), clock: any TimeSource = SystemTime()) {
        self.writer = writer
        self.stages = stages
        self.processingStages = processingStages
        self.protectedData = protectedData
        self.clock = clock
    }

    public func requestRun(reason: RunReason) async {
        if running {
            // A processing request upgrades the follow-up pass.
            followUp = (followUp?.isProcessing == true) ? followUp : reason
            return
        }
        running = true
        var next: RunReason? = reason
        while let current = next {
            await runPass(current)
            next = followUp
            followUp = nil
        }
        running = false
        let waiters = idleWaiters
        idleWaiters.removeAll()
        for w in waiters { w.resume() }
    }

    /// Runs a pass for `reason` and returns when no pass is running (background tasks wait on this).
    public func runAndWait(reason: RunReason) async {
        await requestRun(reason: reason)
        if running { await withCheckedContinuation { idleWaiters.append($0) } }
    }

    public var isRunning: Bool { running }

    func runPass(_ reason: RunReason) async {
        // Before the first unlock, passes do nothing (the store can't be opened).
        guard protectedData.isAvailable else { return }
        let start = clock.now
        let context = StageContext(reason: reason, now: start,
                                   deadline: reason.isProcessing ? nil : start.addingTimeInterval(Self.wakeBudget))
        var results: [String] = []
        var errors: [String] = []
        for stage in stages + (reason.isProcessing ? processingStages : []) {
            guard context.hasTime(clock) else {
                results.append("\(stage.name): skipped (budget)")
                continue
            }
            do {
                try await stage.run(context)
                results.append(stage.name)
            } catch is CancellationError {
                results.append("\(stage.name): cancelled")
                break
            } catch {
                errors.append("\(stage.name): \(error)")
                results.append("\(stage.name): failed")
            }
        }
        lastErrors = errors
        try? await writer.logWake(reason: reason.rawValue, start: start,
                                  result: errors.isEmpty ? "ok" : errors.joined(separator: "; "))
    }
}
