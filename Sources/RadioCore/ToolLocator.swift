import Foundation

/// Finds helper CLI tools (ffmpeg, yt-dlp, streamlink) wherever the user
/// actually installed them (F28).
///
/// Historically both lookup sites hardcoded `/opt/homebrew/bin` and
/// `/usr/local/bin`, so a tool installed under any other prefix — or provided
/// by a version manager such as mise or asdf — was "missing" and re-triggered
/// the setup alert even though it was installed and on the user's PATH.
///
/// The search order is deterministic: the two Homebrew prefixes first (the
/// documented install path), then the usual per-user directories, then every
/// entry of the inherited PATH. Duplicates collapse to the first occurrence.
public enum ToolLocator {

    /// Ordered, de-duplicated directories to look in.
    /// - Parameters:
    ///   - pathEnv: the raw `PATH` string (may be the minimal PATH a
    ///     Finder-launched .app inherits — extra entries are still appended).
    ///   - home: the user's home directory.
    public static func searchDirectories(pathEnv: String, home: String) -> [String] {
        var dirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            home + "/.local/bin",
            home + "/bin",
            home + "/.local/share/mise/shims",   // mise default shims
            home + "/.asdf/shims",               // asdf default shims
        ]
        dirs.append(contentsOf: pathEnv
            .split(separator: ":", omittingEmptySubsequences: true)
            .map(String.init))
        var seen = Set<String>()
        return dirs.filter { seen.insert($0).inserted }
    }

    /// First candidate whose `isExecutable` check passes, or nil.
    /// `isExecutable` is injectable so tests stay hermetic; the default is the
    /// FileManager executable check (follows symlinks, unlike a bare
    /// fileExists, and rejects non-executable leftovers).
    public static func find(
        name: String,
        pathEnv: String,
        home: String,
        isExecutable: (String) -> Bool = {
            FileManager.default.isExecutableFile(atPath: $0)
        }
    ) -> String? {
        for dir in searchDirectories(pathEnv: pathEnv, home: home) {
            let candidate = dir + "/" + name
            if isExecutable(candidate) { return candidate }
        }
        return nil
    }

    /// Convenience for production callers: the inherited PATH.
    public static func find(name: String) -> String? {
        find(
            name: name,
            pathEnv: ProcessInfo.processInfo.environment["PATH"] ?? "",
            home: NSHomeDirectory()
        )
    }

    /// The PATH value to hand a child process: every search directory first
    /// (so a tool found via a shim can itself resolve its siblings, e.g.
    /// yt-dlp finding ffmpeg), then the original PATH.
    public static func childPath(pathEnv: String, home: String) -> String {
        searchDirectories(pathEnv: pathEnv, home: home).joined(separator: ":")
    }
}
