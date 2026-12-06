import Domain
import Foundation
import Testing
@testable import Timeline

@Suite struct IdentityTests {
    let builder = TimelineBuilder()

    private func existing(from out: TimelineOutput, pinned: Set<UUID> = [], source: DataSource = .native)
        -> ([ExistingVisit], [ExistingLeg]) {
        (out.visits.map { ExistingVisit(id: $0.id, start: $0.start, end: $0.end, centre: $0.centre, source: source,
                                        isPinned: pinned.contains($0.id)) },
         out.legs.map { ExistingLeg(id: $0.id, start: $0.start, end: $0.end, fromVisitID: $0.fromVisitID,
                                    toVisitID: $0.toVisitID, source: source, isPinned: pinned.contains($0.id)) })
    }

    @Test func unpinnedIDsAreStableAcrossRuns() {
        let first = builder.build(Fx.cuj2())
        var input = Fx.cuj2()
        (input.existingVisits, input.existingLegs) = existing(from: first)
        let second = builder.build(input)
        #expect(Set(second.visits.map(\.id)) == Set(first.visits.map(\.id)))
        #expect(Set(second.legs.map(\.id)) == Set(first.legs.map(\.id)))
        #expect(second.deleteVisitIDs.isEmpty && second.deleteLegIDs.isEmpty)
    }

    @Test func pinnedVisitKeepsIDAndTimes() {
        let first = builder.build(Fx.cuj2())
        let cafe = first.visits.sorted { $0.start < $1.start }[1]
        var input = Fx.cuj2()
        (input.existingVisits, input.existingLegs) = existing(from: first, pinned: [cafe.id])
        // The phone now reports the café stay 20 minutes longer.
        input.visitEvents[1] = Fx.visit(Fx.cafe, 8.25, 9.83)
        let second = builder.build(input)
        #expect(!second.visits.contains { $0.id == cafe.id })   // not rewritten
        #expect(!second.deleteVisitIDs.contains(cafe.id))       // not deleted
        #expect(!second.visits.contains { overlapRatio(TimeRange(start: $0.start, end: $0.end ?? Fx.t(22)),
                                                        TimeRange(start: cafe.start, end: cafe.end!)) > 0.5 })
    }

    @Test func ongoingPinnedVisitGetsItsEnd() {
        let first = builder.build(Fx.cuj2(now: 19))
        let home = first.visits.sorted { $0.start < $1.start }.last!
        #expect(home.end == nil)
        var input = Fx.cuj2(now: 22)
        (input.existingVisits, input.existingLegs) = existing(from: first, pinned: [home.id])
        input.visitEvents[3] = Fx.visit(Fx.home, 18.0, 21.0)
        input.motion.append(Fx.motion(21.0, .walking))
        let second = builder.build(input)
        #expect(second.pinnedEnds[home.id] == Fx.t(21))
    }

    @Test func importedRowsInsideTheWindowAreNeverDeleted() {
        // B1: an imported visit in the window, with no raw data behind it.
        let imported = ExistingVisit(id: UUID(), start: Fx.t(12), end: Fx.t(14), centre: Fx.office, source: .imported,
                                     isPinned: false)
        let input = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(20)), now: Fx.t(20),
                                  existingVisits: [imported], defaultTimeZoneID: Fx.tz)
        let out = builder.build(input)
        #expect(!out.deleteVisitIDs.contains(imported.id))
        #expect(!out.visits.contains { $0.id == imported.id })
    }

    @Test func rowsBeforeTheWindowAreNeverTouched() {
        let restored = ExistingVisit(id: UUID(), start: Fx.t(-30), end: Fx.t(-20), centre: Fx.home, source: .native,
                                     isPinned: false)
        let input = TimelineInput(window: TimeRange(start: Fx.t(0), end: Fx.t(20)), now: Fx.t(20),
                                  existingVisits: [restored], defaultTimeZoneID: Fx.tz)
        #expect(builder.build(input).deleteVisitIDs.isEmpty)
    }

    @Test func staleNativeRowsAreDeleted() {
        let stale = ExistingVisit(id: UUID(), start: Fx.t(3), end: Fx.t(4), centre: Fx.cafe, source: .native,
                                  isPinned: false)
        var input = Fx.cuj2()
        input.existingVisits = [stale]
        #expect(builder.build(input).deleteVisitIDs == [stale.id])
    }

    @Test func detectedVisitOverlappingImportedOneIsDropped() {
        let imported = ExistingVisit(id: UUID(), start: Fx.t(10), end: Fx.t(17), centre: Fx.office, source: .imported,
                                     isPinned: false)
        var input = Fx.cuj2()
        input.existingVisits = [imported]
        let out = builder.build(input)
        #expect(out.visits.count == 3)
        // Legs still run to and from the imported visit.
        #expect(out.legs.contains { $0.toVisitID == imported.id })
        #expect(out.legs.contains { $0.fromVisitID == imported.id })
    }

    @Test func gapIDsAreNameBased() {
        let a = GapDraft(start: Fx.t(1), end: Fx.t(5), reason: .noData)
        let b = GapDraft(start: Fx.t(1), end: Fx.t(6), reason: .noData)
        #expect(a.id == b.id)
        #expect(a.id != GapDraft(start: Fx.t(1), end: Fx.t(5), reason: .locationMissing).id)
    }
}
