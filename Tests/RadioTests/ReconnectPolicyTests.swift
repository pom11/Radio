import XCTest
@testable import RadioCore

/// F16 second half: retries were unbounded at fixed 8/20 s (30 s proxied).
/// The policy caps attempts, grows the waits, and says when it is done so
/// the player can stop and wait for the user.
final class ReconnectPolicyTests: XCTestCase {

    func testWaitsGrowPerAttempt() {
        let policy = ReconnectPolicy()   // base 8, multiplier 2, cap 120, 5 attempts
        XCTAssertEqual(policy.delay(forAttempt: 1), 8)
        XCTAssertEqual(policy.delay(forAttempt: 2), 16)
        XCTAssertEqual(policy.delay(forAttempt: 3), 32)
        XCTAssertEqual(policy.delay(forAttempt: 4), 64)
        XCTAssertEqual(policy.delay(forAttempt: 5), 120, "grows but stays capped at maxDelay")
    }

    func testFailureKindCanSetItsOwnBase() {
        // 8 s was the paused-base, 20 s the stalled-base, 30 s the proxied-base.
        XCTAssertEqual(ReconnectPolicy(baseDelay: 20).delay(forAttempt: 1, base: 20), 20)
        XCTAssertEqual(ReconnectPolicy(baseDelay: 20).delay(forAttempt: 2, base: 20), 40)
        XCTAssertEqual(ReconnectPolicy(baseDelay: 20).delay(forAttempt: 3, base: 20), 80)
        XCTAssertEqual(ReconnectPolicy(baseDelay: 30).delay(forAttempt: 2, base: 30), 60)
    }

    func testStopsAfterMaxAttempts() {
        let policy = ReconnectPolicy()
        XCTAssertNotNil(policy.delay(forAttempt: 5))
        XCTAssertNil(policy.delay(forAttempt: 6), "the 6th retry must never be scheduled")
        XCTAssertTrue(policy.isExhausted(attempt: 6))
        XCTAssertFalse(policy.isExhausted(attempt: 5))
    }

    func testGibberishAttemptsNeverProduceADelay() {
        let policy = ReconnectPolicy()
        XCTAssertNil(policy.delay(forAttempt: 0))
        XCTAssertNil(policy.delay(forAttempt: -3))
    }

    private func policy_with(base: TimeInterval) -> ReconnectPolicy {
        ReconnectPolicy(baseDelay: base)
    }
}
