import Domain
import Foundation

/// A synthetic day: 2026-03-02 (a Monday) in Berlin, built hour by hour.
enum Fx {
    static let tz = "Europe/Berlin"
    static let day = ISO8601DateFormatter().date(from: "2026-03-02T00:00:00+01:00")!

    static func t(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3600) }

    static let home = Coordinate(latitude: 52.5200, longitude: 13.4050)
    static let cafe = Coordinate(latitude: 52.5260, longitude: 13.4110)
    static let office = Coordinate(latitude: 52.4900, longitude: 13.3500)

    static func visit(_ c: Coordinate, _ a: Double?, _ d: Double?) -> RawVisit {
        RawVisit(arrival: a.map(t), departure: d.map(t), coordinate: c, accuracy: 30, timeZoneID: tz,
                 receivedAt: t(d ?? a ?? 0))
    }

    static func motion(_ h: Double, _ type: MotionType, _ conf: Confidence = .high) -> RawMotion {
        RawMotion(start: t(h), type: type, confidence: conf)
    }

    static func point(_ h: Double, _ c: Coordinate) -> RawPoint {
        RawPoint(time: t(h), coordinate: c, accuracy: 50, source: .significantChange, timeZoneID: tz)
    }

    /// CUJ 2: home → walk → café → drive → office → drive → home.
    static func cuj2(now: Double = 22) -> TimelineInput {
        TimelineInput(
            window: TimeRange(start: t(0), end: t(now)), now: t(now),
            points: [point(10.6, Coordinate(latitude: 52.51, longitude: 13.38)),
                     point(17.6, Coordinate(latitude: 52.505, longitude: 13.37))],
            visitEvents: [
                visit(home, nil, 8),        // home since before midnight, left at 8:00
                visit(cafe, 8.25, 9.5),
                visit(office, 10.0, 17.0),
                visit(home, 18.0, nil),     // back home, ongoing
            ],
            motion: [
                motion(0, .stationary), motion(8.0, .walking), motion(8.25, .stationary),
                motion(9.5, .automotive), motion(10.0, .stationary), motion(17.0, .automotive),
                motion(18.0, .stationary),
            ],
            defaultTimeZoneID: tz)
    }
}
