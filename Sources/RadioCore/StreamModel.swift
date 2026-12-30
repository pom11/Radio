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
