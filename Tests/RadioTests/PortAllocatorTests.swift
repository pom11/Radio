import XCTest
@testable import RadioCore

/// Audit 2026-12-28 F19: a proxy that failed to start was never stored and
/// its reserved port never released — every failed cast leaked one port with
/// no reclaim path. The reservation table moved to RadioCore (PortAllocator)
/// so the release-and-reuse contract that makes the release meaningful is
/// under test: a released port must actually be handed out again.
final class PortAllocatorTests: XCTestCase {

    func testAllocateHandsOutLowestFreePort() {
        let a = PortAllocator(basePort: 9723)
        XCTAssertEqual(a.allocate(), 9723)
        XCTAssertEqual(a.allocate(), 9724)
        XCTAssertTrue(a.isReserved(9723))
        XCTAssertTrue(a.isReserved(9724))
    }

    func testReleasedPortIsReusedByTheNextAllocate() {
        // The old allocator only ever marched upward: releasing changed
        // nothing observable, and a failed cast's port was gone for good.
        let a = PortAllocator(basePort: 9723)
        let first = a.allocate()   // 9723
        _ = a.allocate()           // 9724
        a.release(first)
        XCTAssertFalse(a.isReserved(first))
        XCTAssertEqual(a.allocate(), first, "a reclaimed port must be re-handable, not skipped forever")
    }

    func testReleaseOfUnknownPortIsANoOp() {
        let a = PortAllocator(basePort: 9723)
        a.release(59999)   // never allocated — must not trap
        XCTAssertEqual(a.allocate(), 9723)
    }

    func testReserveClaimsAFreePortAndToleratesAnAlreadyClaimedOne() {
        let a = PortAllocator(basePort: 9723)
        XCTAssertTrue(a.reserve(9730), "a free port can be claimed explicitly")
        XCTAssertTrue(a.reserve(9730), "already-claimed is a no-op success")
        XCTAssertFalse(a.reserve(70_000), "outside the port range is refused")
    }

    func testAllocateNeverHandsOutASpecificallyReservedPort() {
        let a = PortAllocator(basePort: 9723)
        a.release(9723)                 // no-op (nothing reserved yet)
        XCTAssertTrue(a.reserve(9723))   // a startProxy re-claimed it
        XCTAssertEqual(a.allocate(), 9724, "first-fit must skip a specifically-held port")
    }
}
