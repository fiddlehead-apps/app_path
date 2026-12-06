import Domain
import Foundation
import Stats

/// What to send, decided by the rules in "Notifications". A pure function: the pipeline stage gathers
/// the inputs and the scheduler delivers the result.
public struct NotificationPlanner: Sendable {
    public static let minimumStay: TimeInterval = 10 * 60
    public static let cityRetryLimit: TimeInterval = 6 * 3600
    public static let recapHour = 19

    public struct Settings: Sendable {
        public var newCity: Bool
        public var friend: Bool
        public var weeklyRecap: Bool
        public init(newCity: Bool, friend: Bool, weeklyRecap: Bool) {
            self.newCity = newCity
            self.friend = friend
            self.weeklyRecap = weeklyRecap
        }
    }

    public struct Input: Sendable {
        public var now: Date
        /// Every effective visit (imported ones count for "been here before" and visit totals).
        public var allVisits: [VisitItem]
        public var home: PlaceInfo?
        public var alreadySent: Set<String>
        public var settings: Settings
        /// Any imported place still waiting for its name: "first time" could be wrong, so city messages wait.
        public var importNamingPending: Bool
        public var recap: StatsSummary?
        public var calendar: Calendar

        public init(now: Date, allVisits: [VisitItem], home: PlaceInfo?, alreadySent: Set<String>, settings: Settings,
                    importNamingPending: Bool, recap: StatsSummary?, calendar: Calendar = .isoWeek()) {
            self.now = now
            self.allVisits = allVisits
            self.home = home
            self.alreadySent = alreadySent
            self.settings = settings
            self.importNamingPending = importNamingPending
            self.recap = recap
            self.calendar = calendar
        }
    }

    public struct Planned: Sendable, Hashable {
        public var kind: NotificationKind
        public var key: String
        public var title: String
        public var body: String
    }

    public struct Recap: Sendable, Hashable {
        public var fireDate: DateComponents
        public var weekStart: Date
        public var body: String
    }

    public struct Plan: Sendable {
        public var send: [Planned] = []
        /// `nil` means: remove any pending recap.
        public var recap: Recap?
    }

    let texts: NotificationTexts

    public init(texts: NotificationTexts = NotificationTexts()) {
        self.texts = texts
    }

    /// Keys of the notifications this visit could cause, so the stage can look them up in the log.
    public static func candidateKeys(_ input: Input) -> [String] {
        let stays = CityStayCounter(visits: input.allVisits, now: input.now)
        return recentVisits(input).flatMap { v -> [String] in
            var keys = ["friend|\(v.id.uuidString)"]
            if let stay = stays.stay(containing: v.id) { keys.append(cityKey(stay)) }
            return keys
        }
    }

    /// City and the stay's first visit: stable when a visit is retimed (round 3, M13).
    static func cityKey(_ stay: CityStayCounter.Stay) -> String {
        "city|\(stay.cityID.uuidString)|\(stay.visitIDs.first?.uuidString ?? "")"
    }

    /// Native visits that have lasted at least 10 minutes by now and are ongoing or ended less than
    /// 6 hours ago. iOS sometimes reports a visit only at departure, so "recent" is measured from the end.
    static func recentVisits(_ input: Input) -> [VisitItem] {
        input.allVisits.filter { v in
            v.source == .native
                && v.range(now: input.now).duration >= minimumStay
                && (v.end.map { input.now.timeIntervalSince($0) <= cityRetryLimit } ?? true)
        }
    }

    public func plan(_ input: Input) -> Plan {
        var plan = Plan()
        let stays = CityStayCounter(visits: input.allVisits, now: input.now)
        var sent = input.alreadySent
        for visit in Self.recentVisits(input) {
            if input.settings.newCity, let n = cityNotification(visit, stays: stays, input: input), !sent.contains(n.key) {
                plan.send.append(n)
                sent.insert(n.key)
            }
            if input.settings.friend, let n = friendNotification(visit, input: input), !sent.contains(n.key) {
                plan.send.append(n)
                sent.insert(n.key)
            }
        }
        if input.settings.weeklyRecap, let recap = input.recap, recap.visitCount > 0 {
            plan.recap = recapRequest(recap, input: input)
        }
        return plan
    }

    func cityNotification(_ visit: VisitItem, stays: CityStayCounter, input: Input) -> Planned? {
        guard let home = input.home, !input.importNamingPending else { return nil }
        // City not known yet: wait for later passes, up to 6 hours after the visit began.
        guard let city = visit.place?.city else { return nil }
        if let homeCity = home.city?.id, homeCity == city.id { return nil }
        // One per city stay: the key is the stay's city and start.
        guard let stay = stays.stay(containing: visit.id) else { return nil }
        let earlier = stays.earlierStays(before: stay)
        return Planned(kind: .city, key: Self.cityKey(stay), title: city.displayName,
                       body: earlier == 0 ? texts.firstTime(city.displayName)
                           : texts.welcomeBack(city.displayName, times: earlier))
    }

    func friendNotification(_ visit: VisitItem, input: Input) -> Planned? {
        guard let place = visit.place, let friend = place.residents.first else { return nil }
        let atPlace = input.allVisits.filter { $0.place?.id == place.id }.sorted { $0.start < $1.start }
        guard let index = atPlace.firstIndex(where: { $0.id == visit.id }) else { return nil }
        let previous = index > 0 ? atPlace[index - 1] : nil
        let names = place.residents.map(\.displayName)
        let body: String
        if let previous {
            let date = (previous.end ?? previous.start).formatted(
                Date.FormatStyle(date: .abbreviated, time: .omitted).locale(texts.locale))
            body = texts.friendAgain(names, lastTime: date, total: index + 1)
        } else {
            body = texts.friendFirst(names)
        }
        return Planned(kind: .friend, key: "friend|\(visit.id.uuidString)", title: place.name ?? friend.displayName,
                       body: body)
    }

    func recapRequest(_ s: StatsSummary, input: Input) -> Recap? {
        guard let week = input.calendar.dateInterval(of: .weekOfYear, for: input.now),
              let sunday = input.calendar.date(byAdding: .day, value: 6, to: week.start),
              let fire = input.calendar.date(bySettingHour: Self.recapHour, minute: 0, second: 0, of: sunday),
              fire > input.now else { return nil }
        var comps = input.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        comps.calendar = input.calendar
        comps.timeZone = input.calendar.timeZone
        return Recap(fireDate: comps, weekStart: week.start, body: texts.recap(s))
    }
}
