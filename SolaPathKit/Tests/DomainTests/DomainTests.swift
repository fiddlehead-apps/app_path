import Foundation
import Testing
@testable import Domain

@Suite struct DomainTests {
    @Test func uuidV5IsStableAndVersioned() {
        let a = StableID.v5("hello"), b = StableID.v5("hello")
        #expect(a == b)
        #expect(a != StableID.v5("hello!"))
        // RFC 9562 test vector: DNS namespace, "www.example.com".
        let dns = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
        #expect(StableID.v5("www.example.com", namespace: dns).uuidString.lowercased()
            == "2ed6657d-e927-568b-95e1-2665a8aea6a2")
    }

    @Test func overlapRatioUsesTheShorterInterval() {
        let t = Date(timeIntervalSince1970: 0)
        let a = TimeRange(start: t, end: t.addingTimeInterval(100))
        let b = TimeRange(start: t.addingTimeInterval(50), end: t.addingTimeInterval(1000))
        #expect(overlapRatio(a, b) == 0.5)
        #expect(overlapRatio(a, TimeRange(start: t.addingTimeInterval(200), end: t.addingTimeInterval(300))) == 0)
    }

    @Test func polylineRoundTripAndThinning() {
        let pts = (0..<1200).map { Coordinate(latitude: 48 + Double($0) * 0.0001, longitude: 11 - Double($0) * 0.00007) }
        let decoded = Polyline.decode(Polyline.encode(pts))
        #expect(decoded.count == Polyline.maxPoints)
        #expect(abs(decoded.first!.latitude - 48) < 1e-5 && abs(decoded.last!.latitude - pts.last!.latitude) < 1e-5)
        let few = [Coordinate(latitude: -33.8688, longitude: 151.2093), Coordinate(latitude: 51.5074, longitude: -0.1278)]
        let back = Polyline.decode(Polyline.encode(few))
        #expect(zip(few, back).allSatisfy { abs($0.latitude - $1.latitude) < 1e-5 && abs($0.longitude - $1.longitude) < 1e-5 })
    }

    @Test func unknownStoredValuesFallBack() {
        #expect(TransportMode(stored: "hovercraft") == .unknown)
        #expect(TransportMode(stored: nil) == .unknown)
        #expect(DataSource(stored: "garbled") == .imported)  // never deletable by the builder
        #expect(TransportMode(stored: "train") == .train)
    }

    @Test func greatCircleDistance() {
        let berlin = Coordinate(latitude: 52.52, longitude: 13.405), munich = Coordinate(latitude: 48.137, longitude: 11.575)
        #expect(abs(berlin.distance(to: munich) - 504_000) < 3000)
    }
}
