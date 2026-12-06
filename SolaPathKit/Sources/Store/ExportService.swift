import Domain
import Foundation

/// The JSON and GPX export ("Network calls and privacy", Export). Effective values only; raw data isn't exported.
public struct ExportService: Sendable {
    let reader: StoreReader

    public init(reader: StoreReader) {
        self.reader = reader
    }

    public struct ExportBundle: Codable, Sendable {
        public var schemaVersion = 1
        public var exportedAt: Date
        public var visits: [ExportVisit]
        public var legs: [ExportLeg]
        public var places: [ExportPlace]
        public var cities: [CityInfo]
        public var people: [ExportPerson]
    }

    public struct ExportVisit: Codable, Sendable {
        public var id: UUID
        public var start: Date
        public var end: Date?
        public var timeZone: String
        public var latitude: Double
        public var longitude: Double
        public var placeID: UUID?
        public var source: String
        public var peopleIDs: [UUID]
    }

    public struct ExportLeg: Codable, Sendable {
        public var id: UUID
        public var start: Date
        public var end: Date
        public var timeZone: String
        public var mode: String
        public var distanceMeters: Double?
        public var distanceMethod: String
        public var source: String
        public var path: [[Double]]
    }

    public struct ExportPlace: Codable, Sendable {
        public var id: UUID
        public var name: String?
        public var kind: String
        public var latitude: Double
        public var longitude: Double
        public var cityID: UUID?
        public var countryCode: String?
        public var residentIDs: [UUID]
    }

    public struct ExportPerson: Codable, Sendable {
        public var id: UUID
        public var name: String
    }

    public func makeBundle(now: Date = Date()) async throws -> ExportBundle {
        let visits = try await reader.visits(in: nil, now: now)
        let legs = try await reader.legs(in: nil, now: now)
        let places = try await reader.places()
        return ExportBundle(
            exportedAt: now,
            visits: visits.map {
                ExportVisit(id: $0.id, start: $0.start, end: $0.end, timeZone: $0.timeZoneID, latitude: $0.centre.latitude,
                            longitude: $0.centre.longitude, placeID: $0.place?.id, source: $0.source.rawValue,
                            peopleIDs: $0.people.map(\.id))
            },
            legs: legs.map {
                ExportLeg(id: $0.id, start: $0.start, end: $0.end, timeZone: $0.timeZoneID, mode: $0.mode.rawValue,
                          distanceMeters: $0.distance, distanceMethod: $0.distanceMethod.rawValue,
                          source: $0.source.rawValue, path: $0.path.map { [$0.latitude, $0.longitude] })
            },
            places: places.map {
                ExportPlace(id: $0.id, name: $0.name, kind: $0.kind.rawValue, latitude: $0.centre.latitude,
                            longitude: $0.centre.longitude, cityID: $0.city?.id, countryCode: $0.countryCode,
                            residentIDs: $0.residents.map(\.id))
            },
            cities: try await reader.cities(),
            people: try await reader.people().map { ExportPerson(id: $0.id, name: $0.displayName) })
    }

    public static func json(_ bundle: ExportBundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(bundle)
    }

    /// GPX 1.1: one track per leg, visits as waypoints.
    public static func gpx(_ bundle: ExportBundle) -> Data {
        let iso = ISO8601DateFormatter()
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        let names = Dictionary(uniqueKeysWithValues: bundle.places.map { ($0.id, $0.name) })
        var out = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="Sola Path" xmlns="http://www.topografix.com/GPX/1/1">

        """
        for v in bundle.visits {
            out += "  <wpt lat=\"\(v.latitude)\" lon=\"\(v.longitude)\"><time>\(iso.string(from: v.start))</time>"
            if let id = v.placeID, let name = names[id] ?? nil { out += "<name>\(esc(name))</name>" }
            out += "</wpt>\n"
        }
        for l in bundle.legs where l.path.count >= 2 {
            out += "  <trk><name>\(esc(l.mode))</name><type>\(esc(l.mode))</type><trkseg>\n"
            let n = l.path.count
            for (i, p) in l.path.enumerated() {
                let t = l.start.addingTimeInterval(l.end.timeIntervalSince(l.start) * Double(i) / Double(max(n - 1, 1)))
                out += "    <trkpt lat=\"\(p[0])\" lon=\"\(p[1])\"><time>\(iso.string(from: t))</time></trkpt>\n"
            }
            out += "  </trkseg></trk>\n"
        }
        out += "</gpx>\n"
        return Data(out.utf8)
    }
}
