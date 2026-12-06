import Foundation

// Protocols for the Apple services that enrichment uses. The concrete types live in
// Enrichment (MapKit, HealthKit, Network); tests use the fakes in TestSupport.

public enum GeocodeError: Error, Sendable, Hashable {
    /// MapKit reported `loadingThrottled`. Doesn't count as an attempt.
    case throttled
    /// No network or a transport error. Doesn't count as an attempt.
    case network
    /// Anything else. Counts as an attempt.
    case other(String)

    public var countsAsAttempt: Bool {
        if case .other = self { return true }
        return false
    }
}

/// The fields Sola Path keeps from a reverse-geocoding result.
public struct GeocodeResult: Sendable, Hashable, Codable {
    /// Short street address, used as the place's name until a business name or the user's name replaces it.
    public var address: String?
    /// `MKAddressRepresentations.cityName`.
    public var cityName: String?
    /// `MKAddressRepresentations.cityWithContext(.short)`, e.g. "Cupertino, CA" or "Porto".
    public var cityWithContext: String?
    /// ISO 3166-1 alpha-2, from `MKAddressRepresentations.region`.
    public var countryCode: String?
    /// `MKAddressRepresentations.regionName`, the country's name.
    public var countryName: String?

    public init(address: String?, cityName: String?, cityWithContext: String?, countryCode: String?,
                countryName: String?) {
        self.address = address
        self.cityName = cityName
        self.cityWithContext = cityWithContext
        self.countryCode = countryCode
        self.countryName = countryName
    }
}

public protocol ReverseGeocoder: Sendable {
    /// Returns `nil` when Apple has no address for the coordinate.
    func geocode(_ coordinate: Coordinate, locale: Locale) async throws(GeocodeError) -> GeocodeResult?
}

public struct POIResult: Sendable, Hashable {
    public var name: String
    public var category: String?
    public var identifier: String?
    public var coordinate: Coordinate

    public init(name: String, category: String?, identifier: String?, coordinate: Coordinate) {
        self.name = name
        self.category = category
        self.identifier = identifier
        self.coordinate = coordinate
    }
}

public protocol PlaceNameProvider: Sendable {
    /// The closest point of interest within `radius` metres, or `nil`.
    func nearestPOI(_ coordinate: Coordinate, radius: Double) async throws(GeocodeError) -> POIResult?
}

public protocol HealthDistanceProvider: Sendable {
    /// Distance in metres, or `nil` when there are no samples or access was denied
    /// (HealthKit doesn't say which).
    func distance(_ range: TimeRange, kind: HealthDistanceKind) async -> Double?
}

public protocol NetworkStatus: Sendable {
    var isOnline: Bool { get }
}

/// The current time. Not called `Clock` to avoid clashing with the standard library's protocol.
public protocol TimeSource: Sendable {
    var now: Date { get }
}

public struct SystemTime: TimeSource {
    public init() {}
    public var now: Date { Date() }
}

public struct AlwaysOnline: NetworkStatus {
    public init() {}
    public var isOnline: Bool { true }
}
