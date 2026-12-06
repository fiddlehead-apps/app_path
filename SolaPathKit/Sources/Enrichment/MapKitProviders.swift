import Domain
import Foundation
#if canImport(MapKit)
import CoreLocation
import MapKit

/// Reverse geocoding with `MKReverseGeocodingRequest` (iOS 26+). `CLGeocoder` is deprecated.
public struct MapKitGeocoder: ReverseGeocoder {
    public init() {}

    public func geocode(_ coordinate: Coordinate, locale: Locale) async throws(GeocodeError) -> GeocodeResult? {
        do {
            return try await Self.lookup(coordinate, locale: locale)
        } catch let error as GeocodeError {
            throw error
        } catch {
            throw MapKitErrors.map(error)
        }
    }

    @MainActor
    static func lookup(_ c: Coordinate, locale: Locale) async throws -> GeocodeResult? {
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: c.latitude, longitude: c.longitude))
        else { throw GeocodeError.other("invalid coordinate") }
        request.preferredLocale = locale
        let items: [MKMapItem]
        do {
            items = try await request.mapItems
        } catch {
            if MapKitErrors.isNotFound(error) { return nil }
            throw error
        }
        guard let item = items.first else { return nil }
        let reps = item.addressRepresentations
        return GeocodeResult(
            address: item.address?.shortAddress ?? item.address?.fullAddress,
            cityName: reps?.cityName,
            cityWithContext: reps?.cityWithContext(.short),
            countryCode: reps?.region?.identifier,
            countryName: reps?.regionName)
    }
}

/// Business names with `MKLocalPointsOfInterestRequest`.
public struct MapKitPlaceNames: PlaceNameProvider {
    public init() {}

    public func nearestPOI(_ coordinate: Coordinate, radius: Double) async throws(GeocodeError) -> POIResult? {
        do {
            return try await Self.lookup(coordinate, radius: radius)
        } catch {
            if MapKitErrors.isNotFound(error) { return nil }
            throw MapKitErrors.map(error)
        }
    }

    @MainActor
    static func lookup(_ c: Coordinate, radius: Double) async throws -> POIResult? {
        let centre = CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude)
        let request = MKLocalPointsOfInterestRequest(center: centre, radius: radius)
        let response = try await MKLocalSearch(request: request).start()
        let here = CLLocation(latitude: c.latitude, longitude: c.longitude)
        let nearest = response.mapItems.min { a, b in
            a.location.distance(from: here) < b.location.distance(from: here)
        }
        guard let item = nearest, let name = item.name else { return nil }
        let loc = item.location.coordinate
        return POIResult(name: name, category: item.pointOfInterestCategory?.rawValue,
                         identifier: item.identifier?.rawValue,
                         coordinate: Coordinate(latitude: loc.latitude, longitude: loc.longitude))
    }
}

enum MapKitErrors {
    static func isNotFound(_ error: Error) -> Bool {
        if let mk = error as? MKError, mk.code == .placemarkNotFound { return true }
        return false
    }

    static func map(_ error: Error) -> GeocodeError {
        if let g = error as? GeocodeError { return g }
        if let mk = error as? MKError {
            switch mk.code {
            case .loadingThrottled: return .throttled
            case .serverFailure: return .network
            default: return .other("MKError \(mk.code.rawValue)")
            }
        }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return .network }
        if ns.domain == kCLErrorDomain, ns.code == CLError.network.rawValue { return .network }
        return .other("\(ns.domain) \(ns.code)")
    }
}
#endif
