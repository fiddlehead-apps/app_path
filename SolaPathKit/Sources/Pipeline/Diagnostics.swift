import Domain
import Enrichment
import Foundation
import Store

/// Status and Diagnostics ("Screens"): what the Status screen shows, the raw-trace export,
/// the geocoder probe (phase 1) and the range rebuild.
public struct DiagnosticsService: StatusProviding {
    let writer: StoreWriter
    let timeline: TimelineStage
    let geocoder: any ReverseGeocoder
    let captureProblems: @Sendable () async -> [String]
    let captureConfig: @Sendable () -> CaptureConfig

    public init(writer: StoreWriter, timeline: TimelineStage, geocoder: any ReverseGeocoder,
                captureProblems: @escaping @Sendable () async -> [String],
                captureConfig: @escaping @Sendable () -> CaptureConfig) {
        self.writer = writer
        self.timeline = timeline
        self.geocoder = geocoder
        self.captureProblems = captureProblems
        self.captureConfig = captureConfig
    }

    public func status() async -> RecordingStatus {
        let problems = await captureProblems()
        let config = captureConfig()
        let counts = (try? await writer.pendingJobCounts()) ?? (geocode: 0, distance: 0)
        return RecordingStatus(
            isRecording: problems.isEmpty && !config.recordingPaused, isPaused: config.recordingPaused,
            problems: problems, lastWake: await writer.date(.lastWake), lastPass: await writer.date(.lastTimelinePass),
            pendingGeocodes: counts.geocode, pendingDistances: counts.distance, samplingPolicy: config.samplingPolicy)
    }

    public func wakes() async -> [WakeEntry] { (try? await writer.recentWakes()) ?? [] }

    public func jobErrors() async -> [String] { (try? await writer.jobErrors()) ?? [] }

    public func importHistory() async -> [String] { (try? await writer.importHistory()) ?? [] }

    public func retryFailedJobs() async throws { try await writer.retryFailedJobs() }

    /// The raw data of a range as JSON, in the format `PathReplay` reads. Contains coordinates.
    public func rawTraceJSON(_ range: TimeRange) async throws -> Data {
        let trace = try await writer.rawTrace(in: range)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(trace)
    }

    public func rebuild(_ range: TimeRange) async throws {
        try await timeline.rebuild(range: range, now: Date())
    }

    /// Phase 1 geocoder probe: up to `count` coordinates from recorded visit events, geocoded with the
    /// fixed locale, one per second. Returns a report of which fields were filled.
    public func geocoderProbe(count: Int = 50, range: TimeRange) async -> String {
        let trace = (try? await writer.rawTrace(in: range)) ?? RawTrace()
        var coords: [Coordinate] = []
        for v in trace.visits where !coords.contains(where: { $0.distance(to: v.coordinate) < 200 }) {
            coords.append(v.coordinate)
            if coords.count >= count { break }
        }
        var lines = ["coordinates: \(coords.count)"]
        var filled = (address: 0, city: 0, context: 0, country: 0)
        for c in coords {
            do {
                let r = try await geocoder.geocode(c, locale: JobQueue.fixedLocale)
                if r?.address != nil { filled.address += 1 }
                if r?.cityName != nil { filled.city += 1 }
                if r?.cityWithContext != nil { filled.context += 1 }
                if r?.countryCode != nil { filled.country += 1 }
                lines.append("\(r?.cityWithContext ?? "–") | \(r?.cityName ?? "–") | \(r?.countryCode ?? "–")")
            } catch {
                lines.append("error: \(error)")
            }
            try? await Task.sleep(for: .seconds(1))
        }
        lines.insert("filled: address \(filled.address), cityName \(filled.city), cityWithContext \(filled.context), "
            + "country \(filled.country)", at: 1)
        return lines.joined(separator: "\n")
    }
}
