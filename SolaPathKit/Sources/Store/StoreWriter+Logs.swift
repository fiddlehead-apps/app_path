import Domain
import Foundation
import SwiftData

// Import writes, logs, retention and diagnostics.

extension StoreWriter {
    // MARK: Import

    /// Imported rows get name-based IDs, so a re-import writes the same rows: rows that already exist
    /// are left alone (edits and tags on them survive), new ones are inserted.
    public func upsertImported(visits: [ImportedVisit], legs: [ImportedLeg]) throws -> (visits: Int, legs: Int) {
        let now = clock.now
        let visitIDs = visits.map(\.id)
        let haveVisits = Set(try context.fetch(FetchDescriptor<Visit>(
            predicate: #Predicate { visitIDs.contains($0.id) })).map(\.id))
        var newVisits = 0
        for v in visits where !haveVisits.contains(v.id) {
            context.insert(Visit(id: v.id, startUTC: v.start, endUTC: v.end, timeZoneID: v.timeZoneID,
                                 centre: v.centre, googlePlaceID: v.googlePlaceID, source: .imported,
                                 algorithmVersion: 0, modifiedAt: now))
            newVisits += 1
        }
        let legIDs = legs.map(\.id)
        let haveLegs = Set(try context.fetch(FetchDescriptor<Leg>(
            predicate: #Predicate { legIDs.contains($0.id) })).map(\.id))
        var newLegs = 0
        for l in legs where !haveLegs.contains(l.id) {
            let method: DistanceMethod = l.distance != nil ? .google : .greatCircle
            let distance = l.distance ?? l.from.distance(to: l.to) * 1.2
            context.insert(Leg(id: l.id, startUTC: l.start, endUTC: l.end, timeZoneID: l.timeZoneID,
                               fromVisitID: nil, toVisitID: nil, mode: l.mode, confidence: .medium,
                               distanceMeters: distance, distanceMethod: method, path: [l.from, l.to],
                               source: .imported, algorithmVersion: 0, modifiedAt: now))
            newLegs += 1
        }
        let all = visits.map(\.start) + legs.map(\.start)
        let range = all.min().map { TimeRange(start: $0, end: (visits.map(\.end) + legs.map(\.end)).max() ?? $0) }
        try save([.timeline], range: range)
        return (newVisits, newLegs)
    }

    public func recordImport(_ report: ImportReport, fileSize: Int, startedAt: Date, result: String) throws {
        let job = ImportJob(fileName: report.fileName, fileSize: fileSize, startedAt: startedAt)
        job.finishedAt = clock.now
        job.visitsCreated = report.visitsCreated
        job.legsCreated = report.legsCreated
        job.skippedRecent = report.skippedRecent
        job.skippedInvalid = report.skippedInvalid
        job.result = result
        context.insert(job)
        try save([.jobs])
    }

    public func importHistory() throws -> [String] {
        try context.fetch(FetchDescriptor<ImportJob>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])).map {
            "\($0.startedAt.formatted()) · \($0.fileName) · \($0.visitsCreated) visits, \($0.legsCreated) legs, "
                + "\($0.skippedRecent) recent, \($0.skippedInvalid) invalid · \($0.result ?? "")"
        }
    }

    // MARK: Notifications

    public func wasNotified(_ key: String) throws -> Bool {
        var d = FetchDescriptor<NotificationLog>(predicate: #Predicate { $0.subjectKey == key })
        d.fetchLimit = 1
        return try context.fetchCount(d) > 0
    }

    public func logNotification(kind: NotificationKind, key: String) throws {
        context.insert(NotificationLog(kind: kind, subjectKey: key, sentAt: clock.now))
        try context.save()
    }

    // MARK: Wake log and MetricKit

    public func logWake(reason: String, start: Date, result: String) throws {
        let ms = Int(clock.now.timeIntervalSince(start) * 1000)
        context.insert(WakeLog(time: start, reason: reason, durationMs: ms, result: result))
        stateRow(.lastWake, create: true)?.dateValue = start
        try context.save()
    }

    public func recentWakes(limit: Int = 200) throws -> [WakeEntry] {
        var d = FetchDescriptor<WakeLog>(sortBy: [SortDescriptor(\.time, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d).map {
            WakeEntry(id: $0.id, time: $0.time, reason: $0.reason, durationMs: $0.durationMs, result: $0.result)
        }
    }

    public func addMetricDay(day: Date, payload: Data) throws {
        context.insert(MetricDay(day: day, payload: payload))
        try context.save()
    }

    public func metricDays(limit: Int = 30) throws -> [(Date, Data)] {
        var d = FetchDescriptor<MetricDay>(sortBy: [SortDescriptor(\.day, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d).map { ($0.day, $0.payload) }
    }

    // MARK: Retention

    /// Deletes raw rows older than 365 days and wake log rows older than 30 days. Runs at most daily.
    public func runRetention(now: Date) throws {
        if let last = date(.lastRetentionRun), now.timeIntervalSince(last) < 20 * 3600 { return }
        let rawCutoff = now.addingTimeInterval(-365 * 86400)
        let logCutoff = now.addingTimeInterval(-30 * 86400)
        try context.delete(model: RawLocationSample.self, where: #Predicate { $0.time < rawCutoff })
        try context.delete(model: RawVisitEvent.self, where: #Predicate { $0.receivedAt < rawCutoff })
        try context.delete(model: RawMotionActivity.self, where: #Predicate { $0.start < rawCutoff })
        try context.delete(model: RawPedometerInterval.self, where: #Predicate { $0.start < rawCutoff })
        try context.delete(model: RawStatusEvent.self, where: #Predicate { $0.time < rawCutoff })
        try context.delete(model: WakeLog.self, where: #Predicate { $0.time < logCutoff })
        stateRow(.lastRetentionRun, create: true)?.dateValue = now
        stateRow(.rawRetainedFrom, create: true)?.dateValue = rawCutoff
        try save([.raw])
    }

    // MARK: Counts for Status

    public func rawCounts() throws -> (points: Int, visits: Int, motion: Int) {
        (try context.fetchCount(FetchDescriptor<RawLocationSample>()),
         try context.fetchCount(FetchDescriptor<RawVisitEvent>()),
         try context.fetchCount(FetchDescriptor<RawMotionActivity>()))
    }
}
