import Foundation

/// What a successful network probe actually observed about an address.
/// Mirrors the real `StreamProbe.httpProbeResolve` return shape
/// (`(contentType: String, title: String)?`) — nil-facts means the
/// address did not answer, exactly as the real probe signals it.
public struct StreamProbeFacts: Equatable {
    public let contentType: String
    public let title: String

    public init(contentType: String, title: String) {
        self.contentType = contentType
        self.title = title
    }
}

/// The outcome of resolving a stream URL to a playable one.
public struct ResolveResult: Decodable {
    public let url: String
    public let cast_url: String?
    public let content_type: String
    public let is_live: Bool
    public let format: String
    public let title: String?
    public let youtube_id: String?

    public init(url: String, cast_url: String?, content_type: String, is_live: Bool,
                format: String, title: String?, youtube_id: String?) {
        self.url = url
        self.cast_url = cast_url
        self.content_type = content_type
        self.is_live = is_live
        self.format = format
        self.title = title
        self.youtube_id = youtube_id
    }
}

/// Resolution rules that must be falsifiable (audit 2026-12-28 F16).
///
/// Before, `StreamProbe.resolve` ended in an unconditional last resort that
/// returned the raw URL typed `"audio/aac", live` — so a dead address looked
/// "resolved and playing", and the "Failed"/"Stream offline" guards could
/// never fire. The rule now: a URL only counts as resolved-as-direct if the
/// probe really observed it answering. Nothing answering → `nil`, which is
/// the failure the callers at StreamPlayer.play/reconnect already handle.
public enum StreamResolution {

    /// Only a literal HLS manifest is trusted without a probe. A `.mpd` is
    /// NOT trusted playback either way (F3: AVFoundation has no DASH
    /// playback, neither macOS nor iOS plays it), and it used to be accepted
    /// here unchecked — persisting a dead DASH URL as "verified".
    public static func isLiteralHLSManifest(_ url: String) -> Bool {
        url.lowercased().contains(".m3u8")
    }

    /// A direct-playable result is returned ONLY for a probe that answered;
    /// the result reports what the probe saw, never a fabricated type.
    /// `probe == nil` (dead address, timeout, refused socket) resolves to
    /// `nil` — a real failure the caller can see.
    public static func directPlayableResult(url: String, probe: StreamProbeFacts?) -> ResolveResult? {
        guard let probe else { return nil }
        return ResolveResult(
            url: url,
            cast_url: url,
            content_type: probe.contentType,
            is_live: true,
            format: "http",
            title: probe.title,
            youtube_id: nil
        )
    }
}
