import Foundation

/// Decides whether a status string earns its own visible line (F17: the
/// whole macOS message layer — "Failed", "Reconnecting..." — had zero
/// readers; only the green waveform, set on the play *request*, was shown).
///
/// Rule: a status is worth showing when it says something the stream name
/// line does not already say. An empty status, or the plain stream name
/// that a successful playback writes (updateStatusText sets
/// `statusText = name`), would only duplicate the line above it.
public enum StatusDisplay {
    public static func line(statusText: String, streamName: String?) -> String? {
        let trimmed = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed != streamName else { return nil }
        return trimmed
    }
}
