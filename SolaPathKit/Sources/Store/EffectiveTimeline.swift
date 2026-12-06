import Domain
import Foundation
import SwiftData

/// The read layer ("Effective values and change stream"). It joins each computed row with its edit and
/// returns one value per field: the user's if set, otherwise the system's. Merged-away rows and legs
/// that a visit edit now covers are left out; place merges are resolved.
///
/// Its own actor and `ModelContext`, so screens read while the pipeline writes.
public actor StoreReader: ModelActor {
    public nonisolated let modelExecutor: any ModelExecutor
    public nonisolated let modelContainer: ModelContainer

    public init(container: ModelContainer) {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        modelContainer = container
    }

    var context: ModelContext { modelContext }

    // MARK: Lookups

    struct Lookups {
        var visitEdits: [UUID: VisitEdit] = [:]
        var legEdits: [UUID: LegEdit] = [:]
        var placeEdits: [UUID: PlaceEdit] = [:]
        var places: [UUID: Place] = [:]
        var cities: [UUID: CityInfo] = [:]
        var people: [UUID: PersonInfo] = [:]
        var tags: [UUID: [UUID]] = [:]
        var residents: [UUID: [UUID]] = [:]
        var awaitingName: Set<UUID> = []

        func resolvePlace(_ id: UUID?) -> UUID? {
            var current = id
            var seen: Set<UUID> = []
            while let c = current, let next = placeEdits[c]?.mergedIntoPlaceID, !seen.contains(c) {
                seen.insert(c)
                current = next
            }
            return current
        }
    }

    func lookups() throws -> Lookups {
        var l = Lookups()
        for e in try context.fetch(FetchDescriptor<VisitEdit>()) { l.visitEdits[e.id] = e }
        for e in try context.fetch(FetchDescriptor<LegEdit>()) { l.legEdits[e.id] = e }
        for e in try context.fetch(FetchDescriptor<PlaceEdit>()) { l.placeEdits[e.id] = e }
        for p in try context.fetch(FetchDescriptor<Place>()) { l.places[p.id] = p }
        for c in try context.fetch(FetchDescriptor<City>()) { l.cities[c.id] = c.info }
        for p in try context.fetch(FetchDescriptor<Person>(predicate: #Predicate { !$0.isRemoved })) {
            l.people[p.id] = PersonInfo(id: p.id, displayName: p.displayName)
        }
        for t in try context.fetch(FetchDescriptor<VisitPerson>(predicate: #Predicate { !$0.isRemoved })) {
            l.tags[t.visitID, default: []].append(t.personID)
        }
        for r in try context.fetch(FetchDescriptor<PlacePerson>(predicate: #Predicate { !$0.isRemoved })) {
            l.residents[r.placeID, default: []].append(r.personID)
        }
        let pending = JobState.pending.rawValue
        l.awaitingName = Set(try context.fetch(FetchDescriptor<GeocodeJob>(
            predicate: #Predicate { $0.stateRaw == pending })).map(\.placeID))
        return l
    }

    // MARK: Effective values

    func placeInfo(_ id: UUID?, _ l: Lookups) -> PlaceInfo? {
        guard let resolved = l.resolvePlace(id), let p = l.places[resolved] else { return nil }
        let e = l.placeEdits[resolved]
        let city = p.cityID.flatMap { l.cities[$0] }
        return PlaceInfo(
            id: p.id, name: e?.name ?? p.systemName, systemName: p.systemName, userName: e?.name,
            kind: PlaceKind(stored: e?.kindRaw), centre: p.centre, radius: p.radiusMeters, city: city,
            countryCode: p.countryCode ?? city?.countryCode, poiCategory: p.poiCategory,
            googlePlaceID: p.googlePlaceID,
            residents: (l.residents[resolved] ?? []).compactMap { l.people[$0] }.sorted { $0.displayName < $1.displayName },
            isAwaitingName: l.awaitingName.contains(p.id))
    }

    func visitItem(_ v: Visit, _ l: Lookups) -> VisitItem? {
        let e = l.visitEdits[v.id]
        if e?.mergedIntoVisitID != nil || e?.isRemoved == true { return nil }
        let people = Set(l.tags[v.id] ?? []).compactMap { l.people[$0] }.sorted { $0.displayName < $1.displayName }
        return VisitItem(id: v.id, start: e?.startUTC ?? v.startUTC, end: e?.endUTC ?? v.endUTC,
                         timeZoneID: v.timeZoneID, centre: v.centre, place: placeInfo(e?.placeID ?? v.placeID, l),
                         source: v.source, people: people, isEdited: e != nil)
    }

    func legItem(_ leg: Leg, _ l: Lookups) -> LegItem? {
        let e = l.legEdits[leg.id]
        if e?.isRemoved == true { return nil }
        return LegItem(id: leg.id, start: leg.startUTC, end: leg.endUTC, timeZoneID: leg.timeZoneID,
                       mode: e?.modeRaw.map { TransportMode(stored: $0) } ?? leg.mode, detectedMode: leg.mode,
                       confidence: Confidence(stored: leg.modeConfidenceRaw), distance: leg.distanceMeters,
                       distanceMethod: DistanceMethod(stored: leg.distanceMethodRaw), path: leg.pathCoordinates,
                       source: leg.source, fromVisitID: leg.fromVisitID, toVisitID: leg.toVisitID, isEdited: e != nil)
    }

    // MARK: Queries

    /// Effective visits overlapping `range` (all of them when `range` is nil), in time order.
    public func visits(in range: TimeRange?, now: Date = Date()) throws -> [VisitItem] {
        let l = try lookups()
        return try visits(in: range, now: now, l)
    }

    func visits(in range: TimeRange?, now: Date, _ l: Lookups) throws -> [VisitItem] {
        let rows: [Visit]
        if let range {
            // Edits can move a visit's times by a few hours; fetch a margin and filter on effective times.
            let s = range.start.addingTimeInterval(-2 * 86400), e = range.end.addingTimeInterval(86400)
            let rangeStart = range.start.addingTimeInterval(-86400)
            rows = try context.fetch(FetchDescriptor<Visit>(predicate: #Predicate { $0.startUTC < e && $0.startUTC >= s }))
                // Long stays that began earlier: ongoing, or ending in or after the range.
                + context.fetch(FetchDescriptor<Visit>(predicate: #Predicate {
                    $0.startUTC < s && ($0.endUTC == nil || $0.endUTC.flatMap { $0 > rangeStart } == true)
                }))
        } else {
            rows = try context.fetch(FetchDescriptor<Visit>())
        }
        return rows.compactMap { visitItem($0, l) }
            .filter { range == nil || $0.range(now: now).intersects(range!) || $0.start == range!.start }
            .sorted { $0.start < $1.start }
    }

    public func legs(in range: TimeRange?, now: Date = Date()) throws -> [LegItem] {
        let l = try lookups()
        let visits = try visits(in: range.map { TimeRange(start: $0.start.addingTimeInterval(-86400), end: $0.end) },
                                now: now, l)
        return try legs(in: range, visits: visits, l)
    }

    func legs(in range: TimeRange?, visits: [VisitItem], _ l: Lookups) throws -> [LegItem] {
        let rows: [Leg]
        if let range {
            let s = range.start, e = range.end
            rows = try context.fetch(FetchDescriptor<Leg>(predicate: #Predicate { $0.startUTC < e && $0.endUTC > s }))
        } else {
            rows = try context.fetch(FetchDescriptor<Leg>())
        }
        let visitRanges = visits.map { $0.range(now: .distantFuture) }
        return rows.compactMap { legItem($0, l) }.compactMap { leg in
            // Hidden when a visit (after edits) covers it; clipped when a visit overlaps it.
            var r = leg.range
            for v in visitRanges where v.intersects(r) {
                if v.start <= r.start && v.end >= r.end { return nil }
                if v.start <= r.start { r.start = v.end } else if v.end >= r.end { r.end = v.start }
            }
            guard r.duration > 0 else { return nil }
            var clipped = leg
            clipped.start = r.start
            clipped.end = r.end
            return clipped
        }.sorted { $0.start < $1.start }
    }

    public func gaps(in range: TimeRange) throws -> [GapItem] {
        let s = range.start, e = range.end
        return try context.fetch(FetchDescriptor<Gap>(predicate: #Predicate { $0.startUTC < e && $0.endUTC > s },
                                                     sortBy: [SortDescriptor(\.startUTC)]))
            .map { GapItem(id: $0.id, start: $0.startUTC, end: $0.endUTC, reason: GapReason(stored: $0.reasonRaw)) }
    }

    /// Visits, legs and gaps for one range (a day on the Timeline screen), in time order.
    public func items(in range: TimeRange, now: Date = Date()) throws -> [TimelineItem] {
        let l = try lookups()
        let visits = try visits(in: range, now: now, l)
        let legs = try legs(in: range, visits: visits, l)
        let gaps = try gaps(in: range)
        return (visits.map(TimelineItem.visit) + legs.map(TimelineItem.leg) + gaps.map(TimelineItem.gap))
            .sorted { $0.start < $1.start }
    }

    public func visit(_ id: UUID) throws -> VisitItem? {
        var d = FetchDescriptor<Visit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        guard let v = try context.fetch(d).first else { return nil }
        return visitItem(v, try lookups())
    }

    public func leg(_ id: UUID) throws -> LegItem? {
        var d = FetchDescriptor<Leg>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        guard let row = try context.fetch(d).first else { return nil }
        return legItem(row, try lookups())
    }

    /// The effective visits just before and after this one.
    public func neighbours(of id: UUID) throws -> (previous: VisitItem?, next: VisitItem?) {
        guard let v = try visit(id) else { return (nil, nil) }
        let around = try visits(in: TimeRange(start: v.start.addingTimeInterval(-3 * 86400),
                                              end: (v.end ?? v.start).addingTimeInterval(3 * 86400)))
        guard let i = around.firstIndex(where: { $0.id == id }) else { return (nil, nil) }
        return (i > 0 ? around[i - 1] : nil, i + 1 < around.count ? around[i + 1] : nil)
    }

    public func place(_ id: UUID) throws -> PlaceInfo? { placeInfo(id, try lookups()) }

    /// All places that aren't merged into another.
    public func places() throws -> [PlaceInfo] {
        let l = try lookups()
        return l.places.keys.filter { l.placeEdits[$0]?.mergedIntoPlaceID == nil && l.placeEdits[$0]?.isRemoved != true }
            .compactMap { placeInfo($0, l) }
    }

    public func home() throws -> PlaceInfo? {
        let home = PlaceKind.home.rawValue
        var d = FetchDescriptor<PlaceEdit>(predicate: #Predicate { $0.kindRaw == home })
        d.fetchLimit = 1
        guard let e = try context.fetch(d).first else { return nil }
        return try place(e.id)
    }

    public func people() throws -> [PersonInfo] {
        try context.fetch(FetchDescriptor<Person>(predicate: #Predicate { !$0.isRemoved },
                                                  sortBy: [SortDescriptor(\.displayName)]))
            .map { PersonInfo(id: $0.id, displayName: $0.displayName) }
    }

    public func cities() throws -> [CityInfo] {
        try context.fetch(FetchDescriptor<City>(sortBy: [SortDescriptor(\.displayName)])).map(\.info)
    }

    /// The day of the earliest and latest visit, for the date picker.
    public func dateBounds() throws -> TimeRange? {
        var first = FetchDescriptor<Visit>(sortBy: [SortDescriptor(\.startUTC)])
        first.fetchLimit = 1
        var last = FetchDescriptor<Visit>(sortBy: [SortDescriptor(\.startUTC, order: .reverse)])
        last.fetchLimit = 1
        guard let a = try context.fetch(first).first?.startUTC, let b = try context.fetch(last).first?.startUTC else {
            return nil
        }
        return TimeRange(start: a, end: b)
    }
}
