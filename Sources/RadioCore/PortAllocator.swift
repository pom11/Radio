import Foundation

/// Reservation table for the local HLS-cast proxy ports.
///
/// Audit 2026-12-28 F19: a proxy that failed to start was never stored, and
/// nothing released its reserved port — every failed cast leaked one port
/// with no reclaim path, until casting died silently on an exhausted range.
/// Two fixes, both here, so they are under test:
///
/// 1. Release is honoured: a released reservation is visible to the next
///    allocation (callers must release on every failure path).
/// 2. Allocation is first-fit from the base port, so a reclaimed port is
///    actually reused instead of the range marching monotonically upward.
///
/// Extracted from CastProxy (which keeps its static façade) for the same
/// reason as ReconnectPolicy / StatusDisplay / StreamsFileStore: app-target
/// code cannot be imported by the test target.
public final class PortAllocator: @unchecked Sendable {
    /// Shared instance behind CastProxy.allocatePort()/releasePort().
    public static let shared = PortAllocator()

    private let lock = NSLock()
    private var used: Set<Int> = []
    private let basePort: Int
    /// Upper bound so a pathological set can never spin; the range is
    /// 9723..<65535 in practice, one reservation per live proxy.
    private let upperBound: Int

    public init(basePort: Int = 9723, upperBound: Int = 65_535) {
        self.basePort = basePort
        self.upperBound = upperBound
    }

    /// Reserve the lowest free port at or above the base.
    public func allocate() -> Int {
        lock.lock()
        defer { lock.unlock() }
        var port = basePort
        while used.contains(port) {
            port += 1
            precondition(port < upperBound, "cast port range exhausted")
        }
        used.insert(port)
        return port
    }

    /// Reclaim a reservation so the next allocate() may hand it out again.
    /// Idempotent: releasing an unreserved port is a no-op, never fatal.
    public func release(_ port: Int) {
        lock.lock()
        defer { lock.unlock() }
        used.remove(port)
    }

    /// Claim one specific port for a start about to bind it. Returns false if
    /// the port is reserved by someone else — the caller must not bind then.
    /// Already-mine is a no-op success.
    public func reserve(_ port: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used.contains(port) { return true }
        guard port >= basePort, port < upperBound else { return false }
        used.insert(port)
        return true
    }

    /// Visible for tests: is this port currently reserved?
    public func isReserved(_ port: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return used.contains(port)
    }
}
