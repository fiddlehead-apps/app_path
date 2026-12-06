import Domain
import Foundation
import Store

/// "Matching visits to places", a pipeline stage and the only code that creates places.
public struct PlaceMatcher: Sendable {
    public static let defaultRadius: Double = 75
    let writer: StoreWriter
    let radius: Double

    public init(writer: StoreWriter, radius: Double = PlaceMatcher.defaultRadius) {
        self.writer = writer
        self.radius = radius
    }

    /// Assigns a place to every visit without one. Returns the number of visits assigned.
    @discardableResult
    public func run() async throws -> Int {
        let visits = try await writer.visitsNeedingPlace()
        guard !visits.isEmpty else { return 0 }
        var places = try await writer.placeCandidates().filter { $0.mergedInto == nil }
        var byGoogleID: [String: UUID] = [:]
        for p in places { if let g = p.googlePlaceID { byGoogleID[g] = p.id } }

        var assignments: [UUID: UUID] = [:]
        for visit in visits {
            if let g = visit.googlePlaceID, let id = byGoogleID[g] {
                assignments[visit.id] = id
                continue
            }
            let nearest = places.map { ($0, $0.centre.distance(to: visit.centre)) }
                .filter { $0.1 <= $0.0.radius }
                .min { $0.1 < $1.1 }
            if let (place, _) = nearest {
                assignments[visit.id] = place.id
                continue
            }
            let id = try await writer.createPlace(centre: visit.centre, radius: radius,
                                                  googlePlaceID: visit.googlePlaceID, source: visit.source,
                                                  visitTime: visit.start)
            places.append(PlaceCandidate(id: id, centre: visit.centre, radius: radius,
                                         googlePlaceID: visit.googlePlaceID, mergedInto: nil))
            if let g = visit.googlePlaceID { byGoogleID[g] = id }
            assignments[visit.id] = id
        }
        try await writer.savePlaces()
        try await writer.assignPlaces(assignments)
        return assignments.count
    }
}
