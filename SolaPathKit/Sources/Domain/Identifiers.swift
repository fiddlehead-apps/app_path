import CryptoKit
import Foundation

/// Name-based UUIDs (RFC 9562 version 5) for rows whose identity follows from their content:
/// gaps (start + reason), imported visits and legs (kind + start + end), tags (visit + person).
public enum StableID {
    /// Fixed namespace for every Sola Path name-based ID. Never change it: stored IDs depend on it.
    public static let namespace = UUID(uuidString: "6F1C2A6E-5B0D-4E8A-9C5E-50A1A7A0C0DE")!

    public static func v5(_ name: String, namespace: UUID = StableID.namespace) -> UUID {
        var data = withUnsafeBytes(of: namespace.uuid) { Data($0) }
        data.append(Data(name.utf8))
        var h = Array(Insecure.SHA1.hash(data: data))
        h[6] = (h[6] & 0x0F) | 0x50
        h[8] = (h[8] & 0x3F) | 0x80
        return UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7],
                           h[8], h[9], h[10], h[11], h[12], h[13], h[14], h[15]))
    }

    /// Gap identity: start time (whole seconds) and reason.
    public static func gap(start: Date, reason: GapReason) -> UUID {
        v5("gap|\(Int(start.timeIntervalSince1970.rounded()))|\(reason.rawValue)")
    }

    /// Imported row identity: kind, start and end (whole seconds). A re-import produces the same IDs.
    public static func imported(kind: String, start: Date, end: Date) -> UUID {
        v5("import|\(kind)|\(Int(start.timeIntervalSince1970.rounded()))|\(Int(end.timeIntervalSince1970.rounded()))")
    }

    public static func visitPerson(visit: UUID, person: UUID) -> UUID {
        v5("visit-person|\(visit.uuidString)|\(person.uuidString)")
    }

    public static func placePerson(place: UUID, person: UUID) -> UUID {
        v5("place-person|\(place.uuidString)|\(person.uuidString)")
    }
}
