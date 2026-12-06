import Domain
import Foundation
import Stats
import Testing
@testable import Notifications

private let t0 = ISO8601DateFormatter().date(from: "2026-03-02T00:00:00Z")!  // Monday
private func h(_ x: Double) -> Date { t0.addingTimeInterval(x * 3600) }
private let porto = CityInfo(id: UUID(), key: "pt|porto", displayName: "Porto", countryCode: "PT")
private let berlin = CityInfo(id: UUID(), key: "de|berlin", displayName: "Berlin", countryCode: "DE")
private let anna = PersonInfo(id: UUID(), displayName: "Anna")

private func place(_ city: CityInfo, residents: [PersonInfo] = [], id: UUID = UUID(), name: String = "Place") -> PlaceInfo {
    PlaceInfo(id: id, name: name, systemName: nil, userName: nil, kind: .other,
              centre: Coordinate(latitude: 1, longitude: 1), radius: 75, city: city, countryCode: city.countryCode,
              poiCategory: nil, googlePlaceID: nil, residents: residents, isAwaitingName: false)
}

private func visit(_ s: Double, _ e: Double?, _ p: PlaceInfo, source: DataSource = .native) -> VisitItem {
    VisitItem(id: UUID(), start: h(s), end: e.map(h), timeZoneID: "UTC", centre: p.centre, place: p, source: source,
              people: [], isEdited: false)
}

private let home = { () -> PlaceInfo in var p = place(berlin); p.kind = .home; return p }()
private let settings = NotificationPlanner.Settings(newCity: true, friend: true, weeklyRecap: true)
private let planner = NotificationPlanner(texts: NotificationTexts(locale: Locale(identifier: "en_US")))

private func input(_ visits: [VisitItem], now: Double, sent: Set<String> = [], home: PlaceInfo? = home,
                   pending: Bool = false, recap: StatsSummary? = nil) -> NotificationPlanner.Input {
    var cal = Calendar.isoWeek(in: TimeZone(identifier: "UTC")!)
    cal.locale = Locale(identifier: "en_US")
    return NotificationPlanner.Input(now: h(now), allVisits: visits, home: home, alreadySent: sent, settings: settings,
                                     importNamingPending: pending, recap: recap, calendar: cal)
}

@Suite struct CityStayTests {
    @Test func stayEndsAfterTwelveHoursElsewhere() {
        let p = place(porto), b = place(berlin)
        let visits = [visit(0, 2, p), visit(3, 5, p), visit(6, 8, b), visit(30, 32, p), visit(33, 34, b), visit(35, 36, p)]
        let stays = CityStayCounter(visits: visits, now: h(40))
        #expect(stays.stays.filter { $0.cityID == porto.id }.count == 2)
        // Back in Porto 3 hours after leaving: same stay.
        #expect(stays.stay(containing: visits[5].id)?.start == h(30))
    }
}

@Suite struct PlannerTests {
    @Test func firstTimeThenWelcomeBackWithEarlierImportedStays() {
        let p = place(porto)
        let first = planner.plan(input([visit(10, nil, p)], now: 10.5))
        #expect(first.send.map(\.body) == ["First time in Porto."])
        let earlier = [visit(-500, -490, p, source: .imported), visit(-300, -290, p)]
        let again = planner.plan(input(earlier + [visit(10, nil, p)], now: 10.5))
        #expect(again.send.map(\.body) == ["Welcome back to Porto. You've been here 2 times before."])
    }

    @Test func onePerStayAndNotForShortOrImportedOrHomeCity() {
        let p = place(porto)
        let v1 = visit(10, 12, p), v2 = visit(13, nil, p)
        let plan1 = planner.plan(input([v1], now: 12))
        #expect(plan1.send.count == 1)
        let plan2 = planner.plan(input([v1, v2], now: 13.5, sent: Set(plan1.send.map(\.key))))
        #expect(plan2.send.isEmpty)
        #expect(planner.plan(input([visit(10, nil, p)], now: 10.1)).send.isEmpty)               // under 10 minutes
        #expect(planner.plan(input([visit(10, 12, p, source: .imported)], now: 12)).send.isEmpty)
        #expect(planner.plan(input([visit(10, nil, place(berlin))], now: 11)).send.isEmpty)       // home city
    }

    @Test func waitsForHomeAndForImportNaming() {
        let p = place(porto)
        #expect(planner.plan(input([visit(10, nil, p)], now: 11, home: nil)).send.isEmpty)
        #expect(planner.plan(input([visit(10, nil, p)], now: 11, pending: true)).send.isEmpty)
    }

    @Test func friendCountIncludesThisVisitAndImports() {
        let flat = place(berlin, residents: [anna], name: "Anna's flat")
        let visits = [visit(-200, -198, flat, source: .imported), visit(-100, -98, flat), visit(10, nil, flat)]
        let plan = planner.plan(input(visits, now: 11))
        let friend = try? #require(plan.send.first { $0.kind == .friend })
        #expect(friend?.body.hasPrefix("You're at Anna's place again. Last time: ") == true)
        #expect(friend?.body.hasSuffix("3 visits in total.") == true)
    }

    @Test func recapIsScheduledForSundayAtSevenOnlyWithVisits() {
        let summary = StatsSummary.make(visits: [visit(1, 2, place(porto))], legs: [], allVisits: [],
                                        range: .week(containing: h(1), calendar: .isoWeek(in: .gmt)))
        let plan = planner.plan(input([], now: 30, recap: summary))
        #expect(plan.recap?.fireDate.day == 8 && plan.recap?.fireDate.hour == 19)
        #expect(plan.recap?.body == "1 place")
        let empty = StatsSummary.make(visits: [], legs: [], allVisits: [], range: .week(containing: h(1)))
        #expect(planner.plan(input([], now: 30, recap: empty)).recap == nil)
    }

    @Test func germanTexts() {
        let de = NotificationTexts(locale: Locale(identifier: "de_DE"))
        #expect(de.welcomeBack("Porto", times: 1) == "Willkommen zurück in Porto. Du warst schon einmal hier.")
        #expect(de.welcomeBack("Porto", times: 3) == "Willkommen zurück in Porto. Du warst schon 3-mal hier.")
    }

    @Test func cityKeyIsStableWhenTheVisitIsRetimed() {
        let p = place(porto)
        var v = visit(10, nil, p)
        let first = planner.plan(input([v], now: 11)).send.first?.key
        v.start = h(9.5)
        #expect(planner.plan(input([v], now: 11)).send.first?.key == first)
    }
}
