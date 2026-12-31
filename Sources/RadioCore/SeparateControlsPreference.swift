import Foundation

/// The user's "separate volume control" preference, one key, one reader,
/// one writer.
///
/// Audit 2026-12-28 F25: the settings toggle only looped over live players,
/// so flipping it with nothing playing changed nothing and — because the
/// view read `activePlayer?.separateControls ?? true` — the switch snapped
/// back with no explanation. Storing the preference here (default = on,
/// matching the old unset-behaviour) means a toggle with zero players is
/// still remembered, and the next player starts with the chosen value.
public final class SeparateControlsPreference: @unchecked Sendable {
    /// The app-wide instance; tests inject their own defaults suite.
    public static let shared = SeparateControlsPreference()

    private static let key = "separateControls"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Last chosen value; unset means ON (the pre-audit default).
    public var preferred: Bool {
        get { (defaults.object(forKey: Self.key) as? Bool) ?? true }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}
