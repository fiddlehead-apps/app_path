import Domain
import Foundation

/// Google activity types to transport modes. Types are compared upper-cased with spaces as underscores,
/// so both "IN_PASSENGER_VEHICLE" (Android export) and "in passenger vehicle" (iPhone export) match.
/// Phase 1 adds any type found in the author's file.
public enum GoogleModeMapping {
    static let table: [String: TransportMode] = [
        "WALKING": .walk, "ON_FOOT": .walk,
        "RUNNING": .run,
        "CYCLING": .cycle, "ON_BICYCLE": .cycle,
        "IN_PASSENGER_VEHICLE": .automotive, "IN_VEHICLE": .automotive, "IN_ROAD_VEHICLE": .automotive,
        "IN_TAXI": .automotive, "MOTORCYCLING": .automotive, "DRIVING": .automotive, "IN_CAR": .automotive,
        "IN_BUS": .bus,
        "IN_RAIL_VEHICLE": .train, "IN_TRAIN": .train,
        "IN_SUBWAY": .subway,
        "IN_TRAM": .tram,
        "IN_FERRY": .ferry, "SAILING": .ferry,
        "FLYING": .flight,
        "STILL": .unknown, "UNKNOWN_ACTIVITY_TYPE": .unknown, "UNKNOWN": .unknown,
    ]

    public static func mode(for googleType: String?) -> TransportMode {
        guard let googleType, !googleType.isEmpty else { return .unknown }
        let key = googleType.uppercased().replacingOccurrences(of: " ", with: "_")
        return table[key] ?? .other
    }
}
