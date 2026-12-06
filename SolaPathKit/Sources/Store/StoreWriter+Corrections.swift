import Domain
import Foundation
import SwiftData

// The user's corrections ("Corrections" table). Every change is an edit record or a tag row;
// computed rows are never changed here. There is no delete in v1 (decision A4).

public enum MergeDirection: String, Sendable {
    case previous, next
}

public enum CorrectionError: Error, Sendable {
    case notFound
    case noNeighbour
    case invalidTimes
}

extension StoreWriter {
    func visitEdit(_ id: UUID) throws -> VisitEdit {
        var d = FetchDescriptor<VisitEdit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let e = try context.fetch(d).first { return e }
        let e = VisitEdit(id: id, modifiedAt: clock.now)
        context.insert(e)
        return e
    }

    func legEdit(_ id: UUID) throws -> LegEdit {
        var d = FetchDescriptor<LegEdit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let e = try context.fetch(d).first { return e }
        let e = LegEdit(id: id, modifiedAt: clock.now)
        context.insert(e)
        return e
    }

    func placeEdit(_ id: UUID) throws -> PlaceEdit {
        var d = FetchDescriptor<PlaceEdit>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let e = try context.fetch(d).first { return e }
        let e = PlaceEdit(id: id, modifiedAt: clock.now)
        context.insert(e)
        return e
    }

    // MARK: Visits

    public func setVisitTimes(_ id: UUID, start: Date, end: Date?) throws {
        if let end, end <= start { throw CorrectionError.invalidTimes }
        guard let v = try visit(id) else { throw CorrectionError.notFound }
        let e = try visitEdit(id)
        e.startUTC = start == v.startUTC ? nil : start
        e.endUTC = end == v.endUTC ? nil : end
        e.modifiedAt = clock.now
        try save([.edits, .timeline])
    }

    public func setVisitPlace(_ id: UUID, placeID: UUID) throws {
        guard try visit(id) != nil else { throw CorrectionError.notFound }
        let e = try visitEdit(id)
        e.placeID = placeID
        e.modifiedAt = clock.now
        try save([.edits, .timeline, .places])
    }

    /// Merges a visit with its neighbour. `neighbourID` is the effective previous or next visit,
    /// as the reader reports it. The earlier visit survives; its edit gets the combined times.
    public func mergeVisit(_ id: UUID, with neighbourID: UUID, effective: (TimeRange, TimeRange)) throws {
        let (mine, theirs) = effective
        let survivor = mine.start <= theirs.start ? id : neighbourID
        let mergedAway = survivor == id ? neighbourID : id
        let start = min(mine.start, theirs.start)
        let end = max(mine.end, theirs.end)
        let s = try visitEdit(survivor)
        s.startUTC = start
        s.endUTC = end
        s.modifiedAt = clock.now
        let m = try visitEdit(mergedAway)
        m.mergedIntoVisitID = survivor
        m.modifiedAt = clock.now
        // Tags move to the survivor.
        for tag in try context.fetch(FetchDescriptor<VisitPerson>(
            predicate: #Predicate { $0.visitID == mergedAway && !$0.isRemoved })) {
            try insertTag(visit: survivor, person: tag.personID)
        }
        try save([.edits, .timeline, .people])
    }

    // MARK: Legs

    /// Relabels a leg and recalculates its distance for the new mode.
    public func relabelLeg(_ id: UUID, mode: TransportMode) throws {
        guard let leg = try leg(id) else { throw CorrectionError.notFound }
        let e = try legEdit(id)
        e.modeRaw = mode == leg.mode ? nil : mode.rawValue
        if e.modeRaw == nil { e.modeRaw = mode.rawValue }  // keep it pinned once the user chose
        e.modifiedAt = clock.now
        try queueDistanceJob(legID: id)
        try save([.edits, .timeline, .jobs])
    }

    // MARK: Places

    public func renamePlace(_ id: UUID, name: String?) throws {
        let e = try placeEdit(id)
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        e.name = (trimmed?.isEmpty ?? true) ? nil : trimmed
        e.modifiedAt = clock.now
        try save([.edits, .places])
    }

    /// Only one place can be Home and one Work; setting a new one clears the old one.
    public func setPlaceKind(_ id: UUID, kind: PlaceKind) throws {
        if kind != .other {
            let raw = kind.rawValue
            for old in try context.fetch(FetchDescriptor<PlaceEdit>(predicate: #Predicate { $0.kindRaw == raw }))
            where old.id != id {
                old.kindRaw = PlaceKind.other.rawValue
                old.modifiedAt = clock.now
            }
        }
        let e = try placeEdit(id)
        e.kindRaw = kind.rawValue
        e.modifiedAt = clock.now
        try save([.edits, .places])
    }

    /// Sets Home to the place nearest `coordinate` within its radius, or creates a place there.
    public func setHome(at coordinate: Coordinate, radius: Double = 75) throws -> UUID {
        let candidates = try placeCandidates().filter { $0.mergedInto == nil }
        let nearest = candidates.map { ($0, $0.centre.distance(to: coordinate)) }
            .filter { $0.1 <= $0.0.radius }.min { $0.1 < $1.1 }?.0
        let id = try nearest?.id ?? createPlace(centre: coordinate, radius: radius, googlePlaceID: nil, source: .native)
        try setPlaceKind(id, kind: .home)
        return id
    }

    public func mergePlace(_ id: UUID, into targetID: UUID) throws {
        guard id != targetID else { return }
        let e = try placeEdit(id)
        e.mergedIntoPlaceID = targetID
        e.modifiedAt = clock.now
        try save([.edits, .places, .timeline])
    }

    // MARK: People

    public func createPerson(name: String, contactIdentifier: String?) throws -> PersonInfo {
        if let contactIdentifier {
            var d = FetchDescriptor<PersonContactLink>(predicate: #Predicate { $0.contactIdentifier == contactIdentifier })
            d.fetchLimit = 1
            if let link = try context.fetch(d).first, let p = try person(link.personID), !p.isRemoved {
                return PersonInfo(id: p.id, displayName: p.displayName)
            }
        }
        let person = Person(displayName: name, modifiedAt: clock.now)
        context.insert(person)
        if let contactIdentifier {
            context.insert(PersonContactLink(personID: person.id, contactIdentifier: contactIdentifier))
        }
        try save([.people])
        return PersonInfo(id: person.id, displayName: person.displayName)
    }

    /// A person with this name but no contact link (e.g. after restoring onto a phone with other contacts).
    public func unlinkedPerson(named name: String) throws -> PersonInfo? {
        let people = try context.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.displayName == name && !$0.isRemoved }))
        let linked = Set(try context.fetch(FetchDescriptor<PersonContactLink>()).map(\.personID))
        return people.first { !linked.contains($0.id) }.map { PersonInfo(id: $0.id, displayName: $0.displayName) }
    }

    public func linkPerson(_ personID: UUID, contactIdentifier: String) throws {
        context.insert(PersonContactLink(personID: personID, contactIdentifier: contactIdentifier))
        try save([.people])
    }

    public func renamePerson(_ id: UUID, name: String) throws {
        guard let p = try person(id) else { throw CorrectionError.notFound }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        p.displayName = trimmed
        p.modifiedAt = clock.now
        try save([.people])
    }

    func person(_ id: UUID) throws -> Person? {
        var d = FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func insertTag(visit: UUID, person: UUID) throws {
        let id = StableID.visitPerson(visit: visit, person: person)
        var d = FetchDescriptor<VisitPerson>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let existing = try context.fetch(d).first {
            existing.isRemoved = false
            existing.modifiedAt = clock.now
        } else {
            context.insert(VisitPerson(visitID: visit, personID: person, modifiedAt: clock.now))
        }
    }

    public func tag(visit: UUID, person: UUID) throws {
        try insertTag(visit: visit, person: person)
        try save([.people, .timeline])
    }

    public func untag(visit: UUID, person: UUID) throws {
        let id = StableID.visitPerson(visit: visit, person: person)
        var d = FetchDescriptor<VisitPerson>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let tag = try context.fetch(d).first {
            tag.isRemoved = true
            tag.modifiedAt = clock.now
        }
        try save([.people, .timeline])
    }

    /// "Mark as <name>'s place" on, or off.
    public func setFriendPlace(place: UUID, person: UUID, isFriendPlace: Bool) throws {
        let id = StableID.placePerson(place: place, person: person)
        var d = FetchDescriptor<PlacePerson>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        if let row = try context.fetch(d).first {
            row.isRemoved = !isFriendPlace
            row.modifiedAt = clock.now
        } else if isFriendPlace {
            context.insert(PlacePerson(placeID: place, personID: person, modifiedAt: clock.now))
        }
        try save([.people, .places])
    }
}
