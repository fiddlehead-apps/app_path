import Domain
import SolaKit
import SwiftUI
import UniformTypeIdentifiers

/// CUJ 4: instructions, file picker, progress, report.
struct ImportView: View {
    let model: AppModel
    @State private var picking = false
    @State private var progress: ImportProgress?
    @State private var report: ImportReport?
    @State private var error: String?
    @State private var homeSet = false

    var body: some View {
        Form {
            Section(L("Export from Google Maps")) {
                Text(L("On the phone where you use Google Maps:"))
                Label(L("Open Google Maps and tap your profile picture."), systemImage: "1.circle")
                Label(L("Tap Settings → Personal content → Export Timeline data."), systemImage: "2.circle")
                Label(L("Save the file to the Files app (for example, iCloud Drive)."), systemImage: "3.circle")
                Label(L("Come back here and choose the file."), systemImage: "4.circle")
            }
            Section {
                Button { picking = true } label: { Label(L("Choose file…"), systemImage: "doc.badge.plus") }
                    .disabled(progress != nil && report == nil && error == nil)
                if let progress, report == nil {
                    ProgressView(value: progress.fraction) {
                        Text(L("%lld visits and %lld trips so far", progress.visits, progress.legs))
                    }
                }
            } footer: {
                Text(L("Only history from before Sola Path started recording on this iPhone is imported. Place names come from Apple Maps and may differ from Google's; they fill in over the next minutes to hours. Importing the same file again adds nothing."))
            }
            if let report {
                Section(L("Imported")) {
                    LabeledContent(L("Visits"), value: "\(report.visitsCreated)")
                    LabeledContent(L("Trips"), value: "\(report.legsCreated)")
                    if report.skippedRecent > 0 {
                        LabeledContent(L("Skipped (recorded by this iPhone)"), value: "\(report.skippedRecent)")
                    }
                    if report.skippedInvalid > 0 { LabeledContent(L("Skipped (unreadable)"), value: "\(report.skippedInvalid)") }
                    if let home = report.homeSuggestion, !homeSet {
                        Button(L("Use Google's Home as your home")) {
                            Task { _ = try? await model.writer.setHome(at: home); homeSet = true }
                        }
                    }
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red) }
            }
        }
        .navigationTitle(L("Import Google Timeline"))
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .zip]) { result in
            if case .success(let url) = result { start(url) }
        }
    }

    private func start(_ url: URL) {
        report = nil
        error = nil
        progress = ImportProgress(fraction: 0, visits: 0, legs: 0)
        Task {
            do {
                let r = try await model.importer.importFile(at: url) { p in
                    Task { @MainActor in self.progress = p }
                }
                report = r
                if r.homeSuggestion != nil, (try? await model.reader.home()) != nil { homeSet = true }
                await model.pipeline.requestRun(reason: .importFinished)
            } catch let e as ImportError {
                error = message(e)
                progress = nil
            } catch {
                self.error = "\(error)"
                progress = nil
            }
        }
    }

    private func message(_ e: ImportError) -> String {
        switch e {
        case .isArchive: L("This is a zip file. Please unzip it in the Files app first, then choose the .json file.")
        case .unsupportedStructure: L("This file isn't a Timeline export from the Google Maps app. Sola Path reads the file from Settings → Personal content → Export Timeline data, not older Google Takeout files.")
        case .unreadable(let detail): L("The file couldn't be read (%@).", detail)
        }
    }
}
