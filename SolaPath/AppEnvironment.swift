import Capture
import Domain
import Enrichment
import Foundation
import Import
import Notifications
import Pipeline
import SolaPathUI
import StoreKit
import Store
import SwiftData
import UIKit

/// Creates every concrete type and injects it as its service protocol ("Wiring rule").
/// The only place that knows all modules.
@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let settings = AppSettings()
    let buffer = PreUnlockBuffer()
    let protectedData = ProtectedDataState()
    private(set) var container: ModelContainer?
    private(set) var writer: StoreWriter?
    private(set) var runner: PipelineRunner?
    private(set) var model: AppModel?
    private(set) var capture: LocationCapture!
    private var backgroundTasks: BackgroundTasks?
    private var metrics: MetricsCollector?
    let permissions = PermissionCenter()

    var backgroundTaskPrefix: String {
        Bundle.main.object(forInfoDictionaryKey: "SolaBackgroundTaskPrefix") as? String ?? "eu.fiddlehead.sola.path"
    }

    private init() {
        let sink = CaptureSink(
            record: { trace in await AppEnvironment.record(trace) },
            wake: { reason in await AppEnvironment.shared.runner?.requestRun(reason: reason) })
        capture = LocationCapture(sink: sink)
        permissions.capture = capture
    }

    /// Raw events go to the store once it can be read, otherwise to the pre-unlock buffer.
    nonisolated static func record(_ trace: RawTrace) async {
        let writer = await MainActor.run { AppEnvironment.shared.writer }
        if let writer, StoreContainer.isReadable() {
            _ = try? await writer.append(trace)
        } else {
            try? await MainActor.run { try AppEnvironment.shared.buffer.append(trace) }
        }
    }

    /// The startup order from "Capture": capture first (it can run before the store opens), then background
    /// tasks, then the store and the pipeline once protected data is readable.
    func launch() {
        capture.start()
        // Background tasks must be registered before launch finishes; the runner is looked up when one runs.
        let tasks = BackgroundTasks(prefix: backgroundTaskPrefix) {
            await MainActor.run {
                AppEnvironment.shared.openStoreIfPossible()
                return AppEnvironment.shared.runner
            }
        }
        tasks.register()
        backgroundTasks = tasks
        openStoreIfPossible()
    }

    func openStoreIfPossible() {
        guard container == nil, StoreContainer.isReadable() else { return }
        do {
            let container = try StoreContainer.open()
            self.container = container
            build(container)
        } catch {
            NSLog("SolaPath: store failed to open: \(error)")
        }
    }

    private func build(_ container: ModelContainer) {
        let changes = ChangeHub()
        let writer = StoreWriter(container: container, changes: changes)
        let reader = StoreReader(container: container)
        self.writer = writer
        let health = HealthKitDistance()
        let limiter = RateLimiter()
        let network = NetworkMonitor()
        let geocoder = MapKitGeocoder()
        let settings = self.settings
        let queue = JobQueue(writer: writer, geocoder: geocoder, placeNames: MapKitPlaceNames(),
                             distances: DistanceCalculator(health: health), network: network, limiter: limiter,
                             businessNames: { settings.businessNames },
                             healthAvailable: { [protectedData] in protectedData.isAvailable })
        let timeline = TimelineStage(writer: writer)
        let scheduler = NotificationScheduler(writer: writer)
        permissions.scheduler = scheduler
        permissions.health = health
        let runner = PipelineRunner(
            writer: writer,
            stages: [BufferDrainStage(buffer: buffer, writer: writer), MotionCopyStage(writer: writer), timeline,
                     PlaceStage(writer: writer), GeocodeStage(queue: queue), DistanceStage(queue: queue),
                     NotificationStage(writer: writer, reader: reader, scheduler: scheduler, settings: settings)],
            processingStages: [RetentionStage(writer: writer)],
            protectedData: protectedData)
        self.runner = runner
        metrics = MetricsCollector(writer: writer)

        let capture = self.capture!
        let diagnostics = DiagnosticsService(
            writer: writer, timeline: timeline, geocoder: geocoder,
            captureProblems: { await MainActor.run { capture.problems() + PermissionCenter.motionProblems() } },
            captureConfig: { CaptureConfig.load(from: UnprotectedFiles.directory()) })
        let importer = ImportService(writer: writer)
        model = AppModel(
            reader: reader, writer: writer, pipeline: runner, importer: importer, permissions: permissions,
            status: diagnostics,
            diagnostics: DiagnosticsActions(
                wakes: { await diagnostics.wakes() }, jobErrors: { await diagnostics.jobErrors() },
                importHistory: { await diagnostics.importHistory() },
                retryFailedJobs: { try await diagnostics.retryFailedJobs() },
                rawTrace: { try await diagnostics.rawTraceJSON($0) }, rebuild: { try await diagnostics.rebuild($0) },
                geocoderProbe: { await diagnostics.geocoderProbe(range: $0) }),
            capture: CaptureControls(
                config: { CaptureConfig.load(from: UnprotectedFiles.directory()) },
                setPaused: { capture.setPaused($0) }, setPolicy: { capture.setSamplingPolicy($0) }),
            settings: settings, isTestBuild: Self.isDebug)
        #if !DEBUG
        // TestFlight builds show Diagnostics too; AppTransaction knows the environment.
        Task { [weak model] in
            if case .verified(let t) = try? await AppTransaction.shared, t.environment == .sandbox {
                model?.isTestBuild = true
            }
        }
        #endif
        #if DEBUG
        // Screenshots: `-tab places|stats|settings` opens that tab.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count {
            switch args[i + 1] {
            case "places": model?.selectedTab = .places
            case "stats": model?.selectedTab = .stats
            case "settings": model?.selectedTab = .settings
            default: break
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-demoData") {
            Task { await DemoData.seed(writer: writer, reader: reader) { await runner.runAndWait(reason: .diagnostics) } }
        }
        #endif
    }

    func protectedDataBecameAvailable() {
        protectedData.update()
        let wasClosed = container == nil
        openStoreIfPossible()
        if wasClosed, let runner {
            backgroundTasks?.schedule()
            Task { await runner.requestRun(reason: .protectedDataAvailable) }
        }
    }

    func appBecameActive() {
        protectedData.update()
        openStoreIfPossible()
        backgroundTasks?.schedule()
        Task { await runner?.requestRun(reason: .appOpened) }
    }

    static var isDebug: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}

/// Whether files with `completeUntilFirstUserAuthentication` protection are readable (the sentinel check).
final class ProtectedDataState: ProtectedDataSignal, @unchecked Sendable {
    private let lock = NSLock()
    private var available = StoreContainer.isReadable()

    var isAvailable: Bool { lock.withLock { available } }

    func update() {
        let readable = StoreContainer.isReadable()
        lock.withLock { available = readable }
    }
}
