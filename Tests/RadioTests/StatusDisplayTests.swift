import XCTest
@testable import RadioCore

/// F17: messages like "Failed" / "Reconnecting..." existed only in an
/// internal string no view read. Displaying them means deciding WHEN —
/// a successful playback writes the stream name itself, which is already
/// the line above, so it must not double.
final class StatusDisplayTests: XCTestCase {

    func testSilenceStaysSilent() {
        XCTAssertNil(StatusDisplay.line(statusText: "", streamName: "KEXP"))
        XCTAssertNil(StatusDisplay.line(statusText: "   ", streamName: "KEXP"))
    }

    func testPlainNameDoesNotDoubleTheNameLine() {
        // updateStatusText() sets statusText = currentStream?.name on a
        // successful playback start — that exact value must not re-render.
        XCTAssertNil(StatusDisplay.line(statusText: "KEXP", streamName: "KEXP"))
    }

    func testRealStatusMessagesAreShown() {
        XCTAssertEqual(StatusDisplay.line(statusText: "Failed — press play to retry", streamName: "KEXP"),
                       "Failed — press play to retry")
        XCTAssertEqual(StatusDisplay.line(statusText: "Reconnecting (2/5)...", streamName: "KEXP"),
                       "Reconnecting (2/5)...")
        // A failure before any stream name was ever set still must show.
        XCTAssertEqual(StatusDisplay.line(statusText: "Stream offline — press play to retry", streamName: nil),
                       "Stream offline — press play to retry")
    }
}
