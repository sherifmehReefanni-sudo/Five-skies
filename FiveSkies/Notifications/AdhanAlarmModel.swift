import Foundation

// The adhan alert model: what each prayer does when its time comes.
// Research notes (Dec 3, 2026), with how sure each one is:
// - CONFIRMED (Apple docs): an AlarmKit alarm overrides silent mode and Focus, a `.fixed(Date)`
//   schedule is one absolute moment that does not follow the time zone, and only a countdown
//   presentation needs a widget extension. These alarms have no countdown.
// - CONFIRMED (Apple engineer, developer forums FAQ): there is no set number of alarms an app
//   may hold; the phone may refuse more with `maximumLimitReached`. Alarms that were scheduled
//   stay through a restart of the phone or the app.
// - UNVERIFIED: how long a custom alarm sound may be. An Apple engineer wrote "less than 30
//   seconds" in August 2025; the owner's test of a 3 minute file seemed to play in full.
// - UNVERIFIED: whether a custom alarm sound repeats until Stop is tapped. Forum reports differ
//   by iOS version. An Apple engineer confirmed the alarm itself stays up until the person stops it.
// So everything here falls back to a short notification sound, and the alarm has an Open button
// that plays the whole recording inside the app.

/// What a prayer does when its time comes.
enum AdhanAlertChoice: String, Codable, CaseIterable, Identifiable {
    case off
    /// A banner with no sound.
    case silent
    /// A banner with the short system tone.
    case tone
    /// A notification that plays the opening of the chosen voice (under 30 seconds).
    case opening
    /// An AlarmKit alarm that plays the whole recording. iOS 26 and later, opt in.
    case full

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .silent: return "Silent banner"
        case .tone: return "Tone"
        case .opening: return "Adhan opening"
        case .full: return "Full adhan"
        }
    }

    /// One plain line under the choice.
    var detail: String {
        switch self {
        case .off: return "No alert."
        case .silent: return "A banner with no sound."
        case .tone: return "A banner with the short alert tone."
        case .opening: return "A banner that plays the first part, under 30 seconds. It follows silent mode."
        case .full: return "Plays the whole recording like an alarm, even in silent mode."
        }
    }

    /// The older three way setting that the reminders and the "ends soon" alerts still read.
    var legacyMode: AlertMode {
        switch self {
        case .off: return .off
        case .silent: return .silent
        case .tone, .opening, .full: return .sound
        }
    }

    /// True when this module, not the ordinary prayer notification, alerts for the prayer.
    var isOwnedByAdhanAlarm: Bool {
        self == .opening || self == .full
    }

    /// The choice in force, given what is stored here and the older setting.
    /// The older setting wins when it says Off or Silent, so the two screens never disagree.
    static func effective(stored: AdhanAlertChoice?, legacy: AlertMode) -> AdhanAlertChoice {
        switch legacy {
        case .off:
            return .off
        case .silent:
            return .silent
        case .sound:
            if let stored, stored.legacyMode == .sound {
                return stored
            }
            return .tone
        }
    }
}

/// The adhan settings as a plain value, used to build the plan.
struct AdhanAlarmSettings: Equatable {
    var choices: [Prayer: AdhanAlertChoice]
    /// The id of the chosen `AdhanVoice`.
    var voiceID: String = AdhanVoice.chimeID
    /// The file names the chosen voice gives, worked out by the store so the plan stays pure.
    var sounds: AdhanSoundSet = AdhanSoundSet()

    func choice(for prayer: Prayer) -> AdhanAlertChoice {
        choices[prayer] ?? .tone
    }

    /// Whether any prayer asks for the full adhan alarm.
    var wantsFullAdhan: Bool {
        Prayer.allCases.contains { choice(for: $0) == .full }
    }

    /// Whether any prayer is alerted by this module.
    var ownsAnyPrayer: Bool {
        Prayer.allCases.contains { choice(for: $0).isOwnedByAdhanAlarm }
    }
}

/// The sound files of one voice that are present on this iPhone. Nil means "not there".
struct AdhanSoundSet: Equatable {
    /// The whole recording, for the alarm and the player in the app.
    var full: String?
    /// The Fajr recording, when the voice has its own.
    var fajr: String?
    /// The short clip for a notification. Must be under 30 seconds.
    var opening: String?

    /// The whole recording for `prayer`: the Fajr file at Fajr when there is one.
    func fullFile(for prayer: Prayer) -> String? {
        if prayer == .fajr, let fajr {
            return fajr
        }
        return full
    }
}

/// Stores the adhan choices in UserDefaults, one key per value.
final class AdhanAlarmStore: ObservableObject {
    enum Keys {
        static let voice = "adhanAlarm.voice"
        static let explained = "adhanAlarm.fullExplained"
        static func choice(for prayer: Prayer) -> String {
            "adhanAlarm.choice.\(prayer.rawValue)"
        }
    }

    static let shared = AdhanAlarmStore()

    /// What was picked here. A prayer with nothing stored follows the older setting.
    @Published private(set) var storedChoices: [Prayer: AdhanAlertChoice]
    @Published private(set) var voiceID: String
    /// True once the person has read the Full adhan explanation and said yes.
    @Published private(set) var fullAdhanExplained: Bool

    private let defaults: UserDefaults
    private let catalog: AdhanVoiceCatalog

    init(defaults: UserDefaults = .standard, catalog: AdhanVoiceCatalog = AdhanVoiceCatalog.live()) {
        self.defaults = defaults
        self.catalog = catalog
        var stored: [Prayer: AdhanAlertChoice] = [:]
        for prayer in Prayer.allCases {
            if let raw = defaults.string(forKey: Keys.choice(for: prayer)),
               let choice = AdhanAlertChoice(rawValue: raw) {
                stored[prayer] = choice
            }
        }
        _storedChoices = Published(initialValue: stored)
        _voiceID = Published(initialValue: defaults.string(forKey: Keys.voice) ?? AdhanVoice.chimeID)
        _fullAdhanExplained = Published(initialValue: defaults.bool(forKey: Keys.explained))
    }

    var voices: [AdhanVoice] {
        catalog.voices
    }

    /// The chosen voice, or the first one when the stored id is gone.
    var voice: AdhanVoice? {
        catalog.voice(id: voiceID) ?? catalog.voices.first
    }

    /// The sound files of the chosen voice that are on this iPhone.
    var sounds: AdhanSoundSet {
        guard let voice else { return AdhanSoundSet() }
        return catalog.sounds(for: voice)
    }

    /// The files of any voice in the list that are on this iPhone.
    func sounds(for voice: AdhanVoice) -> AdhanSoundSet {
        catalog.sounds(for: voice)
    }

    func setChoice(_ choice: AdhanAlertChoice, for prayer: Prayer) {
        storedChoices[prayer] = choice
        defaults.set(choice.rawValue, forKey: Keys.choice(for: prayer))
    }

    func setVoice(id: String) {
        voiceID = id
        defaults.set(id, forKey: Keys.voice)
    }

    func setFullAdhanExplained(_ value: Bool) {
        fullAdhanExplained = value
        defaults.set(value, forKey: Keys.explained)
    }

    func choice(for prayer: Prayer, legacy: AlertMode) -> AdhanAlertChoice {
        AdhanAlertChoice.effective(stored: storedChoices[prayer], legacy: legacy)
    }

    /// The settings in force, given the older alert preferences.
    func settings(legacy preferences: AlertPreferences) -> AdhanAlarmSettings {
        var choices: [Prayer: AdhanAlertChoice] = [:]
        for prayer in Prayer.allCases {
            choices[prayer] = choice(for: prayer, legacy: preferences.mode(for: prayer))
        }
        return AdhanAlarmSettings(choices: choices, voiceID: voice?.id ?? AdhanVoice.chimeID, sounds: sounds)
    }
}
