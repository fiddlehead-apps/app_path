import Domain
import Foundation
import Store
import Testing
import TestSupport
@testable import Enrichment

private let t0 = ISO8601DateFormatter().date(from: "2026-03-02T00:00:00Z")!
private func h(_ x: Double) -> Date { t0.addingTimeInterval(x * 3600) }
private let a = Coordinate(latitude: 41.1496, longitude: -8.6109)
private let b = Coordinate(latitude: 41.1579, longitude: -8.6291)

private func task(_ mode: TransportMode, path: [Coordinate] = [a, b], source: DataSource = .native,
                  method: DistanceMethod = .none, current: Double? = nil) -> DistanceTask {
    DistanceTask(legID: UUID(), range: TimeRange(start: h(1), end: h(2)), mode: mode, path: path, source: source,
                 attempts: 0, needsHealth: false, currentDistance: current, currentMethod: method)
}

@Suite struct DistanceTests {
    @Test func walkingPrefersHealthThenPedometerThenPath() async {
        let withHealth = DistanceCalculator(health: FakeHealth(walking: 1234))
        #expect(await withHealth.distance(for: task(.walk), steps: [])! == (1234, .health))
        let noHealth = DistanceCalculator(health: FakeHealth())
        // One pedometer interval half inside the leg: half its distance counts.
        let steps = [RawSteps(start: h(1.5), end: h(2.5), steps: 2000, distance: 1600)]
        let ped = await noHealth.distance(for: task(.walk), steps: steps)!
        #expect(ped.method == .pedometer && abs(ped.meters! - 800) < 0.001)
        let path = await noHealth.distance(for: task(.walk), steps: [])!
        #expect(path.method == .pathLength && abs(path.meters! - a.distance(to: b)) < 0.001)
    }

    @Test func vehicleAndUserModesAndFlight() async {
        let calc = DistanceCalculator(health: nil)
        let len = a.distance(to: b)
        #expect(abs(await calc.distance(for: task(.automotive), steps: [])!.meters! - len * 1.2) < 0.01)
        let mid = Coordinate(latitude: 41.155, longitude: -8.62)
        let train = await calc.distance(for: task(.train, path: [a, mid, b]), steps: [])!
        #expect(train.method == .pathLength)
        let trainStraight = await calc.distance(for: task(.train), steps: [])!
        #expect(trainStraight.method == .greatCircle && abs(trainStraight.meters! - len * 1.2) < 0.01)
        #expect(await calc.distance(for: task(.flight, path: [a, mid, b]), steps: [])!.method == .greatCircle)
        #expect(await calc.distance(for: task(.cycle), steps: [])!.meters! > len)
    }

    @Test func importedGoogleDistanceIsKept() async {
        let calc = DistanceCalculator(health: nil)
        #expect(await calc.distance(for: task(.train, source: .imported, method: .google, current: 5000), steps: []) == nil)
    }
}

@Suite struct CityKeyTests {
    @Test func keysIgnoreCaseAccentsAndPunctuation() {
        #expect(CityKey.make(countryCode: "PT", city: "Porto") == "pt|porto")
        #expect(CityKey.make(countryCode: "US", city: "Cupertino, CA") == "us|cupertino ca")
        #expect(CityKey.make(countryCode: "DE", city: "München") == CityKey.make(countryCode: "de", city: "MUNCHEN"))
    }
}

@Suite struct RateLimiterTests {
    @Test func throttleDoublesAndResetsAfterTwentySuccesses() async throws {
        let clock = ManualClock(t0)
        let limiter = RateLimiter(now: { clock.now }, sleep: { clock.advance($0) })
        #expect(await limiter.delay == 1)
        await limiter.reportThrottled()
        #expect(await limiter.delay == 2)
        await limiter.reportThrottled()
        await limiter.reportThrottled()
        #expect(await limiter.delay == 8)
        for _ in 0..<12 { await limiter.reportThrottled() }
        #expect(await limiter.delay == 600)
        for _ in 0..<19 { await limiter.reportSuccess() }
        #expect(await limiter.delay == 600)
        await limiter.reportSuccess()
        #expect(await limiter.delay == 1)
    }

    @Test func acquireSpacesRequests() async throws {
        let clock = ManualClock(t0)
        let limiter = RateLimiter(now: { clock.now }, sleep: { clock.advance($0) })
        for _ in 0..<5 { try await limiter.acquire() }
        #expect(abs(clock.now.timeIntervalSince(t0) - 4) < 0.001)
    }
}

@Suite struct PlaceAndJobTests {
    func store(_ clock: ManualClock) throws -> (StoreWriter, StoreReader) {
        let c = try StoreContainer.inMemory()
        return (StoreWriter(container: c, clock: clock), StoreReader(container: c))
    }

    func addVisits(_ w: StoreWriter, _ visits: [(Double, Double, Coordinate)]) async throws -> [UUID] {
        var out = TimelineOutput()
        out.visits = visits.map { VisitDraft(id: UUID(), start: h($0.0), end: h($0.1), centre: $0.2, timeZoneID: "UTC") }
        try await w.apply(out, algorithmVersion: 1, window: TimeRange(start: h(0), end: h(100)))
        return out.visits.map(\.id)
    }

    @Test func visitsNearbyShareAPlaceAndGoogleIDsGroup() async throws {
        let clock = ManualClock(h(100))
        let (w, r) = try store(clock)
        let near = Coordinate(latitude: a.latitude + 0.0002, longitude: a.longitude)
        let ids = try await addVisits(w, [(1, 2, a), (3, 4, near), (5, 6, b)])
        _ = try await w.upsertImported(visits: [
            ImportedVisit(start: h(10), end: h(11), centre: Coordinate(latitude: 41.2, longitude: -8.7),
                          googlePlaceID: "G1", timeZoneID: "UTC"),
            ImportedVisit(start: h(12), end: h(13), centre: Coordinate(latitude: 41.2005, longitude: -8.7),
                          googlePlaceID: "G1", timeZoneID: "UTC"),
        ], legs: [])
        let assigned = try await PlaceMatcher(writer: w).run()
        #expect(assigned == 5)
        let v0 = try await r.visit(ids[0])?.place?.id
        let v1 = try await r.visit(ids[1])?.place?.id
        let v2 = try await r.visit(ids[2])?.place?.id
        #expect(v0 != nil && v0 == v1)
        #expect(v2 != v0)
        #expect(try await r.places().count == 3)
        // Native places are geocoded first.
        #expect(try await w.dueGeocodeJobs(now: h(100), limit: 10).count == 3)
    }

    func queue(_ w: StoreWriter, _ clock: ManualClock, geocoder: FakeGeocoder, network: FakeNetwork = FakeNetwork(),
               poi: POIResult? = nil) -> JobQueue {
        JobQueue(writer: w, geocoder: geocoder, placeNames: FakePlaceNames(poi), distances: DistanceCalculator(health: nil),
                 network: network, limiter: RateLimiter(now: { clock.now }, sleep: { clock.advance($0) }),
                 businessNames: { true }, healthAvailable: { true }, clock: clock,
                 displayLocale: Locale(identifier: "de_DE"))
    }

    @Test func geocodingNamesPlacesAndCreatesOneCity() async throws {
        let clock = ManualClock(h(100))
        let (w, r) = try store(clock)
        _ = try await addVisits(w, [(1, 2, a), (3, 4, b)])
        try await PlaceMatcher(writer: w).run()
        let geocoder = FakeGeocoder.porto()
        let poi = POIResult(name: "Café Majestic", category: "MKPOICategoryCafe", identifier: "X", coordinate: a)
        let done = try await queue(w, clock, geocoder: geocoder, poi: poi)
            .runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil))
        #expect(done == 2)
        let cities = try await r.cities()
        #expect(cities.map(\.key) == ["pt|porto"])
        #expect(try await r.places().allSatisfy { $0.name == "Café Majestic" && $0.city?.id == cities[0].id })
        // Two fixed-locale requests, plus one in the device language for the one new city.
        #expect(geocoder.locales.filter { $0 == "de_DE" }.count == 1)
    }

    @Test func offlineQueuePausesWithoutUsingAttempts() async throws {
        let clock = ManualClock(h(100))
        let (w, _) = try store(clock)
        _ = try await addVisits(w, [(1, 2, a)])
        try await PlaceMatcher(writer: w).run()
        let network = FakeNetwork(online: false)
        let geocoder = FakeGeocoder.porto()
        let q = queue(w, clock, geocoder: geocoder, network: network)
        for _ in 0..<30 {
            _ = try await q.runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil))
            clock.advance(600)
        }
        #expect(geocoder.callCount == 0)
        // Transport errors while "online" don't use up attempts either.
        network.set(true)
        let failing = FakeGeocoder { _, _ throws(GeocodeError) in throw .network }
        let q2 = queue(w, clock, geocoder: failing, network: network)
        for _ in 0..<30 {
            _ = try await q2.runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil))
            clock.advance(120)
        }
        #expect(try await w.dueGeocodeJobs(now: clock.now, limit: 1).first?.attempts == 0)
        // Back online with a working geocoder: the place gets its name.
        #expect(try await queue(w, clock, geocoder: geocoder, network: network)
            .runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil)) == 1)
    }

    @Test func realErrorsGiveUpAfterEightAttempts() async throws {
        let clock = ManualClock(h(100))
        let (w, _) = try store(clock)
        _ = try await addVisits(w, [(1, 2, a)])
        try await PlaceMatcher(writer: w).run()
        let failing = FakeGeocoder { _, _ throws(GeocodeError) in throw .other("bad") }
        let q = queue(w, clock, geocoder: failing)
        for _ in 0..<40 {
            _ = try await q.runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil))
            clock.advance(700)
        }
        #expect(failing.callCount == JobQueue.maxAttempts)
        #expect(try await w.pendingJobCounts().geocode == 0)
    }

    @Test func noAddressMeansUnnamedPlace() async throws {
        let clock = ManualClock(h(100))
        let (w, r) = try store(clock)
        _ = try await addVisits(w, [(1, 2, a)])
        try await PlaceMatcher(writer: w).run()
        _ = try await queue(w, clock, geocoder: FakeGeocoder { _, _ in nil })
            .runGeocodes(StageContext(reason: .processing, now: clock.now, deadline: nil))
        let place = try #require(try await r.places().first)
        #expect(place.name == nil && !place.isAwaitingName)
    }
}
