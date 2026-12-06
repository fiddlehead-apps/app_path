import Domain
import SolaKit
import SwiftUI

/// Debug and TestFlight builds only: wake log, job errors, import reports, the sampling policy picker,
/// the raw-trace export (with coordinates), the range rebuild and the phase 1 geocoder probe.
struct DiagnosticsView: View {
    let model: AppModel
    @State private var wakes: [WakeEntry] = []
    @State private var errors: [String] = []
    @State private var imports: [String] = []
    @State private var policy: TripSamplingPolicy = .none
    @State private var probe: String?
    @State private var busy: String?
    @State private var shareURL: URL?

    var body: some View {
        Form {
            Section(L("Trip sampling policy")) {
                Picker(L("Policy"), selection: $policy) {
                    Text("none").tag(TripSamplingPolicy.none)
                    Text("driving").tag(TripSamplingPolicy.driving)
                }
                .pickerStyle(.segmented)
                .onChange(of: policy) { _, p in model.capture.setPolicy(p) }
            }
            Section(L("Tools")) {
                Button(L("Export raw trace (last 14 days)")) { exportTrace() }
                Button(L("Rebuild last 7 days")) { rebuild(days: 7) }
                Button(L("Retry failed jobs")) { run(L("Retrying")) { try await model.diagnostics.retryFailedJobs() } }
                Button(L("Geocoder probe (50 places)")) {
                    let range = TimeRange(start: Date().addingTimeInterval(-60 * 86400), end: Date())
                    busy = L("Probing")
                    Task { probe = await model.diagnostics.geocoderProbe(range); busy = nil }
                }
                if let busy { ProgressView(busy) }
            }
            if let probe { Section(L("Geocoder probe")) { Text(probe).font(.caption.monospaced()).textSelection(.enabled) } }
            Section(L("Wakes")) {
                ForEach(wakes.prefix(100)) { w in
                    VStack(alignment: .leading) {
                        Text("\(w.time.formatted(date: .abbreviated, time: .standard)) · \(w.reason) · \(w.durationMs) ms")
                            .font(.caption.monospaced())
                        Text(w.result).font(.caption2).foregroundStyle(w.result == "ok" ? Color.secondary : Color.red)
                    }
                }
            }
            if !errors.isEmpty {
                Section(L("Job errors")) { ForEach(errors, id: \.self) { Text($0).font(.caption2.monospaced()) } }
            }
            if !imports.isEmpty {
                Section(L("Imports")) { ForEach(imports, id: \.self) { Text($0).font(.caption2) } }
            }
        }
        .navigationTitle(L("Diagnostics"))
        .task(id: model.changeTick) { await load() }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { cleanUp() } })) {
            #if os(iOS)
            if let shareURL { ShareSheet(items: [shareURL]) }
            #endif
        }
    }

    private func load() async {
        policy = model.capture.config().samplingPolicy
        wakes = await model.diagnostics.wakes()
        errors = await model.diagnostics.jobErrors()
        imports = await model.diagnostics.importHistory()
    }

    private func run(_ label: String, _ op: @escaping @Sendable () async throws -> Void) {
        busy = label
        Task {
            try? await op()
            busy = nil
            await load()
        }
    }

    private func rebuild(days: Int) {
        let range = TimeRange(start: Date().addingTimeInterval(-Double(days) * 86400), end: Date())
        run(L("Rebuilding")) { try await model.diagnostics.rebuild(range) }
    }

    private func exportTrace() {
        busy = L("Exporting")
        Task {
            defer { busy = nil }
            let range = TimeRange(start: Date().addingTimeInterval(-14 * 86400), end: Date())
            guard let data = try? await model.diagnostics.rawTrace(range) else { return }
            let url = FileManager.default.temporaryDirectory.appending(path: "raw-trace-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: url)
            shareURL = url
        }
    }

    private func cleanUp() {
        if let shareURL { try? FileManager.default.removeItem(at: shareURL) }
        shareURL = nil
    }
}
