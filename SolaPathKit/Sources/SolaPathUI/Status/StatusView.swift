import Domain
import SolaKit
import SwiftUI

/// Whether recording works and why not.
struct StatusView: View {
    let model: AppModel
    @State private var status: RecordingStatus?

    var body: some View {
        Form {
            if let status {
                Section {
                    Label(status.isPaused ? L("Recording paused") : status.isRecording ? L("Recording") : L("Not recording"),
                          systemImage: status.isRecording ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(status.isRecording ? .green : .orange)
                    ForEach(status.problems, id: \.self) { Text(problemText($0)) }
                    if !status.problems.isEmpty {
                        Button(L("Open Settings")) { openSettings() }
                    }
                }
                Section(L("Activity")) {
                    LabeledContent(L("Last wake"), value: status.lastWake?.formatted(.relative(presentation: .named)) ?? "–")
                    LabeledContent(L("Last processed"), value: status.lastPass?.formatted(.relative(presentation: .named)) ?? "–")
                    LabeledContent(L("Places waiting for a name"), value: "\(status.pendingGeocodes)")
                    LabeledContent(L("Trips waiting for a distance"), value: "\(status.pendingDistances)")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(L("Status"))
        .task(id: model.changeTick) { status = await model.status.status() }
        .refreshable {
            await model.refresh()
            status = await model.status.status()
        }
    }

    func problemText(_ key: String) -> String {
        switch key {
        case "location.whenInUse": L("Location is set to “While Using”. Choose “Always” so your day is recorded in the background.")
        case "location.notDetermined": L("Location access hasn't been granted yet.")
        case "location.denied": L("Location access is off. Nothing is recorded.")
        case "location.approximate": L("Precise Location is off, so places are blurred.")
        case "location.slcUnavailable": L("This device can't detect significant location changes.")
        case "backgroundRefresh.off": L("Background App Refresh is off, so processing happens only when you open the app.")
        case "motion.denied": L("Motion & Fitness is off, so trips show as “Moving”.")
        default: key
        }
    }

    func openSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #endif
    }
}

#if os(iOS)
import UIKit
#endif
