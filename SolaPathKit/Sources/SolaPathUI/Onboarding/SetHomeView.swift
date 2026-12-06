import Domain
import MapKit
import SolaKit
import SwiftUI

/// Set Home by moving the map under the pin, or with the current location.
struct SetHomeView: View {
    let model: AppModel
    var onDone: () -> Void
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var centre: CLLocationCoordinate2D?
    @State private var saving = false

    var body: some View {
        VStack(spacing: Sola.Space.m) {
            Text(L("Where is home?")).font(.title.bold())
            Text(L("Move the map so the pin is on your home. Your home city doesn't trigger “new city” notifications."))
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            ZStack {
                Map(position: $position) { UserAnnotation() }
                    .onMapCameraChange(frequency: .onEnd) { centre = $0.region.center }
                    .mapControls { MapUserLocationButton() }
                Image(systemName: "house.circle.fill")
                    .font(.largeTitle).foregroundStyle(.white, Sola.brand).shadow(radius: 3)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: Sola.Radius.card))
            Button {
                guard let centre else { return }
                saving = true
                Task {
                    _ = try? await model.writer.setHome(at: Coordinate(latitude: centre.latitude, longitude: centre.longitude))
                    saving = false
                    onDone()
                }
            } label: {
                Text(L("Set home here")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).tint(Sola.brand)
            .disabled(centre == nil || saving)
            Button(L("Later"), action: onDone).foregroundStyle(.secondary)
        }
        .padding(Sola.Space.l)
    }
}
