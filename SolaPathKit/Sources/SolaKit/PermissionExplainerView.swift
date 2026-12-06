import SwiftUI

/// One onboarding page per permission: why it's needed, what doesn't work without it.
/// Texts come from the caller (already localized), so this view has no strings of its own.
public struct PermissionExplainerView: View {
    let symbol: String
    let title: String
    let message: String
    let without: String?
    let primary: String
    let secondary: String?
    let onPrimary: () -> Void
    let onSecondary: (() -> Void)?

    public init(symbol: String, title: String, message: String, without: String?, primary: String,
                secondary: String? = nil, onPrimary: @escaping () -> Void, onSecondary: (() -> Void)? = nil) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.without = without
        self.primary = primary
        self.secondary = secondary
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    public var body: some View {
        VStack(spacing: Sola.Space.l) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(Sola.brand)
                .accessibilityHidden(true)
            Text(title).font(.title.bold()).multilineTextAlignment(.center)
            Text(message).font(.body).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if let without {
                Text(without).font(.footnote).multilineTextAlignment(.center).foregroundStyle(.tertiary)
            }
            Spacer()
            Button(action: onPrimary) {
                Text(primary).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Sola.brand)
            if let secondary, let onSecondary {
                Button(secondary, action: onSecondary).foregroundStyle(.secondary)
            }
        }
        .padding(Sola.Space.xl)
    }
}
