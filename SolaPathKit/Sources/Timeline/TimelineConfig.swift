import Foundation

/// Every number the timeline builder uses ("Timeline builder"). They are starting values,
/// tuned in phase 3 against the author's diary; the results go to docs/Spikes.md.
public struct TimelineConfig: Sendable, Hashable {
    /// Stamped on every row the builder writes. Raise it when the rules change.
    public static let algorithmVersion = 1

    /// Points within this distance of a cluster's centre belong to the same stay.
    public var clusterRadius: Double = 150
    /// A stay must last at least this long to become a visit.
    public var minimumStay: TimeInterval = 10 * 60
    /// Two visits closer than this, with less than `mergeGap` between them, become one.
    public var mergeDistance: Double = 150
    public var mergeGap: TimeInterval = 5 * 60
    /// How far motion data may move a visit's start or end.
    public var motionRefineWindow: TimeInterval = 10 * 60
    /// A motion activity must last this long, with medium or high confidence, to start a new leg.
    public var minimumActivity: TimeInterval = 2 * 60
    /// Straight-line speed and distance above which the trip between two visits is a likely flight.
    public var flightSpeed: Double = 250 / 3.6
    public var flightMinimumDistance: Double = 100_000
    /// Longer stretches without data become gaps.
    public var gapThreshold: TimeInterval = 3 * 3600
    /// Identity: an existing row keeps its ID at this overlap ratio or more ...
    public var identityOverlap: Double = 0.5
    /// ... and, for visits, this distance or less.
    public var identityDistance: Double = 150
    /// Legs of unknown mode shorter than this are noise and are dropped.
    public var minimumUnknownLegDistance: Double = 150

    public init() {}

    public static let standard = TimelineConfig()
}
