import Domain
import Foundation

/// How CoreMotion activity flags map to one motion type, and stable IDs so copying the same history
/// twice creates no duplicates.
public enum MotionMapping {
    /// When several flags are set, the first match wins: automotive, cycling, running, walking, stationary.
    public static func type(automotive: Bool, cycling: Bool, running: Bool, walking: Bool, stationary: Bool) -> MotionType {
        if automotive { return .automotive }
        if cycling { return .cycling }
        if running { return .running }
        if walking { return .walking }
        if stationary { return .stationary }
        return .unknown
    }

    public static func id(start: Date, type: MotionType) -> UUID {
        StableID.v5("motion|\(Int(start.timeIntervalSince1970 * 1000))|\(type.rawValue)")
    }

    public static func stepsID(start: Date, end: Date) -> UUID {
        StableID.v5("steps|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))")
    }
}
