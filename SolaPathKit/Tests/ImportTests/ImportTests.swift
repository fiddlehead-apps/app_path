import Domain
import Foundation
import Store
import Testing
@testable import Import

private func fixture(_ name: String) throws -> URL {
    try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
}

private struct Now: TimeSource { var now: Date }
private let later = ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z")!

private func service(coverage: Date? = nil) async throws -> (ImportService, StoreWriter, StoreReader) {
    let c = try StoreContainer.inMemory()
    let w = StoreWriter(container: c, clock: Now(now: later))
    if let coverage { try await w.setDate(.rawCoverageStart, coverage) }
    return (ImportService(writer: w, clock: Now(now: later), batchSize: 2), w, StoreReader(container: c))
}

@Suite struct ScannerTests {
    @Test func findsKeysAndSkipsNestedValues() throws {
        let data = Data(#"{"a": [1, {"b": "x]}\"y"}], "semanticSegments": [ {"k": 1}, {"k": [2, 3]} ], "z": null}"#.utf8)
        let s = JSONStreamScanner(data: data)
        #expect(s.root == .object)
        let keys = try s.topLevelKeys()
        #expect(keys.map(\.key) == ["a", "semanticSegments", "z"])
        var cursor = s.elements(in: keys[1].range)
        var all: [String] = []
        while true {
            let batch = try cursor.next(limit: 1)
            if batch.isEmpty { break }
            all += batch.map { String(decoding: $0.0, as: UTF8.self) }
        }
        #expect(all == [#"{"k": 1}"#, #"{"k": [2, 3]}"#])
    }

    @Test func emptyArrayAndMalformedInput() throws {
        var c = JSONStreamScanner(data: Data("[]".utf8)).elements()
        #expect(try c.next().isEmpty)
        var bad = JSONStreamScanner(data: Data("[{\"a\": 1".utf8)).elements()
        #expect(throws: JSONStreamScanner.ScanError.self) { try bad.next() }
    }
}

@Suite struct AdapterTests {
    @Test func parsesBothCoordinateStyles() {
        #expect(TimelineExportAdapter.parseCoordinate("48.1371°, 11.5754°") == Coordinate(latitude: 48.1371, longitude: 11.5754))
        #expect(TimelineExportAdapter.parseCoordinate("geo:51.5074,-0.1278") == Coordinate(latitude: 51.5074, longitude: -0.1278))
        #expect(TimelineExportAdapter.parseCoordinate("nonsense") == nil)
    }

    @Test func timeZoneComesFromTheOffset() throws {
        let (_, tz) = try #require(TimelineExportAdapter.parseTime("2024-05-01T08:00:00.000+02:00"))
        #expect(tz.secondsFromGMT() == 7200)
    }

    @Test func modeMappingCoversEveryListedType() {
        let expected: [String: TransportMode] = [
            "WALKING": .walk, "RUNNING": .run, "CYCLING": .cycle, "IN_PASSENGER_VEHICLE": .automotive,
            "IN_VEHICLE": .automotive, "IN_ROAD_VEHICLE": .automotive, "IN_TAXI": .automotive,
            "MOTORCYCLING": .automotive, "IN_BUS": .bus, "IN_RAIL_VEHICLE": .train, "IN_TRAIN": .train,
            "IN_SUBWAY": .subway, "IN_TRAM": .tram, "IN_FERRY": .ferry, "FLYING": .flight, "STILL": .unknown,
            "UNKNOWN_ACTIVITY_TYPE": .unknown, "in passenger vehicle": .automotive, "walking": .walk,
            "HOVERBOARD": .other,
        ]
        for (type, mode) in expected { #expect(GoogleModeMapping.mode(for: type) == mode, "\(type)") }
    }
}

@Suite struct ImportServiceTests {
    @Test func importsTheAndroidStructure() async throws {
        let (svc, _, r) = try await service()
        let report = try await svc.importFile(at: try fixture("segments_small"), progress: { _ in })
        #expect(report.visitsCreated == 2 && report.legsCreated == 2)
        #expect(report.skippedInvalid == 1)
        #expect(report.homeSuggestion == Coordinate(latitude: 48.1371, longitude: 11.5754))
        #expect(report.workSuggestion == Coordinate(latitude: 48.15, longitude: 11.58))
        let legs = try await r.legs(in: nil)
        #expect(legs.map(\.mode).sorted { $0.rawValue < $1.rawValue } == [.other, .subway])
        #expect(legs.first { $0.mode == .subway }?.distance == 1530.5)
        let visits = try await r.visits(in: nil)
        #expect(visits.allSatisfy { $0.source == .imported && TimeZone(identifier: $0.timeZoneID)?.secondsFromGMT() == 7200 })
    }

    @Test func importsTheIPhoneStructure() async throws {
        let (svc, _, _) = try await service()
        let report = try await svc.importFile(at: try fixture("iphone_small"), progress: { _ in })
        #expect(report.visitsCreated == 1 && report.legsCreated == 1 && report.skippedInvalid == 0)
    }

    @Test func reimportAddsNothing() async throws {
        let (svc, _, r) = try await service()
        _ = try await svc.importFile(at: try fixture("segments_small"), progress: { _ in })
        let again = try await svc.importFile(at: try fixture("segments_small"), progress: { _ in })
        #expect(again.visitsCreated == 0 && again.legsCreated == 0)
        #expect(try await r.visits(in: nil).count == 2)
    }

    @Test func skipsHistoryThisPhoneRecorded() async throws {
        // This phone started recording during the office visit: everything that ends after that is skipped.
        let coverage = ISO8601DateFormatter().date(from: "2024-05-01T12:00:00+02:00")!
        let (svc, _, _) = try await service(coverage: coverage)
        let report = try await svc.importFile(at: try fixture("segments_small"), progress: { _ in })
        #expect(report.visitsCreated == 1 && report.legsCreated == 1 && report.skippedRecent == 2)
    }

    @Test func rejectsOtherStructuresAndZips() async throws {
        let (svc, _, _) = try await service()
        await #expect(throws: ImportError.unsupportedStructure) {
            _ = try await svc.importFile(at: try fixture("records_unsupported"), progress: { _ in })
        }
        await #expect(throws: ImportError.isArchive) {
            _ = try await svc.importFile(at: URL(filePath: "/tmp/takeout.zip"), progress: { _ in })
        }
    }
}
