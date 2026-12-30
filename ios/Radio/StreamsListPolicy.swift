import Foundation

/// Render decisions for the stream list's file-problem surface (F18 iOS twin,
/// view half). The store already tells the truth via `fileProblem`; these are
/// the two choices ContentView makes with that truth, extracted so the rule
/// "a broken streams.json must never render as a fresh install" is testable
/// without hosting a view.
enum StreamsListPolicy {
    /// The red caption is exactly as wide as the signal: any fileProblem
    /// (load-side or save-side) earns a line, nothing else does.
    static func showsFileProblem(fileProblem: String?) -> Bool {
        fileProblem != nil
    }

    /// The "No Streams / add one" empty state claims the list is empty by
    /// choice. It may only say that when nothing is wrong with the file —
    /// with a broken `streams.json` in front of an empty in-memory list, it
    /// would tell a user their deleted streams were simply absent (the exact
    /// macOS F18 misreport the store was hardened against).
    static func showsEmptyState(streamsEmpty: Bool, fileProblem: String?) -> Bool {
        streamsEmpty && fileProblem == nil
    }
}
