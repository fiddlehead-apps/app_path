import Foundation

/// A time interval. `end` is always set; an ongoing item uses "now" as its end where a range is needed.
public struct TimeRange: Sendable, Hashable, Codable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = max(start, end)
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }

    public func contains(_ date: Date) -> Bool { date >= start && date <= end }

    public func overlap(with other: TimeRange) -> TimeInterval {
        max(0, min(end, other.end).timeIntervalSince(max(start, other.start)))
    }

    public func intersects(_ other: TimeRange) -> Bool { start < other.end && other.start < end }

    public func clamped(to other: TimeRange) -> TimeRange? {
        let s = max(start, other.start), e = min(end, other.end)
        return s < e ? TimeRange(start: s, end: e) : nil
    }
}

/// Overlap divided by the shorter of the two intervals ("Timeline builder", step 6).
/// Two zero-length ranges at the same instant count as fully overlapping.
public func overlapRatio(_ a: TimeRange, _ b: TimeRange) -> Double {
    let shorter = min(a.duration, b.duration)
    if shorter <= 0 { return (a.intersects(b) || a.start == b.start) ? 1 : 0 }
    return a.overlap(with: b) / shorter
}

public struct Coordinate: Sendable, Hashable, Codable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180
            && !(latitude == 0 && longitude == 0)
    }

    /// Great-circle distance in metres (haversine, mean Earth radius).
    public func distance(to other: Coordinate) -> Double {
        let r = 6_371_008.8
        let p1 = latitude * .pi / 180, p2 = other.latitude * .pi / 180
        let dp = (other.latitude - latitude) * .pi / 180
        let dl = (other.longitude - longitude) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }

    /// Mean of a set of coordinates (fine for the short distances inside one visit).
    public static func centre(of coords: [Coordinate]) -> Coordinate? {
        guard !coords.isEmpty else { return nil }
        let lat = coords.map(\.latitude).reduce(0, +) / Double(coords.count)
        let lon = coords.map(\.longitude).reduce(0, +) / Double(coords.count)
        return Coordinate(latitude: lat, longitude: lon)
    }
}

/// Sum of straight-line distances between consecutive points.
public func pathLength(_ points: [Coordinate]) -> Double {
    zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
}

/// Encoded polyline (Google's algorithm, precision 1e-5), used for `Leg.path`.
public enum Polyline {
    public static let maxPoints = 500

    public static func encode(_ points: [Coordinate]) -> Data {
        var out = ""
        var lastLat = 0, lastLon = 0
        for p in thinned(points) {
            let lat = Int((p.latitude * 1e5).rounded()), lon = Int((p.longitude * 1e5).rounded())
            out += encodeValue(lat - lastLat) + encodeValue(lon - lastLon)
            lastLat = lat
            lastLon = lon
        }
        return Data(out.utf8)
    }

    public static func decode(_ data: Data) -> [Coordinate] {
        let bytes = Array(data)
        var result: [Coordinate] = []
        var index = 0, lat = 0, lon = 0
        func next() -> Int? {
            var shift = 0, value = 0
            while index < bytes.count {
                let b = Int(bytes[index]) - 63
                index += 1
                value |= (b & 0x1F) << shift
                shift += 5
                if b < 0x20 { return (value & 1) != 0 ? ~(value >> 1) : (value >> 1) }
            }
            return nil
        }
        while index < bytes.count {
            guard let dLat = next(), let dLon = next() else { break }
            lat += dLat
            lon += dLon
            result.append(Coordinate(latitude: Double(lat) / 1e5, longitude: Double(lon) / 1e5))
        }
        return result
    }

    /// Keeps at most `maxPoints` points: always the first and last, evenly spaced in between.
    public static func thinned(_ points: [Coordinate]) -> [Coordinate] {
        guard points.count > maxPoints else { return points }
        let step = Double(points.count - 1) / Double(maxPoints - 1)
        return (0..<maxPoints).map { points[Int((Double($0) * step).rounded())] }
    }

    private static func encodeValue(_ v: Int) -> String {
        var value = v < 0 ? ~(v << 1) : (v << 1)
        var s = ""
        while value >= 0x20 {
            s.append(Character(UnicodeScalar(UInt8((0x20 | (value & 0x1F)) + 63))))
            value >>= 5
        }
        s.append(Character(UnicodeScalar(UInt8(value + 63))))
        return s
    }
}

extension Calendar {
    /// ISO 8601 week (Monday first) in the given time zone.
    public static func isoWeek(in timeZone: TimeZone = .current) -> Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = timeZone
        return c
    }
}
