import Domain
import Foundation
import Testing
@testable import Stats

private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

@Suite struct StatsRangeTests {
    @Test func visitsBelongToTheLocalDayTheyStart() {
        // Berlin calendar, week of Mon 2 March 2026.
        let cal = Calendar.isoWeek(in: TimeZone(identifier: "Europe/Berlin")!)
        let week = StatsRange.week(containing: date("2026-03-04T12:00:00Z"), calendar: cal)
        // Sunday 23:30 in New York (EDT) is Monday 04:30 in Berlin, but counts for Sunday (its own day).
        let ny = TimeZone(identifier: "America/New_York")!
        #expect(week.contains(date("2026-03-09T03:30:00Z"), ny))
        #expect(!week.contains(date("2026-03-09T03:30:00Z"), TimeZone(identifier: "Europe/Berlin")!))
        #expect(week.contains(date("2026-03-02T00:30:00+01:00"), TimeZone(identifier: "Europe/Berlin")!))
    }

    @Test func summaryCountsDistinctValuesAndNewCities() {
        let lisbon = CityInfo(id: UUID(), key: "pt|lisbon", displayName: "Lisbon", countryCode: "PT")
        func place(_ c: CityInfo) -> PlaceInfo {
            PlaceInfo(id: UUID(), name: "P", systemName: nil, userName: nil, kind: .other,
                      centre: Coordinate(latitude: 1, longitude: 1), radius: 75, city: c, countryCode: c.countryCode,
                      poiCategory: nil, googlePlaceID: nil, residents: [], isAwaitingName: false)
        }
        let p = place(lisbon)
        let anna = PersonInfo(id: UUID(), displayName: "Anna")
        let v1 = VisitItem(id: UUID(), start: date("2026-03-03T10:00:00Z"), end: date("2026-03-03T11:00:00Z"),
                           timeZoneID: "UTC", centre: p.centre, place: p, source: .native, people: [anna],
                           isEdited: false)
        var v2 = v1
        v2.id = UUID()
        v2.start = date("2026-03-04T10:00:00Z")
        let leg = LegItem(id: UUID(), start: v1.start, end: v1.start, timeZoneID: "UTC", mode: .train,
                          detectedMode: .automotive, confidence: .high, distance: 12_000, distanceMethod: .pathLength,
                          path: [], source: .native, fromVisitID: nil, toVisitID: nil, isEdited: true)
        let range = StatsRange.week(containing: v1.start, calendar: .isoWeek(in: .gmt))
        let s = StatsSummary.make(visits: [v1, v2], legs: [leg], allVisits: [v1, v2], range: range)
        #expect(s.places == 1 && s.cities == [lisbon] && s.countries == ["PT"])
        #expect(s.newCities == [lisbon])
        #expect(s.people[anna] == 2)
        #expect(s.topMode == .train && s.totalDistance == 12_000)
    }
}
