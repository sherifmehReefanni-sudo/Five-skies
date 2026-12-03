import Foundation
import MediaPlayer

/// What the lock screen and Control Center show while the voice reads.
struct NarrationBackgroundNowPlayingInfo: Equatable, Sendable {
    /// The line under the title.
    static let subtitle = "Five Skies narration"
    static let album = "Five Skies"

    /// The story title, the collection and hadith number, or the surah and ayah.
    let title: String
    let subtitle: String
    /// The part being read, counted from zero.
    let segmentIndex: Int
    let segmentCount: Int
    /// A rough time for the start of this part, in seconds. The voice gives no real clock.
    let elapsed: Double
    /// A rough time for the whole reading, in seconds.
    let duration: Double
    /// Zero while paused, so the lock screen clock stops.
    let rate: Float
    let defaultRate: Float

    /// Builds the info for the part at `index`. Nil when there is nothing to read.
    static func make(
        title: String,
        segments: [NarrationSegment],
        index: Int,
        isPlaying: Bool,
        speed: NarrationSpeed
    ) -> NarrationBackgroundNowPlayingInfo? {
        guard !segments.isEmpty else { return nil }
        let current = min(max(0, index), segments.count - 1)
        let lengths = segments.map { NarrationBackgroundTiming.seconds(for: $0.text) }
        let before = lengths.prefix(current).reduce(0, +)
        let total = lengths.reduce(0, +)
        return NarrationBackgroundNowPlayingInfo(
            title: title,
            subtitle: subtitle,
            segmentIndex: current,
            segmentCount: segments.count,
            elapsed: before,
            duration: total,
            rate: isPlaying ? speed.multiplier : 0,
            defaultRate: speed.multiplier
        )
    }

    /// The dictionary for MPNowPlayingInfoCenter.
    var dictionary: [String: Any] {
        var values: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: subtitle,
            MPMediaItemPropertyAlbumTitle: Self.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: Double(rate),
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(defaultRate),
            MPNowPlayingInfoPropertyPlaybackQueueIndex: segmentIndex,
            MPNowPlayingInfoPropertyPlaybackQueueCount: segmentCount,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if duration > 0 {
            values[MPMediaItemPropertyPlaybackDuration] = duration
        }
        return values
    }
}

/// A rough reading time for a piece of text, so the lock screen can show a progress line.
/// Pure. It is an estimate only: the bar is set again at the start of every part.
enum NarrationBackgroundTiming {
    /// About 150 words a minute at the normal speed.
    static let wordsPerSecond: Double = 2.5
    /// The breath between two parts.
    static let pause: Double = 0.5
    static let minimum: Double = 1

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).count
    }

    static func seconds(for text: String) -> Double {
        max(minimum, Double(wordCount(text)) / wordsPerSecond) + pause
    }
}

/// Works out the lock screen title from what is being read. Pure.
enum NarrationBackgroundTitle {
    static let storyPrefix = "story:"
    static let hadithPrefix = "hadith:"
    static let quranPrefix = "quran:"
    static let fallback = "Narration"
    static let storyFallback = "Story"

    /// For a later Quran meaning reading: "quran:<surah>/<ayah>".
    static func quranSourceID(surah: Int, ayah: Int) -> String {
        "\(quranPrefix)\(surah)/\(ayah)"
    }

    /// `given` (a title a screen handed over) wins. Otherwise: a story's own title (its first
    /// heading), the collection and hadith number, or the surah and ayah numbers.
    static func title(source: String?, segments: [NarrationSegment], given: String? = nil) -> String {
        if let given, !given.isEmpty { return given }
        guard let source else { return fallback }
        if source.hasPrefix(storyPrefix) {
            if let first = segments.first(where: { $0.id == NarrationText.storyTitleID }), !first.text.isEmpty {
                return first.text
            }
            return storyFallback
        }
        if source.hasPrefix(hadithPrefix) {
            let parts = source.dropFirst(hadithPrefix.count).split(separator: "/", omittingEmptySubsequences: false)
            guard let collection = parts.first, !collection.isEmpty else { return fallback }
            let name = HadithCatalog.fallbackTitle(String(collection))
            if parts.count > 1, !parts[1].isEmpty, parts[1] != "-" {
                return "\(name) \(parts[1])"
            }
            return name
        }
        if source.hasPrefix(quranPrefix) {
            let parts = source.dropFirst(quranPrefix.count).split(separator: "/", omittingEmptySubsequences: false)
            if parts.count > 1, let surah = Int(parts[0]), let ayah = Int(parts[1]) {
                return "Surah \(surah), ayah \(ayah)"
            }
            if let first = parts.first, let surah = Int(first) {
                return "Surah \(surah)"
            }
        }
        return fallback
    }
}

/// A button on the lock screen, in Control Center or on a headset.
enum NarrationBackgroundCommand: Equatable, Sendable, CaseIterable {
    case play
    case pause
    case toggle
    /// Next track: skip to the next part.
    case next
    /// Previous track: this part again, or the one before when pressed again at once.
    case previous
    case stop
}

/// Pure rules for the previous button.
enum NarrationBackgroundPrevious {
    /// Pressed this soon after a part began, the button goes to the part before.
    static let restartWindow: TimeInterval = 3

    /// The part to read after the previous button: the same one again, or the one before.
    static func target(index: Int, secondsIntoSegment: TimeInterval?) -> Int {
        guard index > 0 else { return 0 }
        guard let secondsIntoSegment, secondsIntoSegment >= 0, secondsIntoSegment < restartWindow else {
            return index
        }
        return index - 1
    }
}

/// The lock screen side of background narration. `LiveNarrationBackgroundNowPlaying` talks to
/// MPNowPlayingInfoCenter and MPRemoteCommandCenter; tests use their own recorder.
@MainActor
protocol NarrationBackgroundNowPlayingPublishing: AnyObject {
    var onCommand: (@MainActor (NarrationBackgroundCommand) -> Void)? { get set }
    /// Adds narration's handlers to the remote commands. Safe to call again.
    func connect()
    /// Removes narration's handlers. `keepsSharedCommands` leaves play, pause and play/pause switched
    /// on, and `keepsInfo` leaves the lock screen text alone: both true when the recitation has taken over.
    func disconnect(keepsSharedCommands: Bool, keepsInfo: Bool)
    func publish(_ info: NarrationBackgroundNowPlayingInfo)
}

/// The real MPNowPlayingInfoCenter and MPRemoteCommandCenter.
/// The recitation's `LiveListenSystem` uses the same shared command center. The two never hold it
/// together: `NarrationBackgroundBridge` closes the recitation before this connects, and this
/// removes its own handlers the moment narration ends.
@MainActor
final class LiveNarrationBackgroundNowPlaying: NarrationBackgroundNowPlayingPublishing {
    var onCommand: (@MainActor (NarrationBackgroundCommand) -> Void)?

    private var targets: [(MPRemoteCommand, Any)] = []
    private var isConnected = false

    func connect() {
        guard !isConnected else { return }
        isConnected = true
        let center = MPRemoteCommandCenter.shared()
        // Seconds make no sense for a voice read in parts: no 15 second skips and no scrubbing.
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
        add(center.playCommand, .play)
        add(center.pauseCommand, .pause)
        add(center.togglePlayPauseCommand, .toggle)
        add(center.nextTrackCommand, .next)
        add(center.previousTrackCommand, .previous)
        add(center.stopCommand, .stop)
    }

    func disconnect(keepsSharedCommands: Bool, keepsInfo: Bool) {
        guard isConnected else { return }
        isConnected = false
        for (command, target) in targets {
            command.removeTarget(target)
        }
        targets = []
        let center = MPRemoteCommandCenter.shared()
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        center.stopCommand.isEnabled = false
        if !keepsSharedCommands {
            center.playCommand.isEnabled = false
            center.pauseCommand.isEnabled = false
            center.togglePlayPauseCommand.isEnabled = false
        }
        if !keepsInfo {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
    }

    func publish(_ info: NarrationBackgroundNowPlayingInfo) {
        guard isConnected else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info.dictionary
    }

    private func add(_ command: MPRemoteCommand, _ action: NarrationBackgroundCommand) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] _ in
            let system = self
            Task { @MainActor in
                system?.onCommand?(action)
            }
            return .success
        }
        targets.append((command, target))
    }
}
