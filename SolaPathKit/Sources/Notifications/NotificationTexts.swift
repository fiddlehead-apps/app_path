import Domain
import Foundation
import Stats

/// Notification texts from this module's strings files (English and German, with plural rules).
public struct NotificationTexts: Sendable {
    let bundle: Bundle
    public let locale: Locale

    public init(locale: Locale = .current) {
        self.locale = locale
        // Use the strings for the requested language when the bundle has them.
        let lang = locale.language.languageCode?.identifier ?? "en"
        if let path = Bundle.module.path(forResource: lang, ofType: "lproj"), let b = Bundle(path: path) {
            bundle = b
        } else {
            bundle = .module
        }
    }

    func t(_ key: String) -> String { bundle.localizedString(forKey: key, value: key, table: nil) }

    func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: locale, arguments: args)
    }

    public func firstTime(_ city: String) -> String { format("notify.city.first %@", city) }

    public func welcomeBack(_ city: String, times: Int) -> String { format("notify.city.again %@ %lld", city, times) }

    public func friendAgain(_ names: [String], lastTime: String, total: Int) -> String {
        format("notify.friend.again %@ %@ %lld", list(names), lastTime, total)
    }

    public func friendFirst(_ names: [String]) -> String { format("notify.friend.first %@", list(names)) }

    func list(_ names: [String]) -> String { names.formatted(.list(type: .and).locale(locale)) }

    public func recap(_ s: StatsSummary) -> String {
        var parts = [format("notify.recap.places %lld", s.places)]
        if !s.newCities.isEmpty { parts.append(format("notify.recap.newCities %lld", s.newCities.count)) }
        if s.totalDistance > 0 {
            let km = Measurement(value: s.totalDistance / 1000, unit: UnitLength.kilometers)
                .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0)))
                    .locale(locale))
            if let mode = s.topMode {
                parts.append(format("notify.recap.distance %@ %@", km, modeName(mode)))
            } else {
                parts.append(km)
            }
        }
        if !s.people.isEmpty { parts.append(format("notify.recap.people %lld", s.people.count)) }
        return parts.joined(separator: " · ")
    }

    public func recapTitle() -> String { t("notify.recap.title") }

    public func modeName(_ mode: TransportMode) -> String { t("mode.\(mode.rawValue)") }
}
