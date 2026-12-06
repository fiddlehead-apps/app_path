import Domain
import MapKit
import SolaKit
import SwiftUI

/// Visit markers and leg lines. Flights are drawn as geodesic lines.
struct DayMapView: View {
    let items: [TimelineItem]

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: [.pan, .zoom]) {
            ForEach(items) { item in
                switch item {
                case .visit(let v):
                    Marker(v.place?.displayName ?? "", systemImage: Sola.symbol(for: v.place?.kind ?? .other),
                           coordinate: v.centre.cl)
                        .tint(Sola.brand)
                case .leg(let l) where l.path.count >= 2:
                    if l.mode == .flight {
                        MapPolyline(coordinates: l.path.map(\.cl), contourStyle: .geodesic)
                            .stroke(Sola.color(for: l.mode), style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
                    } else {
                        MapPolyline(coordinates: l.path.map(\.cl))
                            .stroke(Sola.color(for: l.mode), lineWidth: 4)
                    }
                default:
                    MapCircle(center: CLLocationCoordinate2D(), radius: 0)
                }
            }
        }
        .id(items.map(\.id))
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }
}

extension Coordinate {
    var cl: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
