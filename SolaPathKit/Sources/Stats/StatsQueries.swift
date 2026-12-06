import Domain
import Foundation
import Store

/// "Statistics": everything is computed on demand from the effective timeline. No stored summaries.
/// Each visit belongs to the local day (in its own time zone) on which it starts; each leg's distance
/// to the local day on which the leg starts.
public struct StatsQueries: Sendable {
    let reader: StoreReader

    public init(reader: StoreReader) {
        self.reader = reader
    }

    public func summary(range: StatsRange, now: Date = Date()) async throws -> StatsSummary {
        let fetchRange = range.fetchRange
        let visits = try await reader.visits(in: fetchRange, now: now).filter { range.contains($0.start, $0.timeZone) }
        let legs = try await reader.legs(in: fetchRange, now: now).filter { range.contains($0.start, $0.timeZone) }
        let allVisits = range.isAllTime ? visits : try await reader.visits(in: nil, now: now)
        return StatsSummary.make(visits: visits, legs: legs, allVisits: allVisits, range: range)
    }

    /// The numbers for the weekly recap: the ISO week (Monday 00:00 to Sunday 23:59) containing `date`.
    public func recap(weekContaining date: Date, calendar: Calendar = .isoWeek(), now: Date = Date()) async throws
        -> StatsSummary {
        try await summary(range: .week(containing: date, calendar: calendar), now: now)
    }

    /// Places with visit counts, for the Places screen.
    public func placeSummaries(now: Date = Date()) async throws -> [PlaceSummary] {
        let visits = try await reader.visits(in: nil, now: now)
        var byPlace: [UUID: PlaceSummary] = [:]
        for v in visits {
            guard let p = v.place else { continue }
            var s = byPlace[p.id] ?? PlaceSummary(place: p, visits: 0, lastVisit: v.start, totalTime: 0)
            s.visits += 1
            s.lastVisit = max(s.lastVisit, v.start)
            s.totalTime += v.range(now: now).duration
            byPlace[p.id] = s
        }
        return byPlace.values.sorted { $0.visits != $1.visits ? $0.visits > $1.visits : $0.lastVisit > $1.lastVisit }
    }
}

/// A period on the calendar, compared against each item's local wall-clock time.
public struct StatsRange: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable { case week, month, year, all }

    public var kind: Kind
    /// Local wall-clock bounds in `calendar`'s time zone. `nil` for all time.
    public var start: Date?
    public var end: Date?
    public var calendar: Calendar

    public var isAllTime: Bool { kind == .all }

    public static func all(calendar: Calendar = .isoWeek()) -> StatsRange {
        StatsRange(kind: .all, start: nil, end: nil, calendar: calendar)
    }

    public static func week(containing date: Date, calendar: Calendar = .isoWeek()) -> StatsRange {
        let interval = calendar.dateInterval(of: .weekOfYear, for: date)!
        return StatsRange(kind: .week, start: interval.start, end: interval.end, calendar: calendar)
    }

    public static func period(_ kind: Kind, containing date: Date, calendar: Calendar = .isoWeek()) -> StatsRange {
        let component: Calendar.Component
        switch kind {
        case .week: component = .weekOfYear
        case .month: component = .month
        case .year: component = .year
        case .all: return .all(calendar: calendar)
        }
        let interval = calendar.dateInterval(of: component, for: date)!
        return StatsRange(kind: kind, start: interval.start, end: interval.end, calendar: calendar)
    }

    /// The UTC range to fetch: the local bounds widened by a day for time-zone differences.
    var fetchRange: TimeRange? {
        guard let start, let end else { return nil }
        return TimeRange(start: start.addingTimeInterval(-86400), end: end.addingTimeInterval(86400))
    }

    /// Whether an item that starts at `date` in `zone` falls in this range, by its local wall-clock time.
    public func contains(_ date: Date, _ zone: TimeZone) -> Bool {
        guard let start, let end else { return true }
        let wall = date.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: date)
            - calendar.timeZone.secondsFromGMT(for: date)))
        return wall >= start && wall < end
    }
}

public struct PlaceSummary: Sendable, Hashable, Identifiable {
    public var place: PlaceInfo
    public var visits: Int
    public var lastVisit: Date
    public var totalTime: TimeInterval
    public var id: UUID { place.id }
}

public struct StatsSummary: Sendable, Hashable {
    public var visitCount: Int
    public var places: Int
    public var cities: [CityInfo]
    public var countries: [String]
    public var newCities: [CityInfo]
    public var distanceByMode: [TransportMode: Double]
    public var people: [PersonInfo: Int]
    public var topPlaces: [(PlaceInfo, Int)]

    public var totalDistance: Double { distanceByMode.values.reduce(0, +) }
    public var topMode: TransportMode? { distanceByMode.filter { $0.value > 0 }.max { $0.value < $1.value }?.key }

    public static func == (a: StatsSummary, b: StatsSummary) -> Bool {
        a.visitCount == b.visitCount && a.places == b.places && a.cities == b.cities && a.countries == b.countries
            && a.newCities == b.newCities && a.distanceByMode == b.distanceByMode && a.people == b.people
    }

    public func hash(into h: inout Hasher) {
        h.combine(visitCount)
        h.combine(places)
    }

    public static func make(visits: [VisitItem], legs: [LegItem], allVisits: [VisitItem], range: StatsRange) -> StatsSummary {
        var placeCounts: [UUID: (PlaceInfo, Int)] = [:]
        var cities: [UUID: CityInfo] = [:]
        var countries: Set<String> = []
        var people: [PersonInfo: Int] = [:]
        for v in visits {
            if let p = v.place {
                placeCounts[p.id, default: (p, 0)].1 += 1
                if let c = p.city { cities[c.id] = c }
                if let cc = p.countryCode { countries.insert(cc) }
            }
            for person in v.people { people[person, default: 0] += 1 }
        }
        var distance: [TransportMode: Double] = [:]
        for l in legs { distance[l.mode, default: 0] += l.distance ?? 0 }

        // A city is new when its first-ever visit falls in this range.
        var firstVisit: [UUID: Date] = [:]
        for v in allVisits {
            guard let c = v.place?.city else { continue }
            firstVisit[c.id] = min(firstVisit[c.id] ?? v.start, v.start)
        }
        let newCities = range.isAllTime ? [] : cities.values.filter { c in
            guard let first = firstVisit[c.id] else { return false }
            let zone = visits.first { $0.place?.city?.id == c.id }?.timeZone ?? range.calendar.timeZone
            return range.contains(first, zone)
        }
        return StatsSummary(
            visitCount: visits.count, places: placeCounts.count,
            cities: cities.values.sorted { $0.displayName < $1.displayName }, countries: countries.sorted(),
            newCities: newCities.sorted { $0.displayName < $1.displayName }, distanceByMode: distance, people: people,
            topPlaces: placeCounts.values.sorted { $0.1 > $1.1 }.prefix(10).map { ($0.0, $0.1) })
    }
}
