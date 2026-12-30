import Foundation

/// Owns the streams.json file: reading, atomic writing, and — the point of
/// this type — never letting a broken file be silently destroyed.
///
/// Before, a malformed `streams.json` made `load()` swallow the error, the
/// app looked like a fresh install with an empty list, and the next
/// in-app add/save overwrote the user's hand-edited file with only the new
/// stream (audit 2026-12-28 F18, README "Editing streams.json can lose
/// data"). The contract now:
///
///  - `load()` never throws and never loses bytes: an unreadable/undecodable
///    file stays exactly where it is, the load reports a `problem` string,
///    and the store records that a broken file is pending.
///  - `save()` preserves that file FIRST — moved aside as
///    `<file>.broken` (numbered if one already exists, never overwritten) —
///    and only then writes. If the original cannot be preserved, `save()`
///    throws and nothing is written.
///  - every write is atomic (`Data.write(options: .atomic)`), so a crash
///    mid-save cannot leave a half-written file either.
///
/// The broken bytes being left in place also makes recovery a zero-copy
/// operation: fix `streams.json` with an editor and reload — nothing has
/// moved yet as long as no save happened.
public final class StreamsFileStore {
    public let fileURL: URL

    /// The pending-broken flag is the promise that the unreadable original
    /// still exists somewhere (in place, or about to be moved aside).
    private var hasPendingBrokenFile = false

    public struct LoadResult: Equatable {
        public let streams: [Stream]
        /// Non-nil when the file could not be used. The file was NOT
        /// modified, NOT moved, and NOTHING will overwrite it until it is
        /// preserved as `<file>.broken` before the first save.
        public let problem: String?
    }

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public var brokenFileURL: URL {
        fileURL.deletingLastPathComponent()
            .appendingPathComponent(fileURL.lastPathComponent + ".broken")
    }

    /// Never throws: every failure mode of a real read (missing, unreadable,
    /// undecodable) is reported as a `LoadResult`, mirroring what callers used
    /// to get from `try?` — except the silent cases now carry a problem string.
    public func load() -> LoadResult {
        // Checked up front, NOT by pattern-matching the read error: a missing
        // file does not reliably surface as `CocoaError.fileNoSuchFile` from
        // Data(contentsOf:) (verified against the real error in tests), and
        // misclassifying it would report a brand-new install as broken.
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            hasPendingBrokenFile = false
            return LoadResult(streams: [], problem: nil)
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            hasPendingBrokenFile = true
            return LoadResult(streams: [], problem: problemText(for: error))
        }
        do {
            let decoded = try JSONDecoder().decode([Stream].self, from: data)
            hasPendingBrokenFile = false
            return LoadResult(streams: decoded, problem: nil)
        } catch {
            hasPendingBrokenFile = true
            return LoadResult(streams: [], problem: problemText(for: error))
        }
    }

    /// Encodes with the same formatting the file has always used
    /// (pretty-printed, sorted keys) and writes atomically.
    /// Throws if the pending broken file cannot be preserved first —
    /// losing the original is never an acceptable outcome.
    public func save(_ streams: [Stream]) throws {
        if hasPendingBrokenFile {
            try preserveBrokenFileIfNeeded()
            hasPendingBrokenFile = false
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(streams)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Moves the unreadable original aside as `<file>.broken`. If that name
    /// is taken (a previous incident already), takes `.broken.2`, `.broken.3`
    /// … — an older broken file is never overwritten.
    private func preserveBrokenFileIfNeeded() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return // the file went away on its own — nothing to preserve
        }
        var candidate = brokenFileURL
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = fileURL.deletingLastPathComponent()
                .appendingPathComponent("\(fileURL.lastPathComponent).broken.\(n)")
            n += 1
        }
        try FileManager.default.moveItem(at: fileURL, to: candidate)
    }

    private func problemText(for error: Error) -> String {
        "streams.json could not be read as a stream list (\(error.localizedDescription)). " +
        "The file is left untouched and will be kept aside as streams.json.broken before " +
        "the next save — fix the file and press Reload to recover it in place."
    }
}
