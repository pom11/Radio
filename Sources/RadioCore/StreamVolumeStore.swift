import Foundation

/// Per-stream stored volumes, keyed by the stream's stable `id` (UUID).
///
/// Audit 2026-12-28 F27: volumes were keyed by `playerVolume_<url>` and
/// nothing ever called removeObject — a Refresh that rotated the URL
/// silently reset the user's volume for that stream (the new url was a key
/// never written), and keys for dead urls accumulated forever.
///
/// Keying on the id (which applyRefreshedURL preserves across rotation)
/// fixes the reset; `forget(_:)` is called when a stream is deleted; and
/// `sweepLegacyURLKeys()` clears the pre-fix URL-keyed entries once, at
/// startup, so the old junk leaves with the fix instead of piling up.
public final class StreamVolumeStore: @unchecked Sendable {
    /// The app-wide instance; tests inject their own defaults suite.
    public static let shared = StreamVolumeStore()

    private static let prefix = "playerVolume_"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func key(for id: UUID) -> String { Self.prefix + id.uuidString }

    public func volume(for id: UUID) -> Float? {
        defaults.object(forKey: key(for: id)) as? Float
    }

    public func save(_ volume: Float, for id: UUID) {
        defaults.set(volume, forKey: key(for: id))
    }

    /// Drop a deleted stream's stored volume — the removeObject call the
    /// pre-fix code never made anywhere.
    public func forget(_ id: UUID) {
        defaults.removeObject(forKey: key(for: id))
    }

    /// Remove pre-fix keys of the form `playerVolume_<url>`: anything under
    /// the prefix whose suffix is not a UUID. id-keyed entries are kept.
    /// Safe to call repeatedly.
    public func sweepLegacyURLKeys() {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix(Self.prefix)
            && UUID(uuidString: String(key.dropFirst(Self.prefix.count))) == nil {
            defaults.removeObject(forKey: key)
        }
    }
}
