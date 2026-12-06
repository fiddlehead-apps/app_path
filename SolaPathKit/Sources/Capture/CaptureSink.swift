import Domain
import Foundation

/// Where Capture sends what it recorded. The app target decides: the store once it can be read,
/// otherwise the pre-unlock buffer. `wake` asks the pipeline for a pass.
public struct CaptureSink: Sendable {
    public var record: @Sendable (RawTrace) async -> Void
    public var wake: @Sendable (RunReason) async -> Void

    public init(record: @escaping @Sendable (RawTrace) async -> Void, wake: @escaping @Sendable (RunReason) async -> Void) {
        self.record = record
        self.wake = wake
    }
}
