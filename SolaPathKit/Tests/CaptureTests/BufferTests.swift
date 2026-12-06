import Domain
import Foundation
import Store
import Testing
@testable import Capture

@Suite struct PreUnlockBufferTests {
    func makeBuffer() -> (PreUnlockBuffer, URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "buffer-\(UUID().uuidString)")
        return (PreUnlockBuffer(directory: dir), dir)
    }

    func trace(_ n: Int) -> RawTrace {
        RawTrace(points: (0..<n).map {
            RawPoint(time: Date(timeIntervalSince1970: 1_700_000_000 + Double($0) * 60),
                     coordinate: Coordinate(latitude: 52.5, longitude: 13.4), accuracy: 20, source: .significantChange,
                     timeZoneID: "UTC")
        }, status: [RawStatus(time: Date(timeIntervalSince1970: 1_700_000_000), kind: .permissionRestored)])
    }

    @Test func drainInsertsEverythingOnceAndDeletesTheFile() async throws {
        let (buffer, _) = makeBuffer()
        let writer = StoreWriter(container: try StoreContainer.inMemory())
        try buffer.append(trace(3))
        try buffer.append(trace(3))  // new IDs each time: 6 points in all
        #expect(buffer.hasPendingEvents)
        try await buffer.drain(into: writer)
        #expect(!buffer.hasPendingEvents)
        #expect(try await writer.rawCounts().points == 6)
    }

    @Test func crashAfterRenameOrAfterSaveCreatesNoDuplicates() async throws {
        let (buffer, dir) = makeBuffer()
        let writer = StoreWriter(container: try StoreContainer.inMemory())
        try buffer.append(trace(4))
        // Crash after the rename: the draining file is still there and is picked up next time.
        try FileManager.default.moveItem(at: dir.appending(path: PreUnlockBuffer.fileName),
                                         to: dir.appending(path: "prebuffer-draining.jsonl"))
        let draining = try Data(contentsOf: dir.appending(path: "prebuffer-draining.jsonl"))
        try await buffer.drain(into: writer)
        // Crash after the save but before the delete: the same lines are drained again.
        try draining.write(to: dir.appending(path: "prebuffer-draining.jsonl"))
        try await buffer.drain(into: writer)
        #expect(try await writer.rawCounts().points == 4)
    }

    @Test func tornLastLineIsSkipped() async throws {
        let (buffer, dir) = makeBuffer()
        let writer = StoreWriter(container: try StoreContainer.inMemory())
        try buffer.append(trace(2))
        let handle = try FileHandle(forWritingTo: dir.appending(path: PreUnlockBuffer.fileName))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"point\":{\"id\":".utf8))
        try handle.close()
        try await buffer.drain(into: writer)
        #expect(try await writer.rawCounts().points == 2)
    }

    @Test func motionIDsAreStable() {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(MotionMapping.id(start: t, type: .walking) == MotionMapping.id(start: t, type: .walking))
        #expect(MotionMapping.type(automotive: true, cycling: true, running: false, walking: true, stationary: false)
            == .automotive)
        #expect(MotionMapping.type(automotive: false, cycling: false, running: false, walking: false, stationary: false)
            == .unknown)
    }
}
