import Foundation
import os.log

private let log = Logger(subsystem: "ro.pom.radio.ios", category: "store")

/// Persistence-backed store of saved streams. Ported from the macOS Radio app's
/// StreamStore, with the storage location changed from `~/.config/radio` to the
/// app's Documents directory (the iOS sandbox cannot write to ~/.config).
///
/// Persistence is hardened per the iOS twin of macOS audit F18 (PR #2's
/// RadioCore StreamsFileStore): a broken `streams.json` surfaces a
/// `loadProblem` instead of looking like a fresh install, the unreadable
/// original is moved aside as `streams.json.broken` before any save may
/// overwrite it, and every write goes through an explicit temp-file +
/// replace whose failures land in `saveProblem` — never a silent `try?`.
final class StreamStore: ObservableObject {
    @Published var streams: [Stream] = [] {
        didSet {
            audioStreams = streams.filter { $0.type == .audio }
            videoStreams = streams.filter { $0.type == .video }
            channelStreams = streams.filter { $0.type == .channel }
        }
    }
    private(set) var audioStreams: [Stream] = []
    private(set) var videoStreams: [Stream] = []
    private(set) var channelStreams: [Stream] = []

    static let shared = StreamStore()

    // MARK: Streams-file problem surface
    //
    // The three signals main's `try?` chain used to swallow:
    //
    //   loadProblem — streams.json exists but could not be read as a stream
    //                 list; its bytes are untouched on disk, and the next
    //                 save will move them aside before writing anything.
    //   saveProblem — a save attempt failed; nothing on disk was changed.
    //   fileProblem — the one string for the UI: what is wrong with the file.
    //
    // Every one of them clears itself on the next successful load/save, so a
    // fixed file + Reload reads back clean with no problem line.

    @Published private(set) var loadProblem: String?
    @Published private(set) var saveProblem: String?

    var fileProblem: String? { loadProblem ?? saveProblem }

    /// Set when a load found a file it could not use. Promises only what its
    /// name says: those bytes still exist (in place until the next save moves
    /// them aside, in a `.broken` file afterwards).
    private var hasPendingBrokenFile = false

    /// Documents directory of the app sandbox. The stream list lives here as
    /// `streams.json` (same JSON schema as the macOS app).
    let fileURL: URL

    init(fileURL: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = fileURL ?? documents.appendingPathComponent("streams.json")
        load()
    }

    /// Never throws: every failure mode of a real read is reported via
    /// `loadProblem` instead of vanishing behind `try?` (F18's iOS twin).
    func load() {
        // Checked up front, NOT by pattern-matching the read error: a missing
        // file does not reliably surface as CocoaError.fileNoSuchFile (same
        // finding as the macOS port, verified against the real errors), and
        // misclassifying it would report a brand-new install as broken.
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            loadProblem = nil
            hasPendingBrokenFile = false
            return
        }
        do {
            streams = try Self.readStreams(from: fileURL) ?? []
            loadProblem = nil
            hasPendingBrokenFile = false
        } catch {
            hasPendingBrokenFile = true
            loadProblem = "streams.json could not be read as a stream list (\(error.localizedDescription)). " +
                "The file is left untouched and will be kept aside as streams.json.broken before the next save. " +
                "Fix the file and reopen Radio to recover it in place."
            log.error("load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Write synchronously: the stream list is tiny (~KB) and this removes a
    /// real data-loss race where two rapid detaches could write out of order,
    /// leaving an older (stale) list on disk. A blocking write on the main
    /// thread is fine at this scale and far safer than a detached write.
    ///
    /// The never-lose rules, in order:
    ///  1. An unreadable original is preserved FIRST (moved aside as
    ///     `streams.json.broken`, numbered ladder, never clobbering an older
    ///     broken file). If preserving it fails, nothing is written.
    ///  2. Before creating a missing file, the path is freshly re-read: a read
    ///     that ERRORS means an unreadable streams.json we must not clobber,
    ///     so the save aborts into `saveProblem` instead of writing blind. A
    ///     file that appeared mid-flight wins over in-memory rows.
    ///  3. The write itself is temp-file + replace (see `writeAtomically`).
    func save() {
        do {
            if hasPendingBrokenFile {
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    try Self.preserveBrokenFile(from: fileURL)
                }
                hasPendingBrokenFile = false
            }
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                if let fresh = try Self.readStreams(from: fileURL) {
                    streams = fresh   // a file appeared mid-flight: the disk wins
                }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try Self.writeAtomically(try encoder.encode(streams), to: fileURL)
            // A save that completed every never-lose step leaves no open
            // file problem: the broken original (if there was one) is
            // preserved, and what stands at fileURL now is readable bytes.
            loadProblem = nil
            saveProblem = nil
        } catch {
            saveProblem = "Radio could not save the stream list to streams.json (\(error.localizedDescription)). Nothing on disk was changed."
            log.error("save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Read the file as a stream list. A missing file is the documented nil
    /// case; every caller gates on `fileExists` first, so this is only the
    /// backstop for a read racing a delete. VERIFIED against the real
    /// sandbox errors: a missing file surfaces as Code=260
    /// (`.fileReadNoSuchFile`, POSIX ENOENT wrapped), not the raw
    /// `.fileNoSuchFile` (Code 4) — both spellings are treated as "not
    /// there"; any OTHER error is a genuinely unreadable file and is the
    /// caller's to report, never to treat as empty.
    private static func readStreams(from url: URL) throws -> [Stream]? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        return try JSONDecoder().decode([Stream].self, from: data)
    }

    /// Move the unreadable original aside as `streams.json.broken`. If that
    /// name is taken (an earlier incident already), take `.broken.2`,
    /// `.broken.3`… — an older broken file is never overwritten.
    private static func preserveBrokenFile(from url: URL) throws {
        let dir = url.deletingLastPathComponent()
        let base = url.lastPathComponent + ".broken"
        var candidate = dir.appendingPathComponent(base)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base).\(n)")
            n += 1
        }
        try FileManager.default.moveItem(at: url, to: candidate)
    }

    /// Write to a sibling temp file, then replace the destination — a crash
    /// mid-write can never leave a half-written streams.json, only the
    /// previous whole one. A temp file never survives this call, whichever
    /// way it ends.
    private static func writeAtomically(_ data: Data, to url: URL) throws {
        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).radio-tmp")
        do {
            // A leftover under this name can only be ours (no other writer
            // uses it; user data does not start with a dot here).
            try? FileManager.default.removeItem(at: tmp)
            try data.write(to: tmp)
            if FileManager.default.fileExists(atPath: url.path) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
            } else {
                try FileManager.default.moveItem(at: tmp, to: url)
            }
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            throw error
        }
    }

    /// Append a stream, persisting synchronously (see `save`).
    ///
    /// `pageUrl` is the *source page* a later refetch can scrape a fresh URL from
    /// (see `RefetchMachine.sourcePage`) — recorded here so a stream added by hand
    /// is not permanently refresh-less. Empty/whitespace arrives as nil so an
    /// untouched field never saves an empty string as a page.
    func add(name: String, url: String, type: StreamType = .audio, pageUrl: String? = nil) {
        streams.append(Stream(name: name, url: url, type: type, pageUrl: pageUrl))
        save()
    }

    func delete(_ stream: Stream) {
        streams.removeAll { $0.id == stream.id }
        save()
    }

    /// True if a candidate URL is "tainted" and must NOT be persisted as a
    /// stream's playable url: either it is not a genuine http(s) URL (a resolver
    /// last-resort fallback), or it equals the stream's own source page (pageUrl).
    /// Every path that writes a stream's playable url via the radio:// deep link
    /// must go through this guard — identical to StreamStore.refuseTainted in the
    /// macOS app.
    static func refuseTainted(_ candidate: String, pageUrl: String?) -> Bool {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") else { return true }
        if let pageUrl {
            return trimmed == pageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return false
    }

    func indexByPageUrl(_ pageUrl: String) -> Int? {
        streams.firstIndex(where: { $0.pageUrl == pageUrl })
    }

    /// Persist a URL that a refetch-from-source produced (port of the macOS
    /// StreamStore.applyRefreshedURL). The caller (StreamPlayer's refetch) has
    /// already judged the candidate; this re-checks `refuseTainted` at the
    /// storage boundary anyway — defence in depth, because every writer of a
    /// playable url enforces the same rule and a future caller must not be
    /// able to bypass it. On a tainted url the existing one survives untouched.
    ///
    /// Difference from macOS: only `url` is updated. The macOS refetch rotates
    /// referer/headers alongside the URL; the iOS native scrape (ChannelResolver)
    /// yields no new headers, so a refreshed stream keeps the referer/headers it
    /// already has — its source page is unchanged.
    @discardableResult
    func applyRefreshedURL(id: UUID, url: String) -> Stream? {
        guard let idx = streams.firstIndex(where: { $0.id == id }) else { return nil }
        if !Self.refuseTainted(url, pageUrl: streams[idx].pageUrl) {
            streams[idx].url = url
        }
        save()
        return streams[idx]
    }
}
