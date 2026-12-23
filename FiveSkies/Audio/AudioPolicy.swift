import Foundation

/// Everything in the app that makes or takes sound.
enum AudioSource: String, CaseIterable, Sendable {
    /// The Quran recitation (`ListenPlayer`).
    case recitation
    /// The English meaning read between two ayahs. Part of a recitation, never an owner itself.
    case meaning
    /// The English narrator (`NarrationPlayer`) and its queue.
    case narration
    /// One word recording in a Words sheet.
    case word
    /// Pronunciation practice: the reciter's word or ayah, and the listener's own take.
    case practice
    /// The microphone in pronunciation practice.
    case recording
    /// The adhan player and the adhan previews.
    case adhan
}

/// What happens to a sound when another one starts.
enum AudioReaction: Equatable, Sendable {
    /// Goes on: the new sound is part of it.
    case keep
    /// Goes silent and keeps its place, so the listener can resume it.
    case pause
    /// Goes silent and is let go.
    case stop
}

/// How the audio session is set up for a sound.
enum AudioSessionSetup: Equatable, Sendable {
    /// `.playback` with `.spokenAudio`: recitation, voices and words.
    case spoken
    /// `.playback`: the adhan.
    case playback
    /// `.playAndRecord` through the loudspeaker: recording.
    case recording
}

/// Which buttons the lock screen shows for a sound.
enum AudioControls: Equatable, Sendable {
    /// Play, pause, 15 second skips and the time bar.
    case recitation
    /// Play, pause, next, previous and stop.
    case narration
}

/// The one table that decides who gives way to whom. Pure.
enum AudioPolicy {
    /// What `current` does when `next` starts. Exactly one sound is heard at a time.
    ///
    ///     starting ->   recitation  narration  word   practice  recording  adhan
    ///     recitation    stop        pause      pause  pause     pause      pause
    ///     narration     stop        stop       pause  pause     stop       stop
    ///     all others    stop        stop       stop   stop      stop       stop
    ///
    /// The adhan and a recording silence everything. The recitation keeps its place even then, so
    /// "Paused for Asr. Resume?" still works afterwards. A meaning belongs to the recitation and
    /// never makes it give way.
    static func reaction(of current: AudioSource, whenStarting next: AudioSource) -> AudioReaction {
        if host(of: next) == current { return .keep }
        switch (current, next) {
        case (.recitation, .recitation):
            return .stop
        case (.recitation, _):
            return .pause
        case (.narration, .word), (.narration, .practice):
            return .pause
        default:
            return .stop
        }
    }

    /// The sound a guest belongs to. Nil for every sound that stands on its own.
    static func host(of source: AudioSource) -> AudioSource? {
        source == .meaning ? .recitation : nil
    }

    static func sessionSetup(for source: AudioSource) -> AudioSessionSetup {
        switch source {
        case .recording: return .recording
        case .adhan: return .playback
        case .recitation, .meaning, .narration, .word, .practice: return .spoken
        }
    }

    /// The lock screen buttons of a sound, or nil when it shows none.
    static func controls(for source: AudioSource) -> AudioControls? {
        switch source {
        case .recitation, .meaning: return .recitation
        case .narration: return .narration
        case .word, .practice, .recording, .adhan: return nil
        }
    }
}

/// A button on the lock screen, in Control Center or on a headset.
enum AudioCommand: Equatable, Sendable {
    case play
    case pause
    case toggle
    /// Seconds forward, or back when negative.
    case skip(Double)
    /// Seconds from the start.
    case seek(Double)
    case next
    case previous
    case stop
}

/// What the lock screen shows for a sound.
protocol AudioNowPlayingInfo {
    /// The values for MPNowPlayingInfoCenter.
    var dictionary: [String: Any] { get }
}
