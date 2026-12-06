#if os(macOS)
import SwiftUI

// The screens are written for iPhone. These stand-ins let the module compile on macOS, so
// `swift build` and the dependency check cover it (and the v1.1 Mac app has a starting point).

enum NavigationBarTitleMode { case inline, large, automatic }

extension View {
    func navigationBarTitleDisplayMode(_ mode: NavigationBarTitleMode) -> some View { self }
}

extension ToolbarItemPlacement {
    static var topBarLeading: ToolbarItemPlacement { .navigation }
    static var topBarTrailing: ToolbarItemPlacement { .primaryAction }
}

struct ShareSheet: View {
    let items: [Any]
    var body: some View { EmptyView() }
}

struct ContactPickerView: View {
    var onPick: (_ name: String?, _ identifier: String?) -> Void
    var body: some View { EmptyView() }
}
#endif
