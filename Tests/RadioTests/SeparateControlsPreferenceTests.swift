import XCTest
@testable import RadioCore

/// Audit 2026-12-28 F25: with nothing playing, the Separate Volume Control
/// toggle looped over zero players and changed nothing; the view then read
/// `activePlayer?.separateControls ?? true`, so the switch snapped back and
/// the user got no signal. The preference now exists independently of any
/// player: it is readable with an empty player list, and a fresh reader
/// sees the value a previous writer left behind.
final class SeparateControlsPreferenceTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suiteName = "RadioTests.SeparateControlsPreference"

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

    func testUnsetMeansOn() {
        let pref = SeparateControlsPreference(defaults: defaults)
        XCTAssertTrue(pref.preferred, "unset keeps the documented default (on)")
    }

    func testTogglePersistsWithNoPlayersInvolved() {
        let pref = SeparateControlsPreference(defaults: defaults)
        pref.preferred = false
        // A brand-new instance — i.e. a player started later, or the view's
        // getter while nothing is playing — sees the stored choice.
        XCTAssertEqual(SeparateControlsPreference(defaults: defaults).preferred, false)
    }

    func testTogglingBackToOnPersistsToo() {
        let pref = SeparateControlsPreference(defaults: defaults)
        pref.preferred = false
        pref.preferred = true
        XCTAssertEqual(SeparateControlsPreference(defaults: defaults).preferred, true)
    }
}
