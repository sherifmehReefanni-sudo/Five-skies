import AVFoundation
import Foundation

/// How natural an installed voice sounds, as Apple grades it.
enum NarrationVoiceQuality: Int, Comparable, CaseIterable, Sendable {
    /// The small voice every iPhone has.
    case basic = 1
    case enhanced = 2
    case premium = 3

    static func < (left: NarrationVoiceQuality, right: NarrationVoiceQuality) -> Bool {
        left.rawValue < right.rawValue
    }
}

/// One installed iPhone voice, reduced to what the ranking needs (pure, for tests).
struct NarrationVoiceDescriptor: Equatable, Identifiable, Sendable {
    let identifier: String
    let name: String
    /// A BCP 47 code such as "en-US".
    let language: String
    let quality: NarrationVoiceQuality

    var id: String { identifier }

    init(identifier: String, name: String, language: String, quality: NarrationVoiceQuality) {
        self.identifier = identifier
        self.name = name
        self.language = language
        self.quality = quality
    }
}

/// Picks and orders the iPhone's English voices. Pure functions.
/// Since Dec 3, 2026 nobody chooses one of these: the Five Skies voice is the app's voice, and
/// the best voice found here only reads while that voice is not ready or cannot run.
/// The order is the one `ListenMeaningText.bestVoice` already uses for the Quran meaning
/// (premium, then enhanced, then basic; then the listener's own English dialects; then American
/// English; then any English), so every part of the app speaks with the same voice.
enum NarrationVoiceRanking {
    /// English voices only, best first.
    static func ordered(_ voices: [NarrationVoiceDescriptor], preferred: [String]) -> [NarrationVoiceDescriptor] {
        let order = ListenMeaningText.voiceLanguages(preferred: preferred).map(normalized)
        func languageRank(_ language: String) -> Int {
            order.firstIndex(of: normalized(language)) ?? order.count
        }
        return voices
            .filter { ListenMeaningText.isEnglish($0.language) }
            .sorted { left, right in
                if left.quality != right.quality { return left.quality > right.quality }
                let leftRank = languageRank(left.language)
                let rightRank = languageRank(right.language)
                if leftRank != rightRank { return leftRank < rightRank }
                return left.identifier < right.identifier
            }
    }

    /// The iPhone voice that reads when the Five Skies voice cannot: the best installed
    /// English one. Nil when there is no English voice.
    static func best(_ voices: [NarrationVoiceDescriptor], preferred: [String]) -> NarrationVoiceDescriptor? {
        let english = voices.filter { ListenMeaningText.isEnglish($0.language) }
        let candidates = english.map {
            ListenMeaningText.VoiceCandidate(identifier: $0.identifier, language: $0.language, qualityRank: $0.quality.rawValue)
        }
        guard let pick = ListenMeaningText.bestVoice(candidates, preferred: preferred) else { return nil }
        return english.first { $0.identifier == pick.identifier }
    }

    private static func normalized(_ code: String) -> String {
        code.lowercased().replacingOccurrences(of: "_", with: "-")
    }
}

/// The iPhone's own voices (the safety net) and the stored voice value.
enum NarrationVoice {
    /// UserDefaults key for the voice. The only value the app writes now is
    /// `StudioVoice.voiceIdentifier`. Older builds stored an Apple voice identifier here, and a
    /// restored backup may still bring one: `migrateSavedChoice` rewrites it.
    static let savedKey = "narration.voiceIdentifier"

    /// Installed English voices. Novelty and Personal Voice voices are left out, as in `LiveMeaningSpeaker`.
    static func installed() -> [NarrationVoiceDescriptor] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                ListenMeaningText.isEnglish(voice.language)
                    && !voice.voiceTraits.contains(.isNoveltyVoice)
                    && !voice.voiceTraits.contains(.isPersonalVoice)
            }
            .map(descriptor)
    }

    static func descriptor(_ voice: AVSpeechSynthesisVoice) -> NarrationVoiceDescriptor {
        let quality: NarrationVoiceQuality
        switch voice.quality {
        case .premium: quality = .premium
        case .enhanced: quality = .enhanced
        default: quality = .basic
        }
        return NarrationVoiceDescriptor(
            identifier: voice.identifier,
            name: voice.name,
            language: voice.language,
            quality: quality
        )
    }

    /// Rewrites a stored Apple voice identifier (from a build that had a voice picker) to the
    /// Five Skies voice. Nothing stored stays nothing stored. Any stored value is read safely:
    /// one that is not a string is rewritten too. True when something was rewritten.
    @discardableResult
    static func migrateSavedChoice(in defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: savedKey) != nil else { return false }
        if defaults.string(forKey: savedKey) == StudioVoice.voiceIdentifier { return false }
        defaults.set(StudioVoice.voiceIdentifier, forKey: savedKey)
        return true
    }

    /// The app's voice: always the Five Skies voice. An older stored value is migrated on the way.
    static func savedIdentifier(in defaults: UserDefaults = .standard) -> String? {
        migrateSavedChoice(in: defaults)
        return StudioVoice.voiceIdentifier
    }

    /// True when `identifier` is the app's own voice and not an Apple voice.
    static func isStudio(_ identifier: String?) -> Bool {
        identifier == StudioVoice.voiceIdentifier
    }
}

/// The offer to download the Five Skies voice, made once: the first time a person taps a Listen
/// button, or turns on the meaning in the Quran player, while the voice is not downloaded.
/// After that the voice is offered only on the Voice screen and by the "Get the voice" link.
enum NarrationVoiceOffer {
    /// UserDefaults key: the offer was shown (and answered with Download, Not now, or a swipe).
    static let seenKey = "narration.voiceOfferSeen"
    static let title = "Download the Five Skies voice"
    static let lead = "A natural voice that reads on this iPhone. Nothing is sent anywhere."
    static let untilReady = "Until it is ready, your iPhone's voice reads."
    static let download = "Download"
    static let notNow = "Not now"

    static func sizeLine(megabytes: Int) -> String {
        "About \(megabytes) MB. Free."
    }

    /// The rule. `isOffered`: this build has the voice and is not a test run.
    static func shouldOffer(isOffered: Bool, state: StudioVoiceState, seen: Bool) -> Bool {
        isOffered && state == .notInstalled && !seen
    }

    static func wasSeen(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: seenKey)
    }

    /// True when the offer should be shown now. Saying yes marks it as seen, so it is true once.
    static func take(isOffered: Bool, state: StudioVoiceState, defaults: UserDefaults = .standard) -> Bool {
        guard shouldOffer(isOffered: isOffered, state: state, seen: wasSeen(in: defaults)) else { return false }
        defaults.set(true, forKey: seenKey)
        return true
    }
}

/// The one quiet line shown while the iPhone's voice reads in place of the Five Skies voice.
enum NarrationFallback {
    static let line = "Reading with your iPhone's voice until the Five Skies voice is ready."
    static let getVoice = "Get the voice"

    /// `isOffered`: this build has the voice. `isReady`: it is downloaded. `fellBack`: it was
    /// asked to read and the iPhone voice had to take over (an error, or it cannot run now).
    static func showsLine(isOffered: Bool, isReady: Bool, fellBack: Bool) -> Bool {
        isOffered && (!isReady || fellBack)
    }

    /// The link beside the line: only when there is something to get (not while downloading).
    static func showsGetLink(state: StudioVoiceState) -> Bool {
        switch state {
        case .notInstalled, .failed: return true
        case .downloading, .ready: return false
        }
    }
}
