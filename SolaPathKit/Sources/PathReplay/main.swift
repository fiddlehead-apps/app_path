import Domain
import Enrichment
import Foundation
import Timeline

// path-replay: runs raw traces through the timeline builder and prints what it found.
//
//   swift run --package-path SolaPathKit path-replay <trace.json> [--expected <expected.json>]
//   swift run --package-path SolaPathKit path-replay --all <dir>
//
// A trace is the Diagnostics raw-trace export (RawTrace JSON). An expected file lists visits
// ([{"start","end"}]) and legs ([{"start","end","mode"}]) with ISO 8601 times, plus an optional
// "baseline" with the minimum visit recall and mode accuracy. Exit code 1 when a measure is below its baseline.

struct Expected: Decodable {
    struct Span: Decodable { var start: Date; var end: Date; var mode: String? }
    struct Baseline: Decodable { var visitRecall: Double; var modeAccuracy: Double }
    var visits: [Span]
    var legs: [Span]
    var baseline: Baseline?
}

let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601

func replay(_ traceURL: URL, expectedURL: URL?) throws -> Bool {
    let trace = try decoder.decode(RawTrace.self, from: Data(contentsOf: traceURL))
    let times = trace.points.map(\.time) + trace.visits.compactMap { $0.arrival ?? $0.departure } + trace.motion.map(\.start)
    guard let first = times.min(), let last = times.max() else {
        print("\(traceURL.lastPathComponent): empty trace")
        return true
    }
    let input = TimelineInput(window: TimeRange(start: first, end: last), now: last, points: trace.points,
                              visitEvents: trace.visits, motion: trace.motion, status: trace.status)
    let out = TimelineBuilder().build(input)
    print("\(traceURL.lastPathComponent): \(out.visits.count) visits, \(out.legs.count) legs, \(out.gaps.count) gaps")
    for leg in out.legs.sorted(by: { $0.start < $1.start }) {
        print("  \(leg.start.formatted(date: .omitted, time: .shortened))–\(leg.end.formatted(date: .omitted, time: .shortened)) "
              + "\(leg.mode.rawValue) \(Int(pathLength(leg.path))) m")
    }
    guard let expectedURL else { return true }
    let expected = try decoder.decode(Expected.self, from: Data(contentsOf: expectedURL))
    // A visit is found when a built visit overlaps it by half or more and both ends are within 10 minutes.
    let found = expected.visits.filter { e in
        out.visits.contains { v in
            let r = TimeRange(start: v.start, end: v.end ?? last)
            return overlapRatio(r, TimeRange(start: e.start, end: e.end)) >= 0.5
        }
    }
    let onTime = expected.visits.filter { e in
        out.visits.contains { abs($0.start.timeIntervalSince(e.start)) <= 600 && abs(($0.end ?? last).timeIntervalSince(e.end)) <= 600 }
    }
    let modeHits = expected.legs.filter { e in
        out.legs.contains { overlapRatio(TimeRange(start: $0.start, end: $0.end), TimeRange(start: e.start, end: e.end)) >= 0.5
            && $0.mode.rawValue == e.mode }
    }
    let recall = Double(found.count) / Double(max(1, expected.visits.count))
    let timing = Double(onTime.count) / Double(max(1, found.count))
    let modes = Double(modeHits.count) / Double(max(1, expected.legs.count))
    print(String(format: "  visit recall %.0f%%, on time %.0f%%, mode accuracy %.0f%%", recall * 100, timing * 100, modes * 100))
    if let b = expected.baseline, recall < b.visitRecall || modes < b.modeAccuracy {
        print("  REGRESSION: below baseline (recall \(b.visitRecall), modes \(b.modeAccuracy))")
        return false
    }
    return true
}

var args = Array(CommandLine.arguments.dropFirst())
var ok = true
if args.first == "--all", args.count == 2 {
    let dir = URL(filePath: args[1])
    let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasSuffix(".trace.json") }.sorted { $0.path < $1.path }
    for f in files {
        let expected = URL(filePath: f.path.replacingOccurrences(of: ".trace.json", with: ".expected.json"))
        ok = try replay(f, expectedURL: FileManager.default.fileExists(atPath: expected.path) ? expected : nil) && ok
    }
} else if let trace = args.first {
    var expected: URL?
    if let i = args.firstIndex(of: "--expected"), i + 1 < args.count { expected = URL(filePath: args[i + 1]) }
    ok = try replay(URL(filePath: trace), expectedURL: expected)
} else {
    print("usage: path-replay <trace.json> [--expected <expected.json>] | --all <dir>")
    exit(2)
}
exit(ok ? 0 : 1)
