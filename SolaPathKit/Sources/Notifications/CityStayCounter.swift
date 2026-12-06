import Domain
import Foundation

/// City stays ("Terms"): an unbroken run of visits in one city. A stay ends when the user spends more
/// than 12 hours outside that city, i.e. there is a visit in another city in between and more than
/// 12 hours pass between leaving the city and coming back (or more than 24 hours with no visits at all).
public struct CityStayCounter: Sendable {
    public static let outsideLimit: TimeInterval = 12 * 3600

    public struct Stay: Sendable, Hashable {
        public var cityID: UUID
        public var start: Date
        public var visitIDs: [UUID]
    }

    public let stays: [Stay]

    public init(visits: [VisitItem], now: Date) {
        var stays: [Stay] = []
        var open: [UUID: Int] = [:]         // city → index of its current stay
        var lastEnd: [UUID: Date] = [:]     // city → when the last visit there ended
        var leftAt: [UUID: Bool] = [:]      // city → a visit elsewhere happened since
        for v in visits.sorted(by: { $0.start < $1.start }) {
            guard let city = v.place?.city?.id else { continue }
            for other in leftAt.keys where other != city { leftAt[other] = true }
            let startsNew: Bool
            if let i = open[city], let end = lastEnd[city] {
                // Without any visit elsewhere we can't tell where the user was; a day without visits there
                // counts as having left.
                let away = v.start.timeIntervalSince(end)
                startsNew = away > Self.outsideLimit && ((leftAt[city] ?? false) || away > 24 * 3600)
                if !startsNew { stays[i].visitIDs.append(v.id) }
            } else {
                startsNew = true
            }
            if startsNew {
                stays.append(Stay(cityID: city, start: v.start, visitIDs: [v.id]))
                open[city] = stays.count - 1
            }
            lastEnd[city] = max(lastEnd[city] ?? .distantPast, v.end ?? now)
            leftAt[city] = false
        }
        self.stays = stays
    }

    public func stay(containing visitID: UUID) -> Stay? {
        stays.first { $0.visitIDs.contains(visitID) }
    }

    /// Stays in the same city that began before this one.
    public func earlierStays(before stay: Stay) -> Int {
        stays.filter { $0.cityID == stay.cityID && $0.start < stay.start }.count
    }
}
