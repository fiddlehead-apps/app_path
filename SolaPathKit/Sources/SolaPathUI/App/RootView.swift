import Domain
import SolaKit
import SwiftUI

/// Onboarding until it's completed, then the four tabs: Timeline, Places, Stats, Settings.
public struct RootView: View {
    @Bindable var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        Group {
            if model.onboardingCompleted {
                TabView(selection: $model.selectedTab) {
                    Tab(L("Timeline"), systemImage: "calendar.day.timeline.left", value: AppModel.Tab.timeline) {
                        NavigationStack { DayTimelineView(model: model) }
                    }
                    Tab(L("Places"), systemImage: "mappin.and.ellipse", value: AppModel.Tab.places) {
                        NavigationStack { PlacesView(model: model) }
                    }
                    Tab(L("Stats"), systemImage: "chart.bar.xaxis", value: AppModel.Tab.stats) {
                        NavigationStack { StatsView(model: model) }
                    }
                    Tab(L("Settings"), systemImage: "gearshape", value: AppModel.Tab.settings) {
                        NavigationStack { SettingsView(model: model) }
                    }
                }
                .tint(Sola.brand)
            } else {
                OnboardingFlow(model: model)
            }
        }
    }
}
