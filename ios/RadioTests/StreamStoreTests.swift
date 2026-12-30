import XCTest
@testable import Radio

final class StreamStoreTests: XCTestCase {

    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("radio-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    /// DEFINITION OF DONE: StreamStore persists/round-trips a stream
    /// (save → reload → equal).
    func testSaveReloadRoundTrip() throws {
        let fileURL = tempDir.appendingPathComponent("streams.json")

        let store = StreamStore(fileURL: fileURL)
        let stream = Stream(
            name: "Test FM",
            url: "https://example.com/stream.mp3",
            type: .audio,
            pageUrl: "https://example.com/",
            referer: "https://example.com/",
            headers: ["User-Agent": "Radio-iOS"]
        )
        store.streams.append(stream)
        store.save()

        // Give the detached save task a moment to write.
        let expectation = expectation(description: "save flushes")
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)

        // Reload into a fresh store bound to the same file.
        let reloaded = StreamStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.streams.count, 1)
        XCTAssertEqual(reloaded.streams[0], stream)
    }

    func testDetectType() {
        XCTAssertEqual(URLResolver.detectType("https://example.com/stream.mp3"), .audio)
        XCTAssertEqual(URLResolver.detectType("https://example.com/hls/live.m3u8"), .video)
        XCTAssertEqual(URLResolver.detectType("https://www.youtube.com/@channel"), .channel)
        XCTAssertEqual(URLResolver.detectType("https://www.youtube.com/watch?v=abc"), .video)
        XCTAssertEqual(URLResolver.detectType("http://icecast.local:8000/live"), .audio)
    }

    func testRefuseTainted() {
        // A pageUrl must never be accepted as a playable url, and neither may a
        // non-http(s) value.
        XCTAssertTrue(StreamStore.refuseTainted("https://example.com/", pageUrl: "https://example.com/"))
        XCTAssertTrue(StreamStore.refuseTainted("not a url", pageUrl: nil))
        XCTAssertFalse(StreamStore.refuseTainted("https://example.com/stream.mp3", pageUrl: "https://example.com/"))
        XCTAssertFalse(StreamStore.refuseTainted("https://example.com/stream.mp3", pageUrl: nil))
    }

    // MARK: - QR import (t_795847ff)
    //
    // These cover the DoD "string→stream→store" path: a decoded
    // AVCaptureMetadataObject.stringValue (the radio://add deep link produced by
    // the macOS QR export) is ingested through DeepLinkHandler.handle(string:),
    // the exact call the camera scanner makes.

    private func makeStore() -> StreamStore {
        StreamStore(fileURL: tempDir.appendingPathComponent("qr-streams-\\(UUID().uuidString).json"))
    }

    /// A freshly scanned QR adds the stream to the store (append semantics).
    func testQRIngestAppendsStream() {
        let store = makeStore()
        let handler = DeepLinkHandler(store: store)

        // This is byte-for-byte the deep-link form encoded into the macOS QR.
        let qr = "radio://add?url=https%3A%2F%2Fexample.com%2Fstream.mp3&name=Example%20FM&type=audio&pageUrl=https%3A%2F%2Fexample.com%2F&referer=https%3A%2F%2Fexample.com%2F"

        XCTAssertEqual(handler.handle(string: qr), .added)
        XCTAssertEqual(store.streams.count, 1)
        XCTAssertEqual(store.streams[0].name, "Example FM")
        XCTAssertEqual(store.streams[0].url, "https://example.com/stream.mp3")
        XCTAssertEqual(store.streams[0].type, .audio)
        XCTAssertEqual(store.streams[0].pageUrl, "https://example.com/")
    }

    /// Re-scanning the same stream's QR updates it instead of duplicating
    /// (the "update" semantics reused from the deep-link path).
    func testQRIngestUpdatesExistingPageUrl() {
        let store = makeStore()
        let handler = DeepLinkHandler(store: store)
        let qr = "radio://add?url=https%3A%2F%2Fexample.com%2Fstream.mp3&name=Example%20FM&type=audio&pageUrl=https%3A%2F%2Fexample.com%2F"

        XCTAssertEqual(handler.handle(string: qr), .added)
        XCTAssertEqual(store.streams.count, 1)

        // Same pageUrl but a changed playable url + name → updates in place.
        let qr2 = "radio://add?url=https%3A%2F%2Fexample.com%2Fnew.mp3&name=Renamed&type=audio&pageUrl=https%3A%2F%2Fexample.com%2F"
        XCTAssertEqual(handler.handle(string: qr2), .updated)
        XCTAssertEqual(store.streams.count, 1, "re-scan must not duplicate")
        XCTAssertEqual(store.streams[0].name, "Renamed")
        XCTAssertEqual(store.streams[0].url, "https://example.com/new.mp3")
    }

    /// A non-radio:// QR (or garbage) is rejected and mutates nothing.
    func testQRIngestRejectsNonRadio() {
        let store = makeStore()
        let handler = DeepLinkHandler(store: store)

        XCTAssertEqual(handler.handle(string: "https://example.com/notradio"), .ignored)
        XCTAssertEqual(handler.handle(string: "complete garbage"), .ignored)
        XCTAssertEqual(store.streams.count, 0)
    }

    // MARK: - streams.json trouble is surfaced, never swallowed (t_6e2c81b3)
    //
    // iOS twin of the macOS F18 fix (PR #2's RadioCore StreamsFileStore).
    // Before: a hand-edited streams.json with any malformed value was swallowed
    // by load()'s `try?` — the app came up with an empty list and looked like a
    // fresh install — and the next in-app add wrote over the user's file with
    // only the new stream. The three-part contract these tests hold:
    //
    //   1. a load error is surfaced (loadProblem), not swallowed into [].
    //   2. an unreadable file is never overwritten: the next save moves it
    //      aside FIRST as streams.json.broken (numbered ladder; an existing
    //      .broken file is never overwritten).
    //   3. save() goes through the explicit temp-file + replace path and a
    //      failing write is REPORTED (saveProblem) instead of hidden behind
    //      the bare `try? data.write(to:)` — and no temp file may survive
    //      either outcome. (Why not an inode check: Foundation's default
    //      `write(to:)` is already temp+rename, so inode identity is
    //      false-green on main; the honest red gap for 3 is the swallowed
    //      error surface.)
    //
    // No fakes anywhere: each test drives the real read / real write on a real
    // temp directory, because the bug lived in what the real reader and the
    // real writer do with errors.

    private var streamsFile: URL {
        tempDir.appendingPathComponent("streams.json")
    }

    /// Where a preserved unreadable original lands: `streams.json.broken`, then
    /// `streams.json.broken.2`, `.3` … for repeat incidents.
    private func brokenFile(_ incident: Int? = nil) -> URL {
        let suffix = incident.map { ".broken.\($0)" } ?? ".broken"
        return tempDir.appendingPathComponent("streams.json\(suffix)")
    }

    /// 1. A corrupt file must not look like a fresh install — the load error
    ///    has to surface. And load() itself touches nothing: the user can
    ///    still fix streams.json in place and Reload it back.
    func testUnreadableFileSurfacesLoadProblemInsteadOfEmptyList() throws {
        let corrupt = "{ \"streams\": [ "   // a hand-edit truncated mid-file
        try Data(corrupt.utf8).write(to: streamsFile)

        let store = StreamStore(fileURL: streamsFile)

        XCTAssertTrue(store.streams.isEmpty)
        XCTAssertNotNil(store.loadProblem,
                        "a broken file must never look like a fresh install — the load error has to surface")
        XCTAssertEqual(store.fileProblem, store.loadProblem)
        XCTAssertEqual(try String(contentsOf: streamsFile, encoding: .utf8), corrupt,
                       "load() must leave the broken bytes exactly where they are")
        XCTAssertFalse(FileManager.default.fileExists(atPath: brokenFile().path),
                       "load() alone must not move anything aside yet")
        XCTAssertNil(store.saveProblem, "nothing was saved; nothing may be reported about a save")
    }

    /// A missing file is NOT an error — a fresh install must stay silent.
    func testMissingFileLoadsEmptyWithoutAnyProblem() {
        let store = StreamStore(fileURL: streamsFile)
        XCTAssertTrue(store.streams.isEmpty)
        XCTAssertNil(store.loadProblem)
        XCTAssertNil(store.fileProblem)
    }

    /// Once the store is healthy again (bad file moved aside, fresh write
    /// succeeded), every problem flag must read nil — a surfaced problem must
    /// be able to go away.
    func testProblemFlagsClearOnceTheStoreIsHealthy() throws {
        try Data("{ broken".utf8).write(to: streamsFile)
        let store = StreamStore(fileURL: streamsFile)
        XCTAssertNotNil(store.loadProblem)

        store.add(name: "One", url: "https://example.com/one.mp3")   // moves the bad file aside, writes fresh

        XCTAssertNil(store.loadProblem)
        XCTAssertNil(store.fileProblem)
        XCTAssertNil(store.saveProblem)
    }

    /// 2. An unreadable file survives the next save as streams.json.broken,
    ///    and the freshly written list is readable in its place.
    func testSaveMovesAnUnreadableFileAsideBeforeOverwritingIt() throws {
        let corrupt = "{ \"streams\": [ "
        try Data(corrupt.utf8).write(to: streamsFile)

        let store = StreamStore(fileURL: streamsFile)
        store.add(name: "Fresh", url: "https://example.com/fresh.mp3")

        let preserved = try String(contentsOf: brokenFile(), encoding: .utf8)
        XCTAssertEqual(preserved, corrupt,
                       "the user's only copy of the old list must survive the next save")

        let reread = StreamStore(fileURL: streamsFile)
        XCTAssertEqual(reread.streams.map(\.name), ["Fresh"])
        XCTAssertNil(reread.loadProblem)
    }

    /// 2b. A second incident must not destroy the first one's evidence: the
    ///     numbered `.broken.N` ladder keeps every unreadable file ever seen.
    func testSecondUnreadableFileNeverOverwritesTheFirstBrokenOne() throws {
        let firstCorrupt = "{ first hand-edit"
        try Data(firstCorrupt.utf8).write(to: streamsFile)
        StreamStore(fileURL: streamsFile).add(name: "One", url: "https://example.com/one.mp3")

        // Simulate the next bad hand-edit landing on the now-valid file.
        let secondCorrupt = "[ second hand-edit"
        try Data(secondCorrupt.utf8).write(to: streamsFile)
        StreamStore(fileURL: streamsFile).add(name: "Two", url: "https://example.com/two.mp3")

        XCTAssertEqual(try String(contentsOf: brokenFile(), encoding: .utf8), firstCorrupt,
                       "the first broken file must not be overwritten")
        XCTAssertEqual(try String(contentsOf: brokenFile(2), encoding: .utf8), secondCorrupt,
                       "the second broken file must be preserved under a new name")
    }

    /// 3. A save that cannot complete must report it — main's bare
    ///    `try? data.write(to:)` hid this exact failure. The destination's
    ///    parent is made a regular file so the real write must fail (ENOTDIR).
    ///    And no temp file may survive the attempt.
    func testFailingSaveIsReportedNotSwallowed() throws {
        // Control: a real, writable destination saves clean, no flags set,
        // and no temp file survives.
        let store = StreamStore(fileURL: streamsFile)
        store.add(name: "One", url: "https://example.com/one.mp3")
        XCTAssertNil(store.saveProblem)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tempDir.path),
                       ["streams.json"], "no temp file may survive a save")

        // A path whose would-be parent is a regular file can never be written.
        var blocker = tempDir.appendingPathComponent("blocker")
        try Data("not a directory".utf8).write(to: blocker)
        blocker.appendPathExtension("json")   // blocker.json whose parent 'blocker' is a file
        let blocked = StreamStore(fileURL: blocker)
        blocked.streams.append(Stream(name: "Ghost", url: "https://example.com/g.mp3"))

        blocked.save()   // must fail, must not crash, must not stay silent

        XCTAssertNotNil(blocked.saveProblem,
                        "a failed write must surface (main's bare try? write hid it)")
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: tempDir.path)),
                       Set(["streams.json", "blocker"]),
                       "a temp file must never survive a failed save")
    }
}
