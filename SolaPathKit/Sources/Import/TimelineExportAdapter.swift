import Domain
import Foundation

/// Decodes one element of a Google Timeline export into an imported visit or leg.
///
/// Two on-device export structures are read until phase 1 confirms which one the author's file uses
/// (docs/GoogleExportFormats.md); the other is then deleted:
/// - Android: an object with `semanticSegments`; coordinates as `"48.1°, 11.5°"`, `placeId`, numbers as numbers.
/// - iPhone: a top-level array; coordinates as `"geo:48.1,11.5"`, `placeID`, numbers as strings.
enum TimelineExportAdapter {
    enum Element: Equatable {
        case visit(ImportedVisit, semanticType: String?)
        case leg(ImportedLeg)
        case ignored
        case invalid
    }

    struct Segment: Decodable {
        var startTime: String?
        var endTime: String?
        var startTimeTimezoneUtcOffsetMinutes: Int?
        var visit: VisitBody?
        var activity: ActivityBody?
    }

    struct VisitBody: Decodable {
        var topCandidate: Candidate?
    }

    struct Candidate: Decodable {
        var placeId: String?
        var placeID: String?
        var semanticType: String?
        var placeLocation: LocationField?
        var type: String?
    }

    struct ActivityBody: Decodable {
        var start: LocationField?
        var end: LocationField?
        var distanceMeters: FlexibleNumber?
        var topCandidate: Candidate?
    }

    /// `"48.1°, 11.5°"`, `"geo:48.1,11.5"`, or `{"latLng": "48.1°, 11.5°"}`.
    struct LocationField: Decodable {
        var coordinate: Coordinate?

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) {
                coordinate = parseCoordinate(s)
            } else {
                struct LatLng: Decodable { var latLng: String? }
                coordinate = (try? c.decode(LatLng.self))?.latLng.flatMap(parseCoordinate)
            }
        }
    }

    struct FlexibleNumber: Decodable {
        var value: Double?

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let d = try? c.decode(Double.self) { value = d } else { value = Double((try? c.decode(String.self)) ?? "") }
        }
    }

    static func parseCoordinate(_ s: String) -> Coordinate? {
        var text = s.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("geo:") { text.removeFirst(4) }
        text = text.replacingOccurrences(of: "°", with: "")
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]) else { return nil }
        let c = Coordinate(latitude: lat, longitude: lon)
        return c.isValid ? c : nil
    }

    /// ISO 8601 with or without fractional seconds; returns the date and a fixed-offset time zone.
    static func parseTime(_ s: String?) -> (Date, TimeZone)? {
        guard let s else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        guard let date = withFraction.date(from: s) ?? plain.date(from: s) else { return nil }
        return (date, offsetZone(s) ?? .current)
    }

    static func offsetZone(_ s: String) -> TimeZone? {
        if s.hasSuffix("Z") { return TimeZone(secondsFromGMT: 0) }
        guard s.count >= 6 else { return nil }
        let suffix = s.suffix(6)
        guard let sign = suffix.first, sign == "+" || sign == "-" else { return nil }
        let parts = suffix.dropFirst().split(separator: ":")
        guard parts.count == 2, let hh = Int(parts[0]), let mm = Int(parts[1]) else { return nil }
        return TimeZone(secondsFromGMT: (sign == "-" ? -1 : 1) * (hh * 3600 + mm * 60))
    }

    static func decode(_ data: Data) -> Element {
        guard let seg = try? JSONDecoder().decode(Segment.self, from: data) else { return .invalid }
        guard seg.visit != nil || seg.activity != nil else { return .ignored }  // timelinePath, memories, …
        guard let (start, zone) = parseTime(seg.startTime), let (end, _) = parseTime(seg.endTime), end > start else {
            return .invalid
        }
        let tz = seg.startTimeTimezoneUtcOffsetMinutes.flatMap { TimeZone(secondsFromGMT: $0 * 60) } ?? zone
        if let visit = seg.visit {
            guard let c = visit.topCandidate?.placeLocation?.coordinate else { return .invalid }
            let placeID = visit.topCandidate?.placeId ?? visit.topCandidate?.placeID
            return .visit(ImportedVisit(start: start, end: end, centre: c, googlePlaceID: placeID,
                                        timeZoneID: tz.identifier),
                          semanticType: visit.topCandidate?.semanticType)
        }
        if let activity = seg.activity {
            guard let from = activity.start?.coordinate, let to = activity.end?.coordinate else { return .invalid }
            return .leg(ImportedLeg(start: start, end: end, from: from, to: to,
                                    mode: GoogleModeMapping.mode(for: activity.topCandidate?.type),
                                    distance: activity.distanceMeters?.value, timeZoneID: tz.identifier))
        }
        return .ignored
    }

    /// `userLocationProfile.frequentPlaces` labels (Android structure).
    static func frequentPlaces(_ data: Data) -> [FrequentPlaceHint] {
        struct Profile: Decodable {
            struct Place: Decodable {
                var placeId: String?
                var placeLocation: LocationField?
                var label: String?
            }
            var frequentPlaces: [Place]?
        }
        guard let profile = try? JSONDecoder().decode(Profile.self, from: data) else { return [] }
        return (profile.frequentPlaces ?? []).compactMap { p in
            guard let id = p.placeId, let c = p.placeLocation?.coordinate else { return nil }
            let kind: PlaceKind = switch p.label?.uppercased() {
            case "HOME": .home
            case "WORK": .work
            default: .other
            }
            return kind == .other ? nil : FrequentPlaceHint(googlePlaceID: id, coordinate: c, kind: kind)
        }
    }
}
