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

    var label: String {
        switch self {
        case .basic: return "Basic"
        case .enhanced: return "Enhanced"
        case .premium: return "Premium"
        }
    }
}

/// One installed voice, reduced to what the choice and the picker need (pure, for tests).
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

/// Picks and orders English voices. Pure functions.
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

    /// The voice to speak with: the saved choice while it is still installed and English,
    /// otherwise the best installed one. Nil when there is no English voice.
    static func best(
        _ voices: [NarrationVoiceDescriptor],
        saved: String?,
        preferred: [String]
    ) -> NarrationVoiceDescriptor? {
        let english = voices.filter { ListenMeaningText.isEnglish($0.language) }
        if let saved, !saved.isEmpty, let chosen = english.first(where: { $0.identifier == saved }) {
            return chosen
        }
        let candidates = english.map {
            ListenMeaningText.VoiceCandidate(identifier: $0.identifier, language: $0.language, qualityRank: $0.quality.rawValue)
        }
        guard let pick = ListenMeaningText.bestVoice(candidates, preferred: preferred) else { return nil }
        return english.first { $0.identifier == pick.identifier }
    }

    /// The highest quality among the installed English voices, or nil when there is none.
    static func bestQuality(_ voices: [NarrationVoiceDescriptor]) -> NarrationVoiceQuality? {
        voices.filter { ListenMeaningText.isEnglish($0.language) }.map(\.quality).max()
    }

    /// True when the phone has an English voice but nothing better than the basic one.
    /// False when there is no English voice at all: the tip about a better voice would not fit.
    static func bestIsBasicOnly(_ voices: [NarrationVoiceDescriptor]) -> Bool {
        bestQuality(voices) == .basic
    }

    private static func normalized(_ code: String) -> String {
        code.lowercased().replacingOccurrences(of: "_", with: "-")
    }
}

/// The voices installed on this iPhone and the listener's saved choice.
enum NarrationVoice {
    /// UserDefaults key for the chosen voice identifier. Absent means "best available".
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

    static func savedIdentifier(in defaults: UserDefaults = .standard) -> String? {
        let value = defaults.string(forKey: savedKey)
        return (value?.isEmpty ?? true) ? nil : value
    }

    static func save(_ identifier: String?, in defaults: UserDefaults = .standard) {
        if let identifier, !identifier.isEmpty {
            defaults.set(identifier, forKey: savedKey)
        } else {
            defaults.removeObject(forKey: savedKey)
        }
    }

    /// True when `identifier` is the app's own studio voice and not an Apple voice.
    static func isStudio(_ identifier: String?) -> Bool {
        identifier == StudioVoice.voiceIdentifier
    }

    /// The voice narration uses right now, or nil when no English voice is installed.
    static func current(defaults: UserDefaults = .standard) -> NarrationVoiceDescriptor? {
        NarrationVoiceRanking.best(installed(), saved: savedIdentifier(in: defaults), preferred: Locale.preferredLanguages)
    }

    /// "English (United States)" for "en-US", in the phone's language. Falls back to the code.
    static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }
}

/// The tip about Apple's free better voices: copy and rules. Pure.
/// Menu names: "Spoken Content" is on Apple's support page "Adjust voice and speed for VoiceOver and
/// Speak Screen" (iOS 17 and 18). "Read & Speak" on iOS 26 comes from Apple developer forum posts
/// and AbilityNet's iOS 26 guide, not from an Apple support page: UNCONFIRMED, check on a phone.
enum NarrationVoiceHelp {
    /// UserDefaults key: the listener closed the tip card.
    static let dismissedKey = "narration.voiceHelpDismissed"
    static let title = "Get a more natural voice (free)"
    static let cardDetail = "You are hearing the basic iPhone voice. Apple has better ones to download."
    static let intro = "Apple gives every iPhone better English voices at no cost. They are marked Enhanced or Premium. You download one once in the Settings app and Five Skies uses it by itself."
    static let settingsNote = "The button below can only open the Five Skies page in Settings. Apple does not let an app open the voices page. From there, tap Settings at the top left to go back, then follow the steps."
    static let openSettings = "Open the Settings app"
    static let checkAgain = "Check again"
    static let stillBasic = "Still the basic voice. A download can take a minute. Then tap Check again."
    static let betterReady = "A better voice is ready. Five Skies will use it."
    static let noVoice = "No English voice is installed on this iPhone. Follow the steps to add one."

    /// The first iOS version that names the menu "Read & Speak".
    static let renamedInMajorVersion = 26

    static func speechMenuName(majorVersion: Int) -> String {
        majorVersion >= renamedInMajorVersion ? "Read & Speak" : "Spoken Content"
    }

    /// The other name for the same menu, for people whose iPhone shows it differently.
    static func otherSpeechMenuName(majorVersion: Int) -> String {
        majorVersion >= renamedInMajorVersion ? "Spoken Content" : "Read & Speak"
    }

    static func steps(majorVersion: Int) -> [String] {
        let menu = speechMenuName(majorVersion: majorVersion)
        let other = otherSpeechMenuName(majorVersion: majorVersion)
        return [
            "Open the Settings app.",
            "Tap Accessibility.",
            "Tap \(menu). On some iPhones it is called \(other).",
            "Tap Voices, then English.",
            "Tap a voice, then download the one marked Enhanced or Premium. Use Wi-Fi: a voice can be 100 MB or more.",
            "Come back to Five Skies and tap Check again.",
        ]
    }

    static func showsCard(bestIsBasicOnly: Bool, dismissed: Bool) -> Bool {
        bestIsBasicOnly && !dismissed
    }

    static func checkResult(_ voices: [NarrationVoiceDescriptor]) -> String {
        guard let quality = NarrationVoiceRanking.bestQuality(voices) else { return noVoice }
        return quality == .basic ? stillBasic : betterReady
    }
}
