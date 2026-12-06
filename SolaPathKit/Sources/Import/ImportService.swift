import Domain
import Foundation
import Store

/// Imports a Google Timeline export ("Google import"). Implements `ImportControlling`.
public final class ImportService: ImportControlling, Sendable {
    let writer: StoreWriter
    let clock: any TimeSource
    let batchSize: Int

    public init(writer: StoreWriter, clock: any TimeSource = SystemTime(), batchSize: Int = 500) {
        self.writer = writer
        self.clock = clock
        self.batchSize = batchSize
    }

    public func importFile(at url: URL, progress: @escaping @Sendable (ImportProgress) -> Void)
        async throws(ImportError) -> ImportReport {
        if url.pathExtension.lowercased() == "zip" { throw .isArchive }
        let started = clock.now
        // Copy into our own temporary folder before reading (the picked file may be security-scoped).
        let copy = FileManager.default.temporaryDirectory.appending(path: "import-\(UUID().uuidString).json")
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try FileManager.default.copyItem(at: url, to: copy)
        } catch {
            throw .unreadable(error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: copy) }

        let data: Data
        do {
            data = try Data(contentsOf: copy, options: .alwaysMapped)
        } catch {
            throw .unreadable(error.localizedDescription)
        }
        if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) { throw .isArchive }  // "PK": a zip with a .json name

        var report = ImportReport(fileName: url.lastPathComponent)
        do {
            try await run(data: data, report: &report, progress: progress)
        } catch let error as ImportError {
            try? await writer.recordImport(report, fileSize: data.count, startedAt: started, result: "\(error)")
            throw error
        } catch {
            try? await writer.recordImport(report, fileSize: data.count, startedAt: started, result: "\(error)")
            throw .unreadable("\(error)")
        }
        try? await writer.recordImport(report, fileSize: data.count, startedAt: started, result: "ok")
        return report
    }

    /// Imports from bytes already in memory (tests, and the file path above).
    func run(data: Data, report: inout ImportReport, progress: @escaping @Sendable (ImportProgress) -> Void)
        async throws {
        let scanner = JSONStreamScanner(data: data)
        var arrayRange: Range<Int>?
        switch scanner.root {
        case .array:
            arrayRange = nil
        case .object:
            let keys = try scanner.topLevelKeys()
            guard let segments = keys.first(where: { $0.key == "semanticSegments" }) else {
                throw ImportError.unsupportedStructure  // legacy Takeout, Records.json, anything else
            }
            arrayRange = segments.range
            if let profile = keys.first(where: { $0.key == "userLocationProfile" }) {
                for hint in TimelineExportAdapter.frequentPlaces(scanner.slice(profile.range)) {
                    if hint.kind == .home, report.homeSuggestion == nil { report.homeSuggestion = hint.coordinate }
                    if hint.kind == .work, report.workSuggestion == nil { report.workSuggestion = hint.coordinate }
                }
            }
        case .other:
            throw ImportError.unsupportedStructure
        }

        // Only history before this phone started recording (fix for B1). Before any recording: now.
        let cutoff = try await writer.date(.rawCoverageStart) ?? clock.now
        var visits: [ImportedVisit] = []
        var legs: [ImportedLeg] = []
        var sawSegment = false
        let total = Double(max(data.count, 1))

        func flush(_ position: Int) async throws {
            guard !visits.isEmpty || !legs.isEmpty else { return }
            let (v, l) = try await writer.upsertImported(visits: visits, legs: legs)
            report.visitsCreated += v
            report.legsCreated += l
            visits.removeAll(keepingCapacity: true)
            legs.removeAll(keepingCapacity: true)
            progress(ImportProgress(fraction: Double(position) / total, visits: report.visitsCreated,
                                    legs: report.legsCreated))
        }

        var cursor = scanner.elements(in: arrayRange)
        while true {
            let batch = try cursor.next()
            if batch.isEmpty { break }
            for (element, end) in batch {
            report.elementsRead += 1
            switch TimelineExportAdapter.decode(element) {
            case .visit(let v, let semantic):
                sawSegment = true
                if v.end > cutoff { report.skippedRecent += 1; continue }
                if let semantic = semantic?.uppercased() {
                    if semantic == "HOME", report.homeSuggestion == nil { report.homeSuggestion = v.centre }
                    if semantic == "WORK", report.workSuggestion == nil { report.workSuggestion = v.centre }
                }
                visits.append(v)
            case .leg(let l):
                sawSegment = true
                if l.end > cutoff { report.skippedRecent += 1; continue }
                legs.append(l)
            case .ignored:
                break
            case .invalid:
                report.skippedInvalid += 1
            }
            if visits.count + legs.count >= batchSize { try await flush(end) }
            }
        }
        try await flush(data.count)
        if !sawSegment && report.elementsRead > 0 && report.skippedInvalid == report.elementsRead {
            throw ImportError.unsupportedStructure
        }
        progress(ImportProgress(fraction: 1, visits: report.visitsCreated, legs: report.legsCreated))
    }
}
