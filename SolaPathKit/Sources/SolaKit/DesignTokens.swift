import Domain
import SwiftUI

/// Sola design tokens: the only source of colours, type styles and spacing in Sola Path.
/// Placeholders until the written Sola Design Guidelines exist (../sola-common/).
public enum Sola {
    /// The app's brand colour (ochre), also used for the icon.
    public static let brand = Color(red: 0.722, green: 0.525, blue: 0.169)

    public enum Space {
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 24
    }

    public enum Radius {
        public static let card: CGFloat = 14
    }

    public static func color(for mode: TransportMode) -> Color {
        switch mode {
        case .walk, .run: .green
        case .cycle: .teal
        case .automotive: .orange
        case .flight: .indigo
        case .train, .subway, .tram: .blue
        case .bus: .red
        case .ferry: .cyan
        case .other, .unknown: .gray
        }
    }

    public static func symbol(for mode: TransportMode) -> String {
        switch mode {
        case .walk: "figure.walk"
        case .run: "figure.run"
        case .cycle: "bicycle"
        case .automotive: "car.fill"
        case .flight: "airplane"
        case .train: "tram.fill"
        case .bus: "bus.fill"
        case .tram: "cablecar.fill"
        case .subway: "tram.tunnel.fill"
        case .ferry: "ferry.fill"
        case .other: "ellipsis.circle"
        case .unknown: "arrow.triangle.swap"
        }
    }

    public static func symbol(for kind: PlaceKind) -> String {
        switch kind {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        case .other: "mappin.circle.fill"
        }
    }

    public static func symbol(for reason: GapReason) -> String {
        switch reason {
        case .noData: "questionmark.circle"
        case .locationMissing: "location.slash"
        case .permissionRevoked: "lock.circle"
        case .recordingPaused: "pause.circle"
        }
    }
}

/// A rounded card background used across screens.
public struct SolaCard: ViewModifier {
    public init() {}
    public func body(content: Content) -> some View {
        content
            .padding(Sola.Space.m)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Sola.Radius.card))
    }
}

extension View {
    public func solaCard() -> some View { modifier(SolaCard()) }
}
