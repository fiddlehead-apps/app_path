import Domain
import Foundation
import Store
import Synchronization
import Testing
import TestSupport
import Timeline
@testable import Pipeline

final class Recorder: Sendable {
    let log = Mutex<[String]>([])
    func add(_ s: String) { log.withLock { $0.append(s) } }
    var entries: [String] { log.withLock { $0 } }
}

struct RecordingStage: PipelineStage {
    let name: String
    let recorder: Recorder
    var delay: Duration = .zero
    func run(_ context: StageContext) async throws {
        recorder.add("\(name):\(context.reason.rawValue)")
        if delay > .zero { try await Task.sleep(for: delay) }
    }
}

@Suite struct PipelineRunnerTests {
    func writer() throws -> StoreWriter { StoreWriter(container: try StoreContainer.inMemory()) }

    @Test func stagesRunInOrderAndProcessingAddsItsStages() async throws {
        let rec = Recorder()
        let runner = PipelineRunner(writer: try writer(),
                                    stages: [RecordingStage(name: "a", recorder: rec), RecordingStage(name: "b", recorder: rec)],
                                    processingStages: [RecordingStage(name: "retention", recorder: rec)])
        await runner.runAndWait(reason: .appOpened)
        await runner.runAndWait(reason: .processing)
        #expect(rec.entries == ["a:appOpened", "b:appOpened", "a:processing", "b:processing", "retention:processing"])
    }

    @Test func requestsDuringAPassCauseExactlyOneFollowUp() async throws {
        let rec = Recorder()
        let runner = PipelineRunner(writer: try writer(),
                                    stages: [RecordingStage(name: "slow", recorder: rec, delay: .milliseconds(200))])
        async let first: Void = runner.requestRun(reason: .locationEvent)
        try await Task.sleep(for: .milliseconds(50))
        for _ in 0..<5 { await runner.requestRun(reason: .userRefresh) }
        await first
        await runner.runAndWait(reason: .userRefresh)
        // The first pass, one follow-up for the five requests, and the final explicit run.
        #expect(rec.entries.count == 3)
    }

    @Test func nothingRunsBeforeFirstUnlock() async throws {
        struct Locked: ProtectedDataSignal { var isAvailable: Bool { false } }
        let rec = Recorder()
        let runner = PipelineRunner(writer: try writer(), stages: [RecordingStage(name: "a", recorder: rec)],
                                    protectedData: Locked())
        await runner.runAndWait(reason: .locationEvent)
        #expect(rec.entries.isEmpty)
    }

    @Test func timelineStageBuildsFromRecordedRaw() async throws {
        let w = try writer()
        let reader = StoreReader(container: w.modelContainer)
        let now = Date()
        let home = Coordinate(latitude: 52.52, longitude: 13.405), cafe = Coordinate(latitude: 52.53, longitude: 13.42)
        try await w.append(RawTrace(
            visits: [RawVisit(arrival: now.addingTimeInterval(-5 * 3600), departure: now.addingTimeInterval(-3 * 3600),
                              coordinate: home, accuracy: 20, timeZoneID: "UTC", receivedAt: now.addingTimeInterval(-3 * 3600)),
                     RawVisit(arrival: now.addingTimeInterval(-2.5 * 3600), departure: nil, coordinate: cafe, accuracy: 20,
                              timeZoneID: "UTC", receivedAt: now.addingTimeInterval(-2.5 * 3600))],
            motion: [RawMotion(start: now.addingTimeInterval(-3 * 3600), type: .walking, confidence: .high),
                     RawMotion(start: now.addingTimeInterval(-2.5 * 3600), type: .stationary, confidence: .high)]))
        let stage = TimelineStage(writer: w)
        try await stage.run(StageContext(reason: .locationEvent, now: now, deadline: nil))
        let items = try await reader.items(in: TimeRange(start: now.addingTimeInterval(-86400), end: now), now: now)
        #expect(items.count == 3)
        // Running again changes nothing.
        try await stage.run(StageContext(reason: .locationEvent, now: now, deadline: nil))
        let again = try await reader.items(in: TimeRange(start: now.addingTimeInterval(-86400), end: now), now: now)
        #expect(again.map(\.id) == items.map(\.id))
    }
}
