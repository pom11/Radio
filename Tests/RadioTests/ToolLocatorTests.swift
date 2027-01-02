import XCTest
@testable import RadioCore

/// F28: a helper tool installed outside the two Homebrew prefixes used to be
/// reported "missing" — both lookup sites only checked /opt/homebrew/bin and
/// /usr/local/bin. ToolLocator is the one shared lookup; these tests pin its
/// search order and coverage.
final class ToolLocatorTests: XCTestCase {

    private let home = "/fakehome"

    private func execSet(_ paths: Set<String>) -> (String) -> Bool {
        { paths.contains($0) }
    }

    func testHomebrewPrefixesKeepPriority() {
        // Present in both /usr/local/bin and a PATH entry: the earlier,
        // documented prefix must win (deterministic, not PATH-order-dependent).
        let found = ToolLocator.find(
            name: "yt-dlp",
            pathEnv: "/opt/custom/bin:/usr/local/bin",
            home: home,
            isExecutable: execSet([
                "/opt/custom/bin/yt-dlp",
                "/usr/local/bin/yt-dlp",
            ])
        )
        XCTAssertEqual(found, "/usr/local/bin/yt-dlp")
    }

    func testToolOnPathOutsideKnownPrefixesIsFound() {
        let found = ToolLocator.find(
            name: "ffmpeg",
            pathEnv: "/usr/bin:/bin:/opt/custom/bin",
            home: home,
            isExecutable: execSet(["/opt/custom/bin/ffmpeg"])
        )
        XCTAssertEqual(found, "/opt/custom/bin/ffmpeg")
    }

    func testMiseAndAsdfShimsAndUserBinsAreSearched() {
        let cases = [
            home + "/.local/bin/yt-dlp",
            home + "/bin/yt-dlp",
            home + "/.local/share/mise/shims/yt-dlp",
            home + "/.asdf/shims/yt-dlp",
        ]
        for expected in cases {
            let found = ToolLocator.find(
                name: "yt-dlp",
                pathEnv: "/usr/bin:/bin",   // a Finder-launched .app's minimal PATH
                home: home,
                isExecutable: execSet([expected])
            )
            XCTAssertEqual(found, expected, "expected \(expected) to be found without being on PATH")
        }
    }

    func testNotFoundReturnsNil() {
        let found = ToolLocator.find(
            name: "streamlink",
            pathEnv: "/usr/bin:/bin",
            home: home,
            isExecutable: execSet(["/somewhere/else/streamlink"])
        )
        XCTAssertNil(found)
    }

    func testSearchDirectoriesOrderAndDedup() {
        let dirs = ToolLocator.searchDirectories(
            pathEnv: "/usr/bin:/opt/homebrew/bin:",
            home: home
        )
        XCTAssertEqual(dirs.first, "/opt/homebrew/bin")
        XCTAssertEqual(dirs[1], "/usr/local/bin")
        XCTAssertEqual(dirs.count, dirs.reduce(into: [String]()) { r, d in if !r.contains(d) { r.append(d) } }.count)
        // exactly one /opt/homebrew/bin despite it also being on PATH
        XCTAssertEqual(dirs.filter { $0 == "/opt/homebrew/bin" }.count, 1)
        XCTAssertTrue(dirs.contains("/usr/bin"))
    }

    func testChildPathPutsSearchDirsBeforeOriginalPath() {
        let child = ToolLocator.childPath(pathEnv: "/usr/bin:/bin", home: home)
        let entries = child.split(separator: ":").map(String.init)
        XCTAssertEqual(entries.first, "/opt/homebrew/bin")
        XCTAssertEqual(entries.suffix(2), ["/usr/bin", "/bin"])
    }
}
