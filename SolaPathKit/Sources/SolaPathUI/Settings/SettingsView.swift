import Domain
import SolaKit
import Store
import SwiftUI

struct SettingsView: View {
    let model: AppModel
    @State private var paused = false
    @State private var weekly = true
    @State private var city = true
    @State private var friend = true
    @State private var business = true
    @State private var exportURLs: [URL] = []
    @State private var exporting = false

    var body: some View {
        Form {
            Section {
                Toggle(L("Pause recording"), isOn: $paused)
                    .onChange(of: paused) { _, v in model.capture.setPaused(v) }
                NavigationLink(L("Status")) { StatusView(model: model) }
            }
            Section(L("Notifications")) {
                Toggle(L("Weekly recap on Sunday"), isOn: $weekly).onChange(of: weekly) { _, v in model.settings.notifyWeeklyRecap = v }
                Toggle(L("Arriving in a city"), isOn: $city).onChange(of: city) { _, v in model.settings.notifyNewCity = v }
                Toggle(L("Visiting a friend"), isOn: $friend).onChange(of: friend) { _, v in model.settings.notifyFriend = v }
            }
            Section {
                Toggle(L("Business names"), isOn: $business).onChange(of: business) { _, v in model.settings.businessNames = v }
            } footer: {
                Text(L("Looks up the names of shops and restaurants with Apple Maps. Applies to places named from now on."))
            }
            Section(L("Your data")) {
                NavigationLink(L("Import Google Timeline")) { ImportView(model: model) }
                Button(exporting ? L("Preparing export…") : L("Export (JSON and GPX)")) { export() }
                    .disabled(exporting)
            }
            Section {
                NavigationLink(L("Privacy")) { PrivacyView() }
                if model.isTestBuild { NavigationLink(L("Diagnostics")) { DiagnosticsView(model: model) } }
            } footer: {
                Text(L("Your history is stored on this iPhone and included in its backup (iCloud Backup or your computer). Deleting the app deletes all its data."))
            }
        }
        .navigationTitle(L("Settings"))
        .onAppear {
            paused = model.capture.config().recordingPaused
            weekly = model.settings.notifyWeeklyRecap
            city = model.settings.notifyNewCity
            friend = model.settings.notifyFriend
            business = model.settings.businessNames
        }
        .sheet(isPresented: Binding(get: { !exportURLs.isEmpty }, set: { if !$0 { cleanUpExport() } })) {
            ShareSheet(items: exportURLs)
        }
    }

    private func export() {
        exporting = true
        Task {
            defer { exporting = false }
            guard let bundle = try? await ExportService(reader: model.reader).makeBundle() else { return }
            let dir = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let stamp = Date().formatted(.iso8601.year().month().day())
            let json = dir.appending(path: "sola-path-\(stamp).json")
            let gpx = dir.appending(path: "sola-path-\(stamp).gpx")
            do {
                try ExportService.json(bundle).write(to: json)
                try ExportService.gpx(bundle).write(to: gpx)
                exportURLs = [json, gpx]
            } catch {}
        }
    }

    private func cleanUpExport() {
        if let dir = exportURLs.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: dir) }
        exportURLs = []
    }
}

struct PrivacyView: View {
    var body: some View {
        Form {
            Section {
                Text(L("Sola Path records your location history on this iPhone. It has no account, no server and no analytics."))
                Text(L("To name places and measure trips, it sends coordinates to Apple Maps. Apple handles these requests under its own privacy policy."))
                Text(L("Distances from Health and motion data stay on the iPhone."))
                Text(L("People you tag are picked from Contacts; Sola Path keeps only their names."))
            }
        }
        .navigationTitle(L("Privacy"))
    }
}

#if os(iOS)
import UIKit

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
