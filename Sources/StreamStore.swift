import Foundation
import CoreSpotlight
import RadioCore

// StreamType / StreamPlatform / Stream now live in RadioCore/StreamModel.swift
// — the on-disk contract of streams.json, shared with the testable
// StreamsFileStore. This file is only the ObservableObject app surface.

final class StreamStore: ObservableObject {
    @Published var streams: [Stream] = [] {
        didSet {
            audioStreams = streams.filter { $0.type == .audio }
            videoStreams = streams.filter { $0.type == .video }
            channelStreams = streams.filter { $0.type == .channel }
            youtubeChannels = channelStreams.filter { $0.platform == .youtube }
            twitchChannels = channelStreams.filter { $0.platform == .twitch }
            kickChannels = channelStreams.filter { $0.platform == .kick }
            otherChannels = channelStreams.filter { $0.platform == .other }
        }
    }
    private(set) var audioStreams: [Stream] = []
    private(set) var videoStreams: [Stream] = []
    private(set) var channelStreams: [Stream] = []
    private(set) var youtubeChannels: [Stream] = []
    private(set) var twitchChannels: [Stream] = []
    private(set) var kickChannels: [Stream] = []
    private(set) var otherChannels: [Stream] = []

    /// Non-nil when streams.json could not be used (or a save was refused).
    /// The UI must show it — before, these failures were invisible and the
    /// next save silently clobbered the user's file (audit 2026-12-28 F18).
    /// The exact bytes are still on disk: either in place (fixable, press
    /// Reload) or already preserved as streams.json.broken.
    @Published private(set) var fileProblem: String?

    private let fileStore: StreamsFileStore

    init() {
        let configDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/radio")
        fileStore = StreamsFileStore(fileURL: configDir.appendingPathComponent("streams.json"))

        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        // F27: one-time cleanup of the pre-fix `playerVolume_<url>` keys;
        // id-keyed entries are kept. Cheap, idempotent, startup-only.
        StreamVolumeStore.shared.sweepLegacyURLKeys()
        load()
    }

    func load() {
        let result = fileStore.load()
        fileProblem = result.problem
        guard result.problem == nil else { return }
        streams = result.streams
        StreamStore.indexForSpotlight(result.streams)
    }

    func save() {
        // Synchronous + atomic, per the iOS port's own comment
        // (ios/Radio/StreamStore.swift: "a real data-loss race where two rapid
        // detaches could write out of order"): the list is tiny (~KB), a
        // detached non-atomic write was strictly worse. A broken original is
        // preserved as streams.json.broken before anything is written; if that
        // preservation fails, nothing is overwritten and fileProblem says so.
        do {
            try fileStore.save(streams)
            fileProblem = nil
            StreamStore.indexForSpotlight(streams)
        } catch {
            fileProblem = "streams.json was NOT modified: \(error.localizedDescription)"
        }
    }

    // MARK: - Spotlight

    static let spotlightDomain = "ro.pom.radio.streams"

    static func indexForSpotlight(_ streams: [Stream]) {
        let items = streams.map { stream -> CSSearchableItem in
            let attrs = CSSearchableItemAttributeSet(contentType: .content)
            attrs.title = stream.name
            attrs.contentDescription = "Play \(stream.name) on Radio"
            let typeLabel: String
            switch stream.type {
            case .audio: typeLabel = "Audio Stream"
            case .video: typeLabel = "Video Stream"
            case .channel: typeLabel = "Channel"
            }
            attrs.keywords = ["radio", "stream", stream.name, typeLabel]
            return CSSearchableItem(
                uniqueIdentifier: stream.id.uuidString,
                domainIdentifier: spotlightDomain,
                attributeSet: attrs
            )
        }

        CSSearchableIndex.default().deleteSearchableItems(
            withDomainIdentifiers: [spotlightDomain]
        ) { _ in
            CSSearchableIndex.default().indexSearchableItems(items)
        }
    }

    func add(name: String, url: String, type: StreamType = .audio) {
        // F22: a new entry goes through the same trust rule as every update
        // path — a non-http(s) candidate is never persisted as playable.
        guard StreamSafety.acceptableNewStreamURL(url, pageUrl: nil) else { return }
        streams.append(Stream(name: name, url: url, type: type))
        save()
    }

    func delete(_ stream: Stream) {
        streams.removeAll { $0.id == stream.id }
        // F27: the volume key lived on past deletion for years (0 removeObject
        // calls repo-wide). Deletion is the reclaim point.
        StreamVolumeStore.shared.forget(stream.id)
        save()
    }

    /// True if a candidate URL is "tainted" and must NOT be persisted as a stream's
    /// playable url: either it is not a genuine http(s) URL (a resolver last-resort
    /// fallback), or it equals the stream's own source page (pageUrl) — the exact
    /// dead-page scenario where a source page URL would silently replace a working
    /// stream URL. Every path that writes ``streams[idx].url`` must go through this
    /// guard so the extension add/update handlers and the in-app refresh enforce the
    /// same rule.
    /// Non-http(s) or page-equal candidates must never become a stream's
    /// playable url. The rule itself moved to RadioCore/StreamModel.swift
    /// (`StreamSafety.refuseTainted`) so it is under test; this wrapper keeps
    /// the app-side call sites unchanged.
    static func refuseTainted(_ candidate: String, pageUrl: String?) -> Bool {
        StreamSafety.refuseTainted(candidate, pageUrl: pageUrl)
    }

    /// Update a stream's playable URL/referer/headers after a successful source-page refetch.
    /// Preserves id/name/type/pageUrl. Returns the updated stream, or nil if not found.
    ///
    /// Guard: the source page (pageUrl) is NOT a playable URL. If the caller passes a
    /// URL equal to the stream's own pageUrl (or a non-http(s) value — a resolver
    /// last-resort fallback), we refuse to overwrite the existing playable URL, so a
    /// dead page URL can never silently replace a working stream URL. Referer/headers
    /// are still updated in that case (they describe the source, not the playable URL).
    @discardableResult
    func applyRefreshedURL(id: UUID, url: String, referer: String?, headers: [String: String]?) -> Stream? {
        guard let idx = streams.firstIndex(where: { $0.id == id }) else { return nil }
        if !Self.refuseTainted(url, pageUrl: streams[idx].pageUrl) {
            streams[idx].url = url
        }
        streams[idx].referer = referer
        streams[idx].headers = headers
        save()
        return streams[idx]
    }

    func indexByPageUrl(_ pageUrl: String) -> Int? {
        streams.firstIndex(where: { $0.pageUrl == pageUrl })
    }
}
