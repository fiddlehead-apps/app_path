import Domain
import MapKit
import SolaKit
import SwiftUI

/// Change a leg's mode, and see its distance and how it was measured.
struct LegDetailView: View {
    let model: AppModel
    let legID: UUID
    @State private var leg: LegItem?

    var body: some View {
        Form {
            if let leg {
                if leg.path.count >= 2 {
                    Section {
                        Map(initialPosition: .automatic) {
                            MapPolyline(coordinates: leg.path.map(\.cl),
                                        contourStyle: leg.mode == .flight ? .geodesic : .straight)
                                .stroke(Sola.color(for: leg.mode), lineWidth: 4)
                        }
                        .frame(height: 200).listRowInsets(EdgeInsets())
                    }
                }
                Section(L("Mode")) {
                    Picker(L("Mode"), selection: Binding(get: { leg.mode }, set: { relabel($0) })) {
                        ForEach(TransportMode.userChoices, id: \.self) { mode in
                            Label(mode.title, systemImage: Sola.symbol(for: mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.inline).labelsHidden()
                    if leg.mode != leg.detectedMode {
                        LabeledContent(L("Detected"), value: leg.detectedMode.title)
                    }
                }
                Section(L("Distance")) {
                    LabeledContent(L("Distance"), value: Fmt.distance(leg.distance))
                    Text(leg.distanceMethod.title).font(.footnote).foregroundStyle(.secondary)
                    LabeledContent(L("Duration"), value: Fmt.duration(leg.end.timeIntervalSince(leg.start)))
                    LabeledContent(L("Time"), value: "\(Fmt.time(leg.start, leg.timeZone)) – \(Fmt.time(leg.end, leg.timeZone))")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(leg?.mode.title ?? L("Trip"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.changeTick) { leg = try? await model.reader.leg(legID) }
    }

    private func relabel(_ mode: TransportMode) {
        Task {
            try? await model.writer.relabelLeg(legID, mode: mode)
            await model.pipeline.requestRun(reason: .userRefresh)
        }
    }
}
