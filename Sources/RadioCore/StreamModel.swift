import Foundation

// The stream model. Lives in RadioCore so the persistence layer
// (StreamsFileStore) and every surface that consumes streams share one
// definition and the file format is unit-testable without the AppKit
// executable target. Codable shapes here are the on-disk contract of
// ~/.config/radio/streams.json — never change them casually.

public enum StreamType: String, Codable {
    case audio
    case video
    case channel
}

public enum StreamPlatform: String, CaseIterable {
    case youtube
    case twitch
    case kick
    case other

    public var label: String {
        switch self {
        case .youtube: return "YouTube"
        case .twitch: return "Twitch"
        case .kick: return "Kick"
        case .other: return "Channels"
        }
    }

    public var faviconDomain: String? {
        switch self {
        case .youtube: return "youtube.com"
        case .twitch: return "twitch.tv"
        case .kick: return "kick.com"
        case .other: return nil
        }
    }
}

public struct Stream: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var url: String
    public var type: StreamType
    public var pageUrl: String?
    public var referer: String?
    public var headers: [String: String]?

    public init(id: UUID = UUID(), name: String, url: String, type: StreamType = .audio, pageUrl: String? = nil, referer: String? = nil, headers: [String: String]? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.type = type
        self.pageUrl = pageUrl
        self.referer = referer
        self.headers = headers
    }

    // Backward-compatible decoding
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        url = try container.decode(String.self, forKey: .url)
        type = try container.decodeIfPresent(StreamType.self, forKey: .type) ?? .audio
        pageUrl = try container.decodeIfPresent(String.self, forKey: .pageUrl)
        referer = try container.decodeIfPresent(String.self, forKey: .referer)
        headers = try container.decodeIfPresent([String: String].self, forKey: .headers)
    }

    public var platform: StreamPlatform {
        let lower = url.lowercased()
        if lower.contains("youtube.com") || lower.contains("youtu.be") { return .youtube }
        if lower.contains("twitch.tv") { return .twitch }
        if lower.contains("kick.com") { return .kick }
        return .other
    }
}

/// The single trust rule for any URL about to become a stream's playable url.
/// A `radio://` deep link or a refresh may propose a URL; only a genuine
/// http(s) URL that is not the stream's own source page may be persisted as
/// playable. Audit 2026-12-28 F22: the deep-link add path enforced this rule
/// only when updating an existing entry — a NEW entry from a crafted link
/// still appended raw, planting a junk playable URL that every later refresh
/// then refuses to fix. Lives in RadioCore so the rule itself is testable
/// (same pattern as ReconnectPolicy / StatusDisplay / StreamsFileStore).
public enum StreamSafety {
    /// True if a candidate URL is "tainted" and must NOT be persisted as a
    /// stream's playable url: either it is not a genuine http(s) URL (a
    /// resolver last-resort fallback), or it equals the stream's own source
    /// page (pageUrl) — the exact dead-page scenario where a source page URL
    /// would silently replace a working stream URL.
    public static func refuseTainted(_ candidate: String, pageUrl: String?) -> Bool {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") else { return true }
        if let pageUrl {
            return trimmed == pageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return false
    }

    /// Accept/decide for a brand-new stream entry (no existing url to keep):
    /// a tainted candidate refuses the whole add.
    public static func acceptableNewStreamURL(_ candidate: String, pageUrl: String?) -> Bool {
        !refuseTainted(candidate, pageUrl: pageUrl)
    }
}
