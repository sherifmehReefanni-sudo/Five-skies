import Foundation

// Voices for the adhan alerts.
//
// File layout, so recordings can be added later without code changes:
// - `adhan-voices.json` (in FiveSkies/Resources/Sounds, copied flat into the app bundle) lists
//   the voices that ship with the app. Add a recording by dropping its .caf files into
//   Resources/Sounds and adding one entry to that file.
// - A voice fetched later goes into the app's `Library/Sounds` folder, with a second manifest
//   of the same shape there (`adhan-voices.json`). Apple documents the main bundle and
//   `Library/Sounds` as the two places a notification sound or an alarm sound is looked up by
//   name. UNVERIFIED on a phone for alarms: test before relying on a fetched voice.
// - A voice is offered only when its files are really present, so a manifest entry without
//   its files does no harm.
// Each voice has up to three files: `full` (the regular recording), `fajr` (its Fajr recording,
// used at Fajr by the alarm and the player) and `opening` (the clip under 30 seconds for a
// notification). A missing `fajr` means the regular recording plays at Fajr too.
// Today the app ships with no adhan recording. The one built in voice is "Chime": soft bell tones
// made with ffmpeg's tone generator (16 bit Linear PCM, mono, 22050 Hz, .caf), with no voice.

/// One voice the person can pick.
struct AdhanVoice: Equatable, Identifiable, Decodable {
    enum Kind: String, Decodable {
        /// A recording of the adhan.
        case adhan
        /// Bell tones with no voice. Never an adhan.
        case chime
    }

    struct Files: Equatable, Decodable {
        /// The whole recording.
        let full: String?
        /// The Fajr recording, when it differs.
        let fajr: String?
        /// The clip under 30 seconds for a notification.
        let opening: String?
    }

    static let chimeID = "chime"

    let id: String
    let name: String
    let kind: Kind
    /// Who made or recited it.
    let credit: String
    /// The rights it is used under.
    let licence: String
    let files: Files

    var isAdhan: Bool {
        kind == .adhan
    }
}

/// The manifest file as it is written on disk.
struct AdhanVoiceManifest: Equatable, Decodable {
    static let fileName = "adhan-voices"
    static let fileExtension = "json"
    static let supportedVersion = 1

    let version: Int
    let voices: [AdhanVoice]

    /// Reads a manifest. Nil when the data is not a manifest this version understands.
    static func decode(_ data: Data) -> AdhanVoiceManifest? {
        guard let manifest = try? JSONDecoder().decode(AdhanVoiceManifest.self, from: data),
              manifest.version == supportedVersion else { return nil }
        return manifest
    }
}

/// The voices on this iPhone and where their files are.
struct AdhanVoiceCatalog {
    /// A notification sound must be shorter than this many seconds, or iOS plays its default tone.
    static let openingLimitSeconds = 30.0

    /// Every voice from the manifests, bundled first. Voices with no file present are left out.
    let voices: [AdhanVoice]
    /// Says whether a sound file name can be found.
    private let hasFile: (String) -> Bool
    /// Finds a sound file for playing in the app.
    private let locate: (String) -> URL?

    init(voices: [AdhanVoice], hasFile: @escaping (String) -> Bool, locate: @escaping (String) -> URL? = { _ in nil }) {
        self.hasFile = hasFile
        self.locate = locate
        self.voices = AdhanVoiceCatalog.usable(voices, hasFile: hasFile)
    }

    /// The catalogue from the app bundle plus anything in `Library/Sounds`.
    static func live(bundle: Bundle = .main, fileManager: FileManager = .default) -> AdhanVoiceCatalog {
        let library = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sounds", isDirectory: true)
        var listed: [AdhanVoice] = []
        if let url = bundle.url(forResource: AdhanVoiceManifest.fileName, withExtension: AdhanVoiceManifest.fileExtension),
           let data = try? Data(contentsOf: url),
           let manifest = AdhanVoiceManifest.decode(data) {
            listed.append(contentsOf: manifest.voices)
        }
        if let library {
            let url = library.appendingPathComponent(AdhanVoiceManifest.fileName + "." + AdhanVoiceManifest.fileExtension)
            if let data = try? Data(contentsOf: url), let manifest = AdhanVoiceManifest.decode(data) {
                listed.append(contentsOf: manifest.voices)
            }
        }
        let find: (String) -> URL? = { name in
            let base = (name as NSString).deletingPathExtension
            let ext = (name as NSString).pathExtension
            if let bundled = bundle.url(forResource: base, withExtension: ext) {
                return bundled
            }
            if let library {
                let fetched = library.appendingPathComponent(name)
                if fileManager.fileExists(atPath: fetched.path) {
                    return fetched
                }
            }
            return nil
        }
        return AdhanVoiceCatalog(voices: listed, hasFile: { find($0) != nil }, locate: find)
    }

    /// Voices that have at least one file present, each id once, in the order given.
    static func usable(_ voices: [AdhanVoice], hasFile: (String) -> Bool) -> [AdhanVoice] {
        var seen: Set<String> = []
        var kept: [AdhanVoice] = []
        for voice in voices {
            guard !voice.id.isEmpty, !seen.contains(voice.id) else { continue }
            let names = [voice.files.full, voice.files.fajr, voice.files.opening].compactMap { $0 }
            guard names.contains(where: hasFile) else { continue }
            seen.insert(voice.id)
            kept.append(voice)
        }
        return kept
    }

    func voice(id: String) -> AdhanVoice? {
        voices.first { $0.id == id }
    }

    /// True when at least one real adhan recording is on this iPhone.
    var hasAdhanRecording: Bool {
        voices.contains { $0.isAdhan }
    }

    /// The files of `voice` that are present. A missing file becomes nil.
    func sounds(for voice: AdhanVoice) -> AdhanSoundSet {
        AdhanSoundSet(
            full: present(voice.files.full),
            fajr: present(voice.files.fajr),
            opening: present(voice.files.opening)
        )
    }

    /// Where a sound file is, for playing it in the app.
    func url(forFile name: String) -> URL? {
        locate(name)
    }

    private func present(_ name: String?) -> String? {
        guard let name, hasFile(name) else { return nil }
        return name
    }
}
