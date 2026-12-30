import XCTest
@testable import RadioCore

// Same Foundation.Stream ambiguity the app target documents in
// Sources/RadioCoreBridge.swift — resolved per-file in the test module.
typealias Stream = RadioCore.Stream

/// Covers audit finding F18: a broken streams.json used to load as an empty
/// list (error swallowed by `try?`) and the next save() overwrote the user's
/// hand-edited file. These tests pin the new contract: the file's bytes are
/// never lost, the broken original is kept aside as streams.json.broken
/// before the first save, writes are atomic, and every failure reports a
/// problem string instead of silence.
final class StreamsFileStoreTests: XCTestCase {

    private var dirURL: URL!
    private var fileURL: URL!

    override func setUpWithError() throws {
        dirURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("StreamsFileStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        fileURL = dirURL.appendingPathComponent("streams.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dirURL)
    }

    // MARK: - Helpers

    private func writeRaw(_ text: String) throws {
        try text.data(using: .utf8)!.write(to: fileURL)
    }

    private func rawContents(of url: URL) throws -> String {
        String(data: try Data(contentsOf: url), encoding: .utf8) ?? ""
    }

    // MARK: - load()

    func testMissingFileLoadsEmptyWithoutProblem() {
        let store = StreamsFileStore(fileURL: fileURL)
        let result = store.load()
        XCTAssertEqual(result.streams, [])
        XCTAssertNil(result.problem)
    }

    func testValidFileLoadsStreams() throws {
        let stream = Stream(name: "KEXP", url: "https://example.org/kexp.aac")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode([stream]).write(to: fileURL)

        let store = StreamsFileStore(fileURL: fileURL)
        let result = store.load()
        XCTAssertEqual(result.streams, [stream])
        XCTAssertNil(result.problem)
    }

    /// THE F18 regression: a malformed file used to be indistinguishable
    /// from "no file" — empty list, no signal, next save clobbers. Now the
    /// bytes stay on disk untouched and the caller gets a problem string.
    func testBrokenJSONKeepsFileInPlaceAndReportsProblem() throws {
        try writeRaw("[ {\"id\": \"not-a-uuid\", \"name\": 42") // truncated + wrong types
        let store = StreamsFileStore(fileURL: fileURL)

        let result = store.load()

        XCTAssertEqual(result.streams, [])
        XCTAssertNotNil(result.problem, "a broken file must never look like a fresh install")
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: fileURL.path),
            "load() must not remove or move the broken file"
        )
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("streams.json.broken").path),
            "load() alone must not move anything aside yet — the user can still fix the file in place"
        )
    }

    func testReloadAfterFixingFileInPlaceClearsProblem() throws {
        try writeRaw("[ truncated")
        let store = StreamsFileStore(fileURL: fileURL)
        XCTAssertNotNil(store.load().problem)

        let good = Stream(name: "Fixed", url: "https://example.org/fixed.m3u8")
        try JSONEncoder().encode([good]).write(to: fileURL)

        let result = store.load()
        XCTAssertEqual(result.streams, [good])
        XCTAssertNil(result.problem)
    }

    // MARK: - save()

    func testSaveMovesBrokenOriginalAsideBeforeWriting() throws {
        try writeRaw("[ broken on purpose")
        let store = StreamsFileStore(fileURL: fileURL)
        _ = store.load() // detects the problem, exactly like app launch

        let fresh = Stream(name: "New", url: "https://example.org/new.aac")
        try store.save([fresh])

        let broken = dirURL.appendingPathComponent("streams.json.broken")
        XCTAssertEqual(try rawContents(of: broken), "[ broken on purpose",
                       "the unreadable original must survive byte-identical under .broken")
        let reloaded = try JSONDecoder().decode([Stream].self, from: Data(contentsOf: fileURL))
        XCTAssertEqual(reloaded, [fresh], "the new list is written only after the original is preserved")
    }

    func testSaveWithNoPendingProblemDoesNotCreateBrokenFile() throws {
        let store = StreamsFileStore(fileURL: fileURL)
        _ = store.load() // missing file — nothing pending

        try store.save([Stream(name: "A", url: "https://example.org/a.aac")])

        XCTAssertFalse(FileManager.default.fileExists(
            atPath: dirURL.appendingPathComponent("streams.json.broken").path))
    }

    func testExistingBrokenFileIsNeverOverwritten() throws {
        let sentinel = "the first incident's bytes"
        try sentinel.data(using: .utf8)!
            .write(to: dirURL.appendingPathComponent("streams.json.broken"))
        try writeRaw("[ second incident")
        let store = StreamsFileStore(fileURL: fileURL)
        _ = store.load()

        try store.save([Stream(name: "B", url: "https://example.org/b.aac")])

        XCTAssertEqual(
            try rawContents(of: dirURL.appendingPathComponent("streams.json.broken")),
            sentinel, "an older preserved file must never be clobbered")
        XCTAssertEqual(
            try rawContents(of: dirURL.appendingPathComponent("streams.json.broken.2")),
            "[ second incident", "the new broken file must still be kept, numbered")
    }

    func testSaveWritesValidReadableJSON() throws {
        let store = StreamsFileStore(fileURL: fileURL)
        let streams = [
            Stream(name: "A", url: "https://example.org/a.aac"),
            Stream(name: "B", url: "https://example.org/b.m3u8", type: .video, pageUrl: "https://example.org/b"),
        ]
        try store.save(streams)

        // Reload through the same store: what we wrote must be loadable again.
        let reopened = StreamsFileStore(fileURL: fileURL)
        let result = reopened.load()
        XCTAssertEqual(result.streams, streams)
        XCTAssertNil(result.problem)
        // And only the final file is in the directory — an atomic write
        // leaves no temporary debris beside it.
        let names = try FileManager.default.contentsOfDirectory(atPath: dirURL.path)
        XCTAssertEqual(names, ["streams.json"])
    }
}
