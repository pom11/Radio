import XCTest
@testable import RadioCore

/// Audit 2026-12-28 F27: per-stream volumes were keyed by URL, so a Refresh
/// that rotated the stream's url silently lost the saved volume, and dead
/// URL keys piled up with zero removeObject calls repo-wide. Volumes are
/// keyed by the stream id now (survives rotation), deletion forgets them,
/// and the old URL-keyed entries are swept once.
final class StreamVolumeStoreTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suiteName = "RadioTests.StreamVolumeStore"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testVolumeSurvivesURLRotationBecauseTheKeyIsTheID() {
        // applyRefreshedURL rotates `url` but preserves `id` — the volume key
        // must not contain the url at all.
        let store = StreamVolumeStore(defaults: defaults)
        let id = UUID()
        store.save(0.35, for: id)
        XCTAssertEqual(store.volume(for: id), 0.35)
        XCTAssertFalse(store.key(for: id).contains("/"), "the key must never embed a url")
    }

    func testForgetMakesTheVolumeGone() {
        let store = StreamVolumeStore(defaults: defaults)
        let id = UUID()
        store.save(0.5, for: id)
        store.forget(id)
        XCTAssertNil(store.volume(for: id))
    }

    func testSweepRemovesLegacyURLKeysAndKeepsIDKeys() {
        let store = StreamVolumeStore(defaults: defaults)
        let id = UUID()
        store.save(0.8, for: id)
        // The old shape: playerVolume_<url>.
        defaults.set(0.2, forKey: "playerVolume_http://cdn.example/dead.m3u8")
        store.sweepLegacyURLKeys()
        XCTAssertEqual(store.volume(for: id), 0.8, "id-keyed volume must survive the sweep")
        XCTAssertNil(defaults.object(forKey: "playerVolume_http://cdn.example/dead.m3u8"),
                     "legacy url-keyed volume must not linger")
    }

    func testSweepOnAnEmptyStoreIsHarmless() {
        StreamVolumeStore(defaults: defaults).sweepLegacyURLKeys()
    }
}
