import Domain
import Foundation
import Testing
@testable import Timeline

@Suite struct TimelineBuilderTests {
    let builder = TimelineBuilder()

    @Test func cuj2DayGivesFourVisitsAndThreeLegs() {
        let out = builder.build(Fx.cuj2())
        #expect(out.visits.count == 4)
        #expect(out.legs.map(\.mode) == [.walk, .automotive, .automotive])
        #expect(out.visits.last?.end == nil)
        #expect(out.gaps.isEmpty)
        // Legs connect the visits around them.
        let v = out.visits.sorted { $0.start < $1.start }
        #expect(out.legs[0].fromVisitID == v[0].id && out.legs[0].toVisitID == v[1].id)
        #expect(out.legs[2].toVisitID == v[3].id)
    }

    @Test func clusterOfPointsBecomesVisit() {
        let p = Coordinate(latitude: 48.137, longitude: 11.575)
        let points = stride(from: 0.0, through: 0.5, by: 0.05).map { Fx.point(12 + $0, p) }
        let input = TimelineInput(window: TimeRange(start: Fx.t(11), end: Fx.t(14)), now: Fx.t(14),
                                  points: points + [Fx.point(13, Coordinate(latitude: 48.2, longitude: 11.6))],
                                  motion: [Fx.motion(12, .stationary), Fx.motion(12.55, .automotive)],
                                  defaultTimeZoneID: Fx.tz)
        let out = builder.build(input)
        #expect(out.visits.count == 1)
        #expect(out.visits.first?.end != nil)
    }

    @Test func shortStayIsNotAVisit() {
        let input = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(4)), now: Fx.t(4),
                                  visitEvents: [Fx.visit(Fx.cafe, 1.0, 1.1)], defaultTimeZoneID: Fx.tz)
        #expect(builder.build(input).visits.isEmpty)
    }

    @Test func flightAboveThresholdOnly() {
        let munich = Coordinate(latitude: 48.137, longitude: 11.575)
        // Berlin → Munich is about 504 km. 1.5 h = 336 km/h: a flight.
        let fast = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(6)), now: Fx.t(6),
                                 visitEvents: [Fx.visit(Fx.home, 0.5, 2.0), Fx.visit(munich, 3.5, 5.0)],
                                 motion: [Fx.motion(2.0, .automotive)], defaultTimeZoneID: Fx.tz)
        #expect(builder.build(fast).legs.map(\.mode) == [.flight])
        // 4 h = 126 km/h: not a flight. Significant-change points along the way.
        let road = stride(from: 2.5, through: 5.5, by: 1.0).map {
            Fx.point($0, Coordinate(latitude: 52.0 - ($0 - 2) * 0.9, longitude: 12.5))
        }
        let slow = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(8)), now: Fx.t(8), points: road,
                                 visitEvents: [Fx.visit(Fx.home, 0.5, 2.0), Fx.visit(munich, 6.0, 7.0)],
                                 motion: [Fx.motion(2.0, .automotive)], defaultTimeZoneID: Fx.tz)
        #expect(builder.build(slow).legs.map(\.mode) == [.automotive])
    }

    @Test func gapOnlyAboveThreeHours() {
        func input(hours: Double) -> TimelineInput {
            TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(10)), now: Fx.t(10),
                          visitEvents: [Fx.visit(Fx.home, 0.5, 1.0), Fx.visit(Fx.office, 1.0 + hours, 9.9)],
                          defaultTimeZoneID: Fx.tz)
        }
        #expect(builder.build(input(hours: 3)).gaps.isEmpty)
        let gaps = builder.build(input(hours: 3.02)).gaps
        #expect(gaps.map(\.reason) == [.noData])
    }

    @Test func locationMissingWhenMotionButNoLocation() {
        let input = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(10)), now: Fx.t(10),
                                  visitEvents: [Fx.visit(Fx.home, 0.5, 1.0), Fx.visit(Fx.office, 5.0, 9.9)],
                                  motion: [Fx.motion(2.0, .walking)], defaultTimeZoneID: Fx.tz)
        #expect(builder.build(input).gaps.map(\.reason) == [.locationMissing])
    }

    @Test func statusEventsMakeGapsOfAnyLength() {
        let input = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(10)), now: Fx.t(10),
                                  status: [RawStatus(time: Fx.t(2), kind: .recordingPaused),
                                           RawStatus(time: Fx.t(2.5), kind: .recordingResumed)],
                                  defaultTimeZoneID: Fx.tz)
        let gaps = builder.build(input).gaps
        #expect(gaps.count == 1)
        #expect(gaps.first?.reason == .recordingPaused)
        #expect(gaps.first?.id == StableID.gap(start: Fx.t(2), reason: .recordingPaused))
    }

    @Test func unsureShortMotionDoesNotSplitLegs() {
        let seg = LegSegmenter(config: .standard)
        let r = TimeRange(start: Fx.t(9), end: Fx.t(10))
        let segs = seg.segments(in: r, motion: [Fx.motion(9, .automotive), Fx.motion(9.5, .walking),
                                                Fx.motion(9.51, .automotive), Fx.motion(9.7, .cycling, .low)],
                                now: Fx.t(12))
        #expect(segs.map(\.mode) == [.automotive])
        #expect(segs.first?.range == r)
    }
}
