import SolaPathUI
import SwiftUI

@main
struct SolaPathApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var model: AppModel? = AppEnvironment.shared.model

    var body: some Scene {
        WindowGroup {
            Group {
                if let model {
                    RootView(model: model)
                } else {
                    // Only before the first unlock after a reboot, which a person never sees.
                    ProgressView()
                }
            }
            .onChange(of: phase) { _, phase in
                guard phase == .active else { return }
                AppEnvironment.shared.appBecameActive()
                model = AppEnvironment.shared.model
            }
        }
    }
}
