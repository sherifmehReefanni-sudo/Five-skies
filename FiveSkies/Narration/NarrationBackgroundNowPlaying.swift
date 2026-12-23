import Foundation
import MediaPlayer

/// What the lock screen and Control Center show while the voice reads.
struct NarrationBackgroundNowPlayingInfo: Equatable, Sendable, AudioNowPlayingInfo {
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

    /// `given` (the title of the queue item being read) wins. Otherwise: a story's own title (its first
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
