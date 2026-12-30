import XCTest
@testable import Radio

/// The view half of F18 (iOS): the list surface must READ the store's
/// `fileProblem` signal — a red caption when something is wrong with
/// streams.json, and never a "No Streams" empty state standing in for a
/// broken file (that misreport is what macOS 4.5.7 shipped and what the
/// store was hardened against). `StreamsListPolicy` is the rule the list
/// renders by; these tests pin it, and pin it against a REAL store so the
/// signal feeding it is the same one ContentView reads.
final class StreamsListPolicyTests: XCTestCase {

    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("radio-policy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    // MARK: Policy matrix

    func testFileProblemCaptionFollowsTheSignalExactly() {
        XCTAssertFalse(StreamsListPolicy.showsFileProblem(fileProblem: nil))
        XCTAssertTrue(StreamsListPolicy.showsFileProblem(fileProblem: "streams.json could not be read"))
    }

    func testEmptyStateOnlySpeaksWhenTheFileIsClean() {
        // Empty AND clean: the "add a stream" invitation is true.
        XCTAssertTrue(StreamsListPolicy.showsEmptyState(streamsEmpty: true, fileProblem: nil))
        // Empty because the file is broken: the invitation is a LIE — this is
        // the F18 misreport (a corrupted list rendered as a fresh install).
        XCTAssertFalse(StreamsListPolicy.showsEmptyState(streamsEmpty: true, fileProblem: "broken"))
        // Non-empty: the list itself renders, never the empty state.
        XCTAssertFalse(StreamsListPolicy.showsEmptyState(streamsEmpty: false, fileProblem: nil))
        XCTAssertFalse(StreamsListPolicy.showsEmptyState(streamsEmpty: false, fileProblem: "broken"))
    }

    // MARK: Signal integrity against a real store

    /// A corrupted streams.json on a fresh launch: the store surfaces
    /// `fileProblem`, and the policy therefore shows the caption and SILENCES
    /// the empty state. Before this card existed, nothing on iOS read the
    /// signal at all — the error was real but invisible.
    func testCorruptFileDrivesCaptionNotEmptyState() throws {
        let fileURL = tempDir.appendingPathComponent("streams.json")
        try "not json at all {{{".data(using: .utf8)!.write(to: fileURL)

        let store = StreamStore(fileURL: fileURL)   // init calls load()
        XCTAssertTrue(store.streams.isEmpty)
        XCTAssertNotNil(store.fileProblem, "store must report the unreadable file")
        XCTAssertTrue(StreamsListPolicy.showsFileProblem(fileProblem: store.fileProblem))
        XCTAssertFalse(StreamsListPolicy.showsEmptyState(
            streamsEmpty: store.streams.isEmpty, fileProblem: store.fileProblem),
            "a broken streams.json must never render as a fresh install")
    }

    /// The Reload affordance's whole premise: the toolbar button calls
    /// `store.load()` and nothing else, so recovery in place must come from
    /// load() alone. Fix the bytes, re-load, and the caption's source signal
    /// goes away with the data reading back.
    func testReloadRecoversAFixedFileInPlace() throws {
        let fileURL = tempDir.appendingPathComponent("streams.json")
        let store = StreamStore(fileURL: fileURL)
        try store.save()   // creates a real (empty-list) streams.json

        // Corrupt it under the store, then load: problem shows.
        try "{{{ truncated".data(using: .utf8)!.write(to: fileURL)
        store.load()
        XCTAssertNotNil(store.fileProblem)
        XCTAssertTrue(StreamsListPolicy.showsFileProblem(fileProblem: store.fileProblem))

        // The user fixes the file (a valid one-stream list — id is required
        // by Stream's decoder), taps Reload.
        let fixed = #"[{"id":"\#(UUID().uuidString)","name":"Fixed FM","url":"https://example.com/fixed.mp3","type":"audio"}]"#
        try fixed.data(using: .utf8)!.write(to: fileURL)
        store.load()

        XCTAssertNil(store.fileProblem, "a fixed file must leave no open problem")
        XCTAssertFalse(StreamsListPolicy.showsFileProblem(fileProblem: store.fileProblem))
        XCTAssertEqual(store.streams.count, 1)
        XCTAssertEqual(store.streams.first?.name, "Fixed FM")
    }

    /// A save-side failure is ALSO a fileProblem (loadProblem stays nil —
    /// the file never existed for load to trip on): the caption rule is
    /// `loadProblem ?? saveProblem`, so the list shows whichever problem the
    /// store holds, not just the load-side one. The blocker recipe (parent is
    /// a regular file → every write ENOTDIRs) is the one proven in
    /// StreamStoreTests.
    func testSaveSideProblemAlsoDrivesTheCaption() throws {
        let blocker = tempDir.appendingPathComponent("blocker")
        try Data("not a directory".utf8).write(to: blocker)
        let store = StreamStore(fileURL: blocker.appendingPathComponent("streams.json"))

        XCTAssertNil(store.fileProblem, "a never-created file is not a problem at load")
        store.streams = [Stream(name: "Ghost", url: "https://example.com/g.mp3")]
        store.save()   // ENOTDIR: cannot write through a regular-file parent

        XCTAssertNotNil(store.saveProblem)
        XCTAssertNil(store.loadProblem)
        XCTAssertNotNil(store.fileProblem)
        XCTAssertTrue(StreamsListPolicy.showsFileProblem(fileProblem: store.fileProblem))
    }
}
