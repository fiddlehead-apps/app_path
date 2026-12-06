import Domain
import Foundation
import Store
import Synchronization

/// Events recorded before the first unlock after a reboot ("Before the first unlock").
/// Each event is one JSON line in `prebuffer.jsonl`, which has no file protection. Each line carries the
/// UUID that becomes the raw row's `id`, so draining twice creates no duplicates.
public final class PreUnlockBuffer: Sendable {
    public static let fileName = "prebuffer.jsonl"
    static let drainingName = "prebuffer-draining.jsonl"

    enum Line: Codable {
        case point(RawPoint)
        case visit(RawVisit)
        case status(RawStatus)
    }

    let directory: URL
    private let lock = Mutex(())

    public init(directory: URL = UnprotectedFiles.directory()) {
        self.directory = directory
    }

    var fileURL: URL { directory.appending(path: Self.fileName) }
    var drainingURL: URL { directory.appending(path: Self.drainingName) }

    public func append(_ trace: RawTrace) throws {
        let lines = trace.points.map(Line.point) + trace.visits.map(Line.visit) + trace.status.map(Line.status)
        guard !lines.isEmpty else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var data = Data()
        for line in lines {
            data.append(try encoder.encode(line))
            data.append(0x0A)
        }
        try lock.withLock { _ in
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try Data().write(to: fileURL, options: .noFileProtection)
                var url = fileURL
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try url.setResourceValues(values)
            }
            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        }
    }

    public var hasPendingEvents: Bool {
        FileManager.default.fileExists(atPath: fileURL.path) || FileManager.default.fileExists(atPath: drainingURL.path)
    }

    /// Drain steps: rename, insert (IDs that exist are replaced with the same content), save, delete.
    /// A crash at any step leaves either the file or the saved rows, never duplicates.
    public func drain(into writer: StoreWriter) async throws {
        let fm = FileManager.default
        try lock.withLock { _ in
            if fm.fileExists(atPath: fileURL.path) && !fm.fileExists(atPath: drainingURL.path) {
                try fm.moveItem(at: fileURL, to: drainingURL)
            }
        }
        guard fm.fileExists(atPath: drainingURL.path) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var trace = RawTrace()
        let content = try Data(contentsOf: drainingURL)
        for line in content.split(separator: 0x0A) where !line.isEmpty {
            switch try? decoder.decode(Line.self, from: Data(line)) {
            case .point(let p): trace.points.append(p)
            case .visit(let v): trace.visits.append(v)
            case .status(let s): trace.status.append(s)
            case nil: continue  // a torn last line from a crash mid-write
            }
        }
        try await writer.append(trace)
        try fm.removeItem(at: drainingURL)
        // Events appended while draining went to a new file; the next drain picks them up.
    }
}

/// The buffer-drain pipeline stage (provided by Capture, run first in every pass).
public struct BufferDrainStage: PipelineStage {
    public let name = "drain"
    let buffer: PreUnlockBuffer
    let writer: StoreWriter

    public init(buffer: PreUnlockBuffer, writer: StoreWriter) {
        self.buffer = buffer
        self.writer = writer
    }

    public func run(_ context: StageContext) async throws {
        guard buffer.hasPendingEvents else { return }
        try await buffer.drain(into: writer)
    }
}
