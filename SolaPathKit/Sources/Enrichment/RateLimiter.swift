import Foundation

/// One limiter for every MapKit call ("Job queue"): one request per second; when MapKit reports
/// throttling, the delay doubles from 2 seconds up to 10 minutes, and resets after 20 successes in a row.
public actor RateLimiter {
    public struct Config: Sendable {
        public var interval: TimeInterval = 1
        public var firstBackoff: TimeInterval = 2
        public var maxBackoff: TimeInterval = 600
        public var successesToReset = 20
        public init() {}
    }

    let config: Config
    let now: @Sendable () -> Date
    let sleep: @Sendable (TimeInterval) async throws -> Void
    private var nextAllowed: Date = .distantPast
    private(set) var backoff: TimeInterval?
    private var successStreak = 0

    public init(config: Config = Config(), now: @escaping @Sendable () -> Date = { Date() },
                sleep: @escaping @Sendable (TimeInterval) async throws -> Void = {
                    try await Task.sleep(for: .seconds($0))
                }) {
        self.config = config
        self.now = now
        self.sleep = sleep
    }

    /// The current delay between requests.
    public var delay: TimeInterval { backoff ?? config.interval }

    /// Waits until the next request may go out, then reserves that slot.
    public func acquire() async throws {
        let wait = nextAllowed.timeIntervalSince(now())
        nextAllowed = max(nextAllowed, now()).addingTimeInterval(delay)
        if wait > 0 { try await sleep(wait) }
    }

    /// When the next request could go out, without waiting.
    public var nextSlot: Date { max(nextAllowed, now()) }

    public func reportSuccess() {
        successStreak += 1
        if successStreak >= config.successesToReset {
            backoff = nil
            successStreak = 0
        }
    }

    public func reportThrottled() {
        successStreak = 0
        backoff = min(config.maxBackoff, backoff.map { $0 * 2 } ?? config.firstBackoff)
        nextAllowed = now().addingTimeInterval(delay)
    }
}
