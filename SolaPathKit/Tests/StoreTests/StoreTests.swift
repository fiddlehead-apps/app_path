import Domain
import Foundation
import Testing
@testable import Store

struct FixedTime: TimeSource {
    var now: Date
}

let t0 = ISO8601DateFormatter().date(from: "2026-03-02T00:00:00Z")!
func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
let homeC = Coordinate(latitude: 52.52, longitude: 13.405)
let cafeC = Coordinate(latitude: 52.526, longitude: 13.411)

func makeStore(now: Date = h(100)) throws -> (StoreWriter, StoreReader) {
    let container = try StoreContainer.inMemory()
    return (StoreWriter(container: container, clock: FixedTime(now: now)), StoreReader(container: container))
}

func draftVisit(_ s: Double, _ e: Double?, _ c: Coordinate = homeC, id: UUID = UUID()) -> VisitDraft {
    VisitDraft(id: id, start: h(s), end: e.map(h), centre: c, timeZoneID: "UTC")
}

@Suite struct StoreWriterTests {
    @Test func windowNeverReachesBeforeCoverageAndWidensForLateRows() async throws {
        let (w, _) = try makeStore()
        #expect(try await w.timelineWindow(now: h(100)) == nil)
        try await w.append(RawTrace(points: [RawPoint(time: h(90), coordinate: homeC, accuracy: 20,
                                                      source: .significantChange, timeZoneID: "UTC")]))
        // Coverage starts at 90, so the 48-hour window starts there.
        #expect(try await w.timelineWindow(now: h(100))?.start == h(90))
        try await w.apply(TimelineOutput(), algorithmVersion: 1, window: TimeRange(start: h(90), end: h(100)))
        #expect(try await w.timelineWindow(now: h(200))?.start == h(152))
        // Late motion rows widen the window back to them, but not before coverage.
        try await w.append(RawTrace(motion: [RawMotion(start: h(120), type: .walking, confidence: .high),
                                             RawMotion(start: h(80), type: .walking, confidence: .high)]))
        #expect(try await w.timelineWindow(now: h(200))?.start == h(90))
    }

    @Test func motionBeforeInstallDoesNotSetCoverage() async throws {
        let (w, _) = try makeStore()
        try await w.append(RawTrace(motion: [RawMotion(start: h(10), type: .walking, confidence: .high)]))
        #expect(try await w.date(.rawCoverageStart) == nil)
    }

    @Test func applyRefusesToDeleteImportedOrPinnedRows() async throws {
        let (w, r) = try makeStore()
        let imported = ImportedVisit(start: h(1), end: h(2), centre: homeC, googlePlaceID: "g1", timeZoneID: "UTC")
        _ = try await w.upsertImported(visits: [imported], legs: [])
        var out = TimelineOutput()
        let native = draftVisit(3, 4, cafeC)
        out.visits = [native]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        try await w.tag(visit: native.id, person: try await w.createPerson(name: "Anna", contactIdentifier: nil).id)
        var delete = TimelineOutput()
        delete.deleteVisitIDs = [imported.id, native.id]
        try await w.apply(delete, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        #expect(try await r.visits(in: nil).count == 2)
    }

    @Test func reimportAddsNothing() async throws {
        let (w, _) = try makeStore()
        let v = ImportedVisit(start: h(1), end: h(2), centre: homeC, googlePlaceID: nil, timeZoneID: "UTC")
        let l = ImportedLeg(start: h(2), end: h(3), from: homeC, to: cafeC, mode: .train, distance: 1200, timeZoneID: "UTC")
        let first = try await w.upsertImported(visits: [v], legs: [l])
        let second = try await w.upsertImported(visits: [v], legs: [l])
        #expect(first.visits == 1 && first.legs == 1)
        #expect(second.visits == 0 && second.legs == 0)
    }

    @Test func newLegsGetDistanceJobsAndRelabelRequeues() async throws {
        let (w, r) = try makeStore()
        var out = TimelineOutput()
        let a = draftVisit(1, 2), b = draftVisit(3, 4, cafeC)
        out.visits = [a, b]
        let leg = LegDraft(id: UUID(), start: h(2), end: h(3), fromVisitID: a.id, toVisitID: b.id, mode: .automotive,
                           confidence: .high, path: [homeC, cafeC], timeZoneID: "UTC")
        out.legs = [leg]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        var jobs = try await w.dueDistanceJobs(now: h(100), limit: 10, healthAvailable: true)
        #expect(jobs.map(\.legID) == [leg.id])
        try await w.setDistance(legID: leg.id, meters: 900, method: .pathLength)
        try await w.relabelLeg(leg.id, mode: .train)
        jobs = try await w.dueDistanceJobs(now: h(100), limit: 10, healthAvailable: true)
        #expect(jobs.first?.mode == .train)
        #expect(try await r.leg(leg.id)?.mode == .train)
        #expect(try await r.leg(leg.id)?.detectedMode == .automotive)
    }

    @Test func mergeHidesTheMergedVisitAndCoveredLeg() async throws {
        let (w, r) = try makeStore()
        var out = TimelineOutput()
        let a = draftVisit(1, 2), b = draftVisit(2.5, 4, cafeC)
        out.visits = [a, b]
        out.legs = [LegDraft(id: UUID(), start: h(2), end: h(2.5), fromVisitID: a.id, toVisitID: b.id, mode: .walk,
                             confidence: .high, path: [homeC, cafeC], timeZoneID: "UTC")]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        let person = try await w.createPerson(name: "Ben", contactIdentifier: "c1")
        try await w.tag(visit: b.id, person: person.id)
        try await w.mergeVisit(a.id, with: b.id, effective: (TimeRange(start: h(1), end: h(2)),
                                                             TimeRange(start: h(2.5), end: h(4))))
        let items = try await r.items(in: TimeRange(start: h(0), end: h(10)))
        #expect(items.count == 1)
        guard case .visit(let v) = items.first else { Issue.record("expected a visit"); return }
        #expect(v.id == a.id && v.start == h(1) && v.end == h(4))
        #expect(v.people.map(\.displayName) == ["Ben"])
        // The same contact maps to the same person.
        #expect(try await w.createPerson(name: "Ben B.", contactIdentifier: "c1").id == person.id)
    }

    @Test func onlyOneHome() async throws {
        let (w, r) = try makeStore()
        let p1 = try await w.setHome(at: homeC)
        let p2 = try await w.setHome(at: cafeC)
        #expect(p1 != p2)
        #expect(try await r.home()?.id == p2)
        #expect(try await r.place(p1)?.kind == .other)
        // Setting home again near the same spot reuses the place.
        #expect(try await w.setHome(at: Coordinate(latitude: cafeC.latitude + 0.0001, longitude: cafeC.longitude)) == p2)
    }

    @Test func placeMergeResolves() async throws {
        let (w, r) = try makeStore()
        let p1 = try await w.createPlace(centre: homeC, radius: 75, googlePlaceID: nil, source: .native)
        let p2 = try await w.createPlace(centre: cafeC, radius: 75, googlePlaceID: nil, source: .native)
        try await w.savePlaces()
        var out = TimelineOutput()
        let v = draftVisit(1, 2)
        out.visits = [v]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        try await w.assignPlaces([v.id: p1])
        try await w.renamePlace(p2, name: "Café Anna")
        try await w.mergePlace(p1, into: p2)
        #expect(try await r.visit(v.id)?.place?.name == "Café Anna")
        #expect(try await r.places().map(\.id) == [p2])
    }

    @Test func offlineErrorsDoNotUseUpAttempts() async throws {
        let (w, _) = try makeStore()
        let p = try await w.createPlace(centre: homeC, radius: 75, googlePlaceID: nil, source: .native)
        try await w.savePlaces()
        let job = try #require(try await w.dueGeocodeJobs(now: h(100), limit: 1).first)
        for _ in 0..<20 {
            try await w.rescheduleGeocode(jobID: job.jobID, error: .network, nextAttempt: h(100), maxAttempts: 8)
        }
        #expect(try await w.dueGeocodeJobs(now: h(100), limit: 1).first?.attempts == 0)
        for _ in 0..<8 {
            try await w.rescheduleGeocode(jobID: job.jobID, error: .other("x"), nextAttempt: h(100), maxAttempts: 8)
        }
        #expect(try await w.dueGeocodeJobs(now: h(100), limit: 1).isEmpty)
        _ = p
    }

    @Test func exportContainsEverythingAndGPXIsWellFormed() async throws {
        let (w, r) = try makeStore()
        var out = TimelineOutput()
        let a = draftVisit(1, 2), b = draftVisit(3, 4, cafeC)
        out.visits = [a, b]
        out.legs = [LegDraft(id: UUID(), start: h(2), end: h(3), fromVisitID: a.id, toVisitID: b.id, mode: .walk,
                             confidence: .high, path: [homeC, cafeC], timeZoneID: "UTC")]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(10)))
        let bundle = try await ExportService(reader: r).makeBundle(now: h(100))
        #expect(bundle.visits.count == 2 && bundle.legs.count == 1)
        let json = try ExportService.json(bundle)
        #expect(try JSONSerialization.jsonObject(with: json) is [String: Any])
        let gpx = ExportService.gpx(bundle)
        let parser = XMLParser(data: gpx)
        #expect(parser.parse())
    }

    @Test func retentionDeletesOnlyOldRaw() async throws {
        let (w, _) = try makeStore(now: h(24 * 400))
        try await w.append(RawTrace(points: [
            RawPoint(time: h(1), coordinate: homeC, accuracy: 10, source: .gps, timeZoneID: "UTC"),
            RawPoint(time: h(24 * 399), coordinate: homeC, accuracy: 10, source: .gps, timeZoneID: "UTC"),
        ]))
        try await w.runRetention(now: h(24 * 400))
        #expect(try await w.rawCounts().points == 1)
    }

    @Test func longStaysShowOnEveryDayTheyCover() async throws {
        let (w, r) = try makeStore()
        var out = TimelineOutput()
        let hotel = draftVisit(0, 24 * 5, cafeC)
        out.visits = [hotel]
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(200)))
        let day4 = try await r.items(in: TimeRange(start: h(24 * 3), end: h(24 * 4)))
        #expect(day4.map(\.id) == [hotel.id])
    }

    @Test func retentionMovesTheBuildFloor() async throws {
        let (w, _) = try makeStore(now: h(24 * 400))
        try await w.append(RawTrace(points: [RawPoint(time: h(1), coordinate: homeC, accuracy: 10, source: .gps,
                                                      timeZoneID: "UTC")]))
        #expect(try await w.buildFloor() == h(1))
        try await w.runRetention(now: h(24 * 400))
        // A rebuild may never reach the period whose raw data is gone, or it would delete that history.
        #expect(try await w.buildFloor() == h(24 * 35))
    }
}
