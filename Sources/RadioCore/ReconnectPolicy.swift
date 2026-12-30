import Foundation

/// Bounded, growing-delay policy for stream reconnect attempts
/// (audit 2026-12-28 F16: a dead address used to be retried forever at
/// fixed 8/20 s intervals — no attempt cap, no growing waits, no stopped
/// state).
///
/// attempt is 1-based: the first retry waits `base` seconds, then each
/// retry's wait is `multiplier`× larger, capped at `maxDelay`. After
/// `maxAttempts` retries the policy returns nil / reports exhausted, and
/// the caller enters its stopped state — nothing is scheduled again until
/// the user explicitly starts playback over.
public struct ReconnectPolicy: Equatable {
    public let maxAttempts: Int
    public let baseDelay: TimeInterval
    public let multiplier: Double
    public let maxDelay: TimeInterval

    public init(maxAttempts: Int = 5, baseDelay: TimeInterval = 8,
                multiplier: Double = 2, maxDelay: TimeInterval = 120) {
        self.maxAttempts = maxAttempts
        self.baseDelay = baseDelay
        self.multiplier = multiplier
        self.maxDelay = maxDelay
    }

    /// nil once the attempt cap is reached; otherwise this retry's delay.
    /// `base` overrides the default for callers whose first delay depends
    /// on the failure kind (8 s paused, 20 s stalled, 30 s proxied — the
    /// values this policy replaced); the growth and the cap are theirs too.
    public func delay(forAttempt attempt: Int, base overrideBase: TimeInterval? = nil) -> TimeInterval? {
        guard attempt >= 1, attempt <= maxAttempts else { return nil }
        let base = overrideBase ?? baseDelay
        return min(base * pow(multiplier, Double(attempt - 1)), maxDelay)
    }

    public func isExhausted(attempt: Int) -> Bool {
        attempt > maxAttempts
    }
}
