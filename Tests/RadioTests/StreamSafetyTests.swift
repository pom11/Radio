import XCTest
@testable import RadioCore

/// Audit 2026-12-28 F22: the radio://add UPDATE branch enforced the
/// tainted-URL rule; the NEW-entry branch appended raw. The rule now lives
/// in RadioCore (StreamSafety) so every add/update/append call site shares
/// one tested implementation.
final class StreamSafetyTests: XCTestCase {

    // The rule itself (moved verbatim from StreamStore, now under test).

    func testNonHTTPSchemeIsRefused() {
        XCTAssertTrue(StreamSafety.refuseTainted("file:///etc/passwd", pageUrl: nil))
        XCTAssertTrue(StreamSafety.refuseTainted("javascript:alert(1)", pageUrl: nil))
        XCTAssertTrue(StreamSafety.refuseTainted("", pageUrl: nil))
        XCTAssertTrue(StreamSafety.refuseTainted("htt://typo.example/x", pageUrl: nil),
                      "a scheme typo is not a genuine http(s) url")
    }

    func testPageEqualCandidateIsRefused() {
        let page = "https://example.com/watch"
        XCTAssertTrue(StreamSafety.refuseTainted(page, pageUrl: page),
                      "the source page is never a playable url")
        XCTAssertTrue(StreamSafety.refuseTainted(page + "  ", pageUrl: page),
                      "trimming must not smuggle a page-equal url past the guard")
    }

    func testGenuineDistinctURLIsAccepted() {
        XCTAssertFalse(StreamSafety.refuseTainted("https://cdn.example/stream.m3u8", pageUrl: "https://example.com/watch"))
        XCTAssertFalse(StreamSafety.refuseTainted("http://cdn.example/stream.mp3", pageUrl: nil))
    }

    // The F22 decision: a brand-new entry has no existing url to fall back
    // on, so a tainted candidate must refuse the whole add.

    func testNewStreamWithNonHTTPURLIsRefused() {
        XCTAssertFalse(StreamSafety.acceptableNewStreamURL("javascript:play()", pageUrl: nil))
        XCTAssertFalse(StreamSafety.acceptableNewStreamURL("https:/typo.example/x", pageUrl: nil))
    }

    func testNewStreamWhoseURLEqualsItsOwnPageIsRefused() {
        let page = "https://example.com/live"
        XCTAssertFalse(StreamSafety.acceptableNewStreamURL(page, pageUrl: page))
    }

    func testNewStreamWithPlayableURLIsAccepted() {
        XCTAssertTrue(StreamSafety.acceptableNewStreamURL("https://cdn.example/a.m3u8", pageUrl: "https://example.com/live"))
        XCTAssertTrue(StreamSafety.acceptableNewStreamURL("https://cdn.example/a.mp3", pageUrl: nil))
    }
}
