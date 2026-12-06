import Domain
import Foundation
#if os(iOS)
import BackgroundTasks

/// `BGAppRefreshTask` runs a wake pass; `BGProcessingTask` (on power) runs a processing pass.
/// Both are rescheduled at the end of each run.
public final class BackgroundTasks: Sendable {
    let prefix: String
    /// Looked up when a task runs: the store (and so the runner) may open only after the first unlock.
    let runner: @Sendable () async -> PipelineRunner?

    public init(prefix: String, runner: @escaping @Sendable () async -> PipelineRunner?) {
        self.prefix = prefix
        self.runner = runner
    }

    var refreshID: String { "\(prefix).refresh" }
    var processingID: String { "\(prefix).processing" }

    /// Call before the app finishes launching.
    public func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshID, using: nil) { [self] task in
            handle(task, reason: .backgroundRefresh)
        }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: processingID, using: nil) { [self] task in
            handle(task, reason: .processing)
        }
    }

    public func schedule() {
        let refresh = BGAppRefreshTaskRequest(identifier: refreshID)
        refresh.earliestBeginDate = Date(timeIntervalSinceNow: 3600)
        let processing = BGProcessingTaskRequest(identifier: processingID)
        processing.requiresExternalPower = true
        processing.requiresNetworkConnectivity = false
        processing.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        nonisolated(unsafe) let requests: [BGTaskRequest] = [refresh, processing]
        Task {
            for request in requests { try? await BGTaskScheduler.shared.submitTaskRequest(request) }
        }
    }

    private func handle(_ task: BGTask, reason: RunReason) {
        nonisolated(unsafe) let task = task
        let work = Task { [runner] in
            await runner()?.runAndWait(reason: reason)
        }
        task.expirationHandler = { work.cancel() }
        Task { [self] in
            await work.value
            schedule()
            task.setTaskCompleted(success: !work.isCancelled)
        }
    }
}
#endif
