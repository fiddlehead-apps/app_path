import Domain
import Foundation
import Store

/// "Distance per leg". Factors are starting values, set in phase 4.
public struct DistanceCalculator: Sendable {
    public struct Factors: Sendable {
        public var cycleFallback = 1.1
        public var vehicle = 1.2
        public var userModes = 1.1
        public var greatCircleFallback = 1.2
        public init() {}
    }

    let health: (any HealthDistanceProvider)?
    let factors: Factors

    public init(health: (any HealthDistanceProvider)?, factors: Factors = Factors()) {
        self.health = health
        self.factors = factors
    }

    /// Returns `nil` when the leg's current distance should stay (an imported leg with Google's distance).
    public func distance(for task: DistanceTask, steps: [RawSteps]) async -> (meters: Double?, method: DistanceMethod)? {
        if task.source == .imported, task.currentMethod == .google { return nil }
        let path = task.path
        let length = pathLength(path)
        let greatCircle = path.count >= 2 ? path.first!.distance(to: path.last!) : 0
        let hasRealPath = path.count > 2

        switch task.mode {
        case .walk, .run:
            if let d = await health?.distance(task.range, kind: .walkingRunning), d > 0 { return (d, .health) }
            let pedometer = pedometerDistance(task.range, steps: steps)
            if pedometer > 0 { return (pedometer, .pedometer) }
            return (length, .pathLength)
        case .cycle:
            if let d = await health?.distance(task.range, kind: .cycling), d > 0 { return (d, .health) }
            return (length * factors.cycleFallback, .pathLength)
        case .automotive:
            return (length * factors.vehicle, .pathLength)
        case .flight:
            return (greatCircle, .greatCircle)
        case .train, .bus, .tram, .subway, .ferry, .other:
            return hasRealPath ? (length * factors.userModes, .pathLength)
                : (greatCircle * factors.greatCircleFallback, .greatCircle)
        case .unknown:
            return (length, .pathLength)
        }
    }

    /// Pedometer intervals overlapping the leg, counted in proportion to the overlap.
    func pedometerDistance(_ range: TimeRange, steps: [RawSteps]) -> Double {
        steps.reduce(0) { sum, s in
            let r = TimeRange(start: s.start, end: s.end)
            guard let d = s.distance, r.duration > 0 else { return sum }
            return sum + d * r.overlap(with: range) / r.duration
        }
    }
}
