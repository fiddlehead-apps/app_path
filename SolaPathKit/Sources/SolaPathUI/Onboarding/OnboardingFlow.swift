import Domain
import SolaKit
import SwiftUI

/// CUJ 1: each permission is explained before iOS asks for it, in a fixed order; then Home; then an
/// optional Google import. Contacts need no permission: people are picked with the system picker.
struct OnboardingFlow: View {
    let model: AppModel
    @State private var step: Step = .welcome
    @State private var showImport = false

    enum Step: Int, CaseIterable {
        case welcome, location, always, motion, health, notifications, home, importHistory
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .welcome:
                    PermissionExplainerView(
                        symbol: "point.topleft.down.to.point.bottomright.curvepath", title: L("Welcome to Sola Path"),
                        message: L("Sola Path keeps a diary of where you've been: places, cities, trips and the people you met. Everything stays on your iPhone."),
                        without: L("To name places and measure trips, Sola Path asks Apple Maps. Nothing goes to any other service."),
                        primary: L("Continue"), onPrimary: next)
                case .location:
                    PermissionExplainerView(
                        symbol: "location.fill", title: L("Your location"),
                        message: L("Sola Path records the places you stay and the routes between them. Please keep Precise Location on, so places aren't blurred."),
                        without: L("Without location access, nothing can be recorded."),
                        primary: L("Allow location"), secondary: L("Not now"),
                        onPrimary: { ask(.locationWhenInUse) }, onSecondary: next)
                case .always:
                    PermissionExplainerView(
                        symbol: "location.circle", title: L("Recording in the background"),
                        message: L("To record your day without opening the app, choose “Always Allow”. Sola Path uses the iPhone's power-saving visit detection, not continuous GPS."),
                        without: L("With “While Using” only, the timeline has gaps for the times the app wasn't open."),
                        primary: L("Allow in the background"), secondary: L("Not now"),
                        onPrimary: { ask(.locationAlways) }, onSecondary: next)
                case .motion:
                    PermissionExplainerView(
                        symbol: "figure.walk.motion", title: L("Motion & Fitness"),
                        message: L("Motion data tells walking, cycling and driving apart."),
                        without: L("Without it, trips show as “Moving”."),
                        primary: L("Allow motion"), secondary: L("Not now"),
                        onPrimary: { ask(.motion) }, onSecondary: next)
                case .health:
                    PermissionExplainerView(
                        symbol: "heart.text.square", title: L("Distances from Health"),
                        message: L("Sola Path reads walking, running and cycling distance from Health to measure your walks and rides accurately. It writes nothing."),
                        without: L("Without it, walking distance comes from the step counter."),
                        primary: L("Allow Health"), secondary: L("Not now"),
                        onPrimary: { ask(.health) }, onSecondary: next)
                case .notifications:
                    PermissionExplainerView(
                        symbol: "bell.badge", title: L("Notifications"),
                        message: L("A recap of your week on Sunday evening, a note when you arrive in a city you've been to before, and when you visit a friend. Each can be turned off."),
                        without: nil, primary: L("Allow notifications"), secondary: L("Not now"),
                        onPrimary: { ask(.notifications) }, onSecondary: next)
                case .home:
                    SetHomeView(model: model, onDone: next)
                case .importHistory:
                    PermissionExplainerView(
                        symbol: "square.and.arrow.down", title: L("Bring your Google Timeline"),
                        message: L("If you used Google Maps Timeline, you can import your history now or later in Settings."),
                        without: nil, primary: L("Import now"), secondary: L("Start using Sola Path"),
                        onPrimary: { showImport = true }, onSecondary: model.completeOnboarding)
                }
            }
            .animation(.default, value: step)
            .navigationDestination(isPresented: $showImport) {
                ImportView(model: model)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(L("Done"), action: model.completeOnboarding)
                        }
                    }
            }
        }
    }

    private func next() {
        if let n = Step(rawValue: step.rawValue + 1) { step = n }
    }

    private func ask(_ kind: PermissionKind) {
        Task {
            _ = await model.permissions.request(kind)
            next()
        }
    }
}
