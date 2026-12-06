#if DEBUG
import Domain
import Foundation
import Store

/// Invented sample data for the simulator and screenshots: launch with `-demoData`.
/// It writes raw events (visit events and motion) for the last week and lets the pipeline build the
/// timeline, so it exercises the same path as a real phone. Debug builds only.
enum DemoData {
    static func seed(writer: StoreWriter, reader: StoreReader, run: @Sendable () async -> Void) async {
        guard (try? await writer.date(.rawCoverageStart)) == nil else { return }
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        func at(_ day: Int, _ hour: Double) -> Date {
            cal.date(byAdding: .day, value: day, to: today)!.addingTimeInterval(hour * 3600)
        }
        let home = Coordinate(latitude: 52.5300, longitude: 13.4120)
        let cafe = Coordinate(latitude: 52.5352, longitude: 13.4210)
        let office = Coordinate(latitude: 52.5070, longitude: 13.3890)
        let anna = Coordinate(latitude: 52.4930, longitude: 13.4330)
        let tz = TimeZone.current.identifier
        var trace = RawTrace()

        func stay(_ c: Coordinate, _ a: Date, _ d: Date?) {
            guard a < now else { return }
            let dep = d.flatMap { $0 < now ? $0 : nil }
            trace.visits.append(RawVisit(arrival: a, departure: dep, coordinate: c, accuracy: 25, timeZoneID: tz,
                                         receivedAt: dep ?? a))
            trace.points.append(RawPoint(time: a, coordinate: c, accuracy: 25, source: .visitArrival, timeZoneID: tz))
        }
        func move(_ t: Date, _ type: MotionType) {
            guard t < now else { return }
            trace.motion.append(RawMotion(start: t, type: type, confidence: .high))
        }
        func via(_ t: Date, _ lat: Double, _ lon: Double) {
            guard t < now else { return }
            trace.points.append(RawPoint(time: t, coordinate: Coordinate(latitude: lat, longitude: lon), accuracy: 60,
                                         source: .significantChange, timeZoneID: tz))
        }
        stay(home, at(-7, 20), at(-6, 8))
        for d in -6...0 {
            move(at(d, 0), .stationary)
            if d > -6 { stay(home, at(d - 1, 18.5), at(d, 8)) }
            move(at(d, 8), .walking)
            via(at(d, 8.1), 52.533, 13.417)
            stay(cafe, at(d, 8.25), at(d, 9))
            move(at(d, 8.25), .stationary)
            move(at(d, 9), d % 2 == 0 ? .automotive : .cycling)
            via(at(d, 9.2), 52.52, 13.40)
            stay(office, at(d, 9.5), at(d, 17.5))
            move(at(d, 9.5), .stationary)
            if d == -2 {
                move(at(d, 17.5), .cycling)
                via(at(d, 17.8), 52.50, 13.41)
                stay(anna, at(d, 18.2), at(d, 22))
                move(at(d, 18.2), .stationary)
                move(at(d, 22), .automotive)
                stay(home, at(d, 22.5), at(d + 1, 8))
                move(at(d, 22.5), .stationary)
            } else {
                move(at(d, 17.5), .automotive)
                via(at(d, 17.7), 52.515, 13.40)
                move(at(d, 18.5), .stationary)
            }
        }
        try? await writer.append(trace)
        await run()
        // Home, work and a friend, as the user would set them.
        _ = try? await writer.setHome(at: home)
        await run()
        let places = (try? await reader.places()) ?? []
        func nearest(_ c: Coordinate) -> PlaceInfo? { places.min { $0.centre.distance(to: c) < $1.centre.distance(to: c) } }
        if let officePlace = nearest(office) { try? await writer.setPlaceKind(officePlace.id, kind: .work) }
        // Invented names, so screenshots show no real businesses.
        if let cafePlace = nearest(cafe) { try? await writer.renamePlace(cafePlace.id, name: "Café Kastanie") }
        let visits = (try? await reader.visits(in: nil)) ?? []
        if let annaVisit = visits.first(where: { $0.centre.distance(to: anna) < 100 }), let place = annaVisit.place,
           let person = try? await writer.createPerson(name: "Anna Example", contactIdentifier: nil) {
            try? await writer.tag(visit: annaVisit.id, person: person.id)
            try? await writer.setFriendPlace(place: place.id, person: person.id, isFriendPlace: true)
            try? await writer.renamePlace(place.id, name: "Anna's flat")
        }
    }
}
#endif
