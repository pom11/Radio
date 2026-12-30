import XCTest
@testable import RadioCore

/// F16: the resolver could never fail — `StreamProbe.resolve` ended in an
/// unconditional fallback that typed any unmatched URL "audio/aac, live",
/// so a dead address looked resolved, "Failed" was unreachable code, and
/// the reconnect loop retried the bogus result forever. These pin the
/// falsifiable rule: a direct result exists only if a probe observed the
/// address answering, with what the probe actually saw.
final class StreamResolutionTests: XCTestCase {

    func testNoProbeNoProclaim() {
        XCTAssertNil(
            StreamResolution.directPlayableResult(url: "http://127.0.0.1:1/dead", probe: nil),
            "an address nothing answered must resolve to a real failure, never to itself typed 'live'"
        )
    }

    func testAnsweringProbeResolvesWithObservedFacts() {
        let result = StreamResolution.directPlayableResult(
            url: "https://stream.example.org/live",
            probe: StreamProbeFacts(contentType: "audio/mpeg", title: "Example FM")
        )
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.url, "https://stream.example.org/live")
        XCTAssertEqual(result?.cast_url, "https://stream.example.org/live")
        XCTAssertEqual(result?.content_type, "audio/mpeg",
                       "the content type must be the observed one, not the fabricated 'audio/aac'")
        XCTAssertEqual(result?.title, "Example FM")
        XCTAssertTrue(result?.is_live ?? false)
        XCTAssertEqual(result?.format, "http")
    }

    func testEmptyTitlePassesThroughLikeTheRealProbeDoes() {
        // The real httpProbeResolve returns title "" when no icy-name header
        // is present — a fake must behave like the function it replaces.
        let result = StreamResolution.directPlayableResult(
            url: "https://stream.example.org/plain",
            probe: StreamProbeFacts(contentType: "audio/ogg", title: "")
        )
        XCTAssertEqual(result?.title, "")
    }

    func testOnlyHLSIsALiteralTrustedManifest() {
        // F3: the old check trusted ".mpd" as a literal manifest and skipped
        // the probe, persisting dead DASH URLs as "verified".
        XCTAssertTrue(StreamResolution.isLiteralHLSManifest("https://cdn.example.org/live/master.m3u8"))
        XCTAssertTrue(StreamResolution.isLiteralHLSManifest("https://cdn.example.org/master.m3u8?token=abc"))
        XCTAssertFalse(StreamResolution.isLiteralHLSManifest("https://cdn.example.org/manifest.mpd"),
                       "DASH is never trusted without verification — AVPlayer cannot play it either way")
    }
}
