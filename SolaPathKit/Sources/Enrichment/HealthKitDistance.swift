import Domain
import Foundation
#if canImport(HealthKit)
import HealthKit

/// Walking, running and cycling distance from HealthKit (`HKStatisticsQueryDescriptor`, cumulative sum).
/// HealthKit doesn't reveal whether read access was denied, so "no samples" and "denied" both return `nil`.
public final class HealthKitDistance: HealthDistanceProvider, Sendable {
    let store = HKHealthStore()

    public init() {}

    public static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
    ]

    /// Asks for read access. Returns once the sheet is dismissed (or immediately if it was shown before).
    public func requestAuthorization() async -> Bool {
        guard Self.isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            return true
        } catch {
            return false
        }
    }

    /// Whether the app already asked (HealthKit only reveals that, not the answer).
    public func hasAsked() async -> Bool {
        guard Self.isAvailable else { return true }
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes)
        return status == .unnecessary
    }

    public func distance(_ range: TimeRange, kind: HealthDistanceKind) async -> Double? {
        guard Self.isAvailable else { return nil }
        let type = HKQuantityType(kind == .cycling ? .distanceCycling : .distanceWalkingRunning)
        let predicate = HKQuery.predicateForSamples(withStart: range.start, end: range.end, options: [])
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: type, predicate: predicate), options: .cumulativeSum)
        guard let stats = try? await descriptor.result(for: store),
              let sum = stats.sumQuantity()?.doubleValue(for: .meter()), sum > 0 else { return nil }
        return sum
    }
}
#endif
