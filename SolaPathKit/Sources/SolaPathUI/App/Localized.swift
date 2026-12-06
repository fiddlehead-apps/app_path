import Domain
import Foundation
import SolaKit

/// UI text is written in English in the code; `L` looks it up in this module's strings
/// (German in de.lproj). SwiftUI's string-literal initialisers would look in the app's bundle instead,
/// so screens always pass `L(...)` results.
func L(_ key: String) -> String {
    Bundle.module.localizedString(forKey: key, value: key, table: nil)
}

func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: .current, arguments: args)
}

enum Fmt {
    static func time(_ date: Date, _ tz: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = tz
        return date.formatted(style)
    }

    static func day(_ date: Date, _ tz: TimeZone = .current) -> String {
        var style = Date.FormatStyle(date: .complete, time: .omitted)
        style.timeZone = tz
        return date.formatted(style)
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
        f.unitsStyle = .abbreviated
        return f.string(from: max(60, seconds)) ?? ""
    }

    static func distance(_ meters: Double?) -> String {
        guard let meters else { return "–" }
        return Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}

extension TransportMode {
    var title: String {
        switch self {
        case .walk: L("Walk")
        case .run: L("Run")
        case .cycle: L("Cycle")
        case .automotive: L("Vehicle")
        case .flight: L("Flight")
        case .train: L("Train")
        case .bus: L("Bus")
        case .tram: L("Tram")
        case .subway: L("Subway")
        case .ferry: L("Ferry")
        case .other: L("Other")
        case .unknown: L("Moving")
        }
    }
}

extension GapReason {
    var title: String {
        switch self {
        case .noData: L("No data")
        case .locationMissing: L("Location missing")
        case .permissionRevoked: L("Location access turned off")
        case .recordingPaused: L("Recording paused")
        }
    }
}

extension DistanceMethod {
    var title: String {
        switch self {
        case .health: L("Measured by Health")
        case .pedometer: L("Measured by step counter")
        case .pathLength: L("Estimated from the recorded path")
        case .greatCircle: L("Estimated from the straight line")
        case .google: L("From Google Timeline")
        case .none: L("Not measured yet")
        }
    }
}

extension PlaceInfo {
    /// Home and Work show as such unless the user named them (a nearby business name would be wrong there).
    var displayName: String {
        if let userName { return userName }
        if kind == .home { return L("Home") }
        if kind == .work { return L("Work") }
        return name ?? (isAwaitingName ? L("Naming…") : L("Unnamed place"))
    }
    var subtitle: String? {
        [city?.displayName, countryCode.flatMap { Locale.current.localizedString(forRegionCode: $0) }]
            .compactMap { $0 }.removingDuplicates().joined(separator: ", ").nilIfEmpty
    }
}

extension Array where Element: Hashable {
    func removingDuplicates() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
