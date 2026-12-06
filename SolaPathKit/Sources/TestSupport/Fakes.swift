import Domain
import Foundation
import Synchronization

// Fakes for the provider protocols, used by tests and PathReplay.

public final class ManualClock: TimeSource, Sendable {
    private let value: Mutex<Date>
    public init(_ start: Date) { value = Mutex(start) }
    public var now: Date { value.withLock { $0 } }
    public func advance(_ seconds: TimeInterval) { value.withLock { $0 = $0.addingTimeInterval(seconds) } }
    public func set(_ date: Date) { value.withLock { $0 = date } }
}

public final class FakeNetwork: NetworkStatus, Sendable {
    private let online: Mutex<Bool>
    public init(online: Bool = true) { self.online = Mutex(online) }
    public var isOnline: Bool { online.withLock { $0 } }
    public func set(_ value: Bool) { online.withLock { $0 = value } }
}

/// Answers from a closure; records every call.
public final class FakeGeocoder: ReverseGeocoder, Sendable {
    public typealias Handler = @Sendable (Coordinate, Locale) throws(GeocodeError) -> GeocodeResult?
    private let handler: Handler
    private let calls = Mutex<[(Coordinate, String)]>([])

    public init(_ handler: @escaping Handler) { self.handler = handler }

    /// Every coordinate is in "Porto, Portugal".
    public static func porto() -> FakeGeocoder {
        FakeGeocoder { _, locale in
            GeocodeResult(address: "Rua das Flores 1", cityName: locale.identifier == "de_DE" ? "Porto" : "Porto",
                          cityWithContext: "Porto", countryCode: "PT", countryName: "Portugal")
        }
    }

    public func geocode(_ coordinate: Coordinate, locale: Locale) async throws(GeocodeError) -> GeocodeResult? {
        calls.withLock { $0.append((coordinate, locale.identifier)) }
        return try handler(coordinate, locale)
    }

    public var callCount: Int { calls.withLock { $0.count } }
    public var locales: [String] { calls.withLock { $0.map(\.1) } }
}

public struct FakePlaceNames: PlaceNameProvider {
    let result: POIResult?
    public init(_ result: POIResult?) { self.result = result }
    public func nearestPOI(_ coordinate: Coordinate, radius: Double) async throws(GeocodeError) -> POIResult? { result }
}

public struct FakeHealth: HealthDistanceProvider {
    let walking: Double?
    let cycling: Double?
    public init(walking: Double? = nil, cycling: Double? = nil) {
        self.walking = walking
        self.cycling = cycling
    }

    public func distance(_ range: TimeRange, kind: HealthDistanceKind) async -> Double? {
        kind == .cycling ? cycling : walking
    }
}
