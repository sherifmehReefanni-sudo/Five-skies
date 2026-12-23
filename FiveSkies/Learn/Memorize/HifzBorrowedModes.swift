import Foundation

/// The reader's own play modes, kept while a Memorize session borrows the one player.
/// Saved, not only held in memory: the player saves every change to its modes at once, so if
/// the app is closed in the middle of a session the borrowed ones would stay for good.
/// The key is under "hifz.", so a backup made in the middle of a session carries the way back too.
@MainActor
enum HifzBorrowedModes {
    static let storageKey = "hifz.borrowedPlayModes"

    /// Keeps `modes` unless some are kept already: those are the reader's, and what the player
    /// holds by then is the session's.
    static func keep(_ modes: PlayModes, defaults: UserDefaults = .standard) {
        guard defaults.data(forKey: storageKey) == nil, let data = try? JSONEncoder().encode(modes) else { return }
        defaults.set(data, forKey: storageKey)
    }

    /// Puts the kept modes back and forgets them. Does nothing when none are kept.
    /// Called when a session closes, and once at launch for a session that never closed.
    static func giveBack(to player: ListenPlayer, defaults: UserDefaults = .standard) {
        guard let data = defaults.data(forKey: storageKey) else { return }
        defaults.removeObject(forKey: storageKey)
        guard let kept = try? JSONDecoder().decode(PlayModes.self, from: data), kept != player.modes else { return }
        player.modes = kept
    }
}
