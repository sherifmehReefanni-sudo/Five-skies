import Compression
import Foundation

/// The small part of a key-value store the backup needs. The app uses iCloud key-value
/// storage; tests and screenshot mode use a store kept in memory.
protocol BackupKeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func setData(_ data: Data, forKey key: String)
    func removeValue(forKey key: String)
    @discardableResult func synchronize() -> Bool
}

/// iCloud key-value storage. No account or sign-in inside the app: it rides on the
/// user's own iCloud. Without the iCloud entitlement it stays on the device and does not sync.
final class ICloudKeyValueStore: BackupKeyValueStore {
    private let store: NSUbiquitousKeyValueStore

    init(store: NSUbiquitousKeyValueStore = .default) {
        self.store = store
    }

    func data(forKey key: String) -> Data? {
        store.data(forKey: key)
    }

    func setData(_ data: Data, forKey key: String) {
        store.set(data, forKey: key)
    }

    func removeValue(forKey key: String) {
        store.removeObject(forKey: key)
    }

    @discardableResult func synchronize() -> Bool {
        store.synchronize()
    }
}

/// A store kept in memory, for screenshot mode and the unit test host.
final class InMemoryKeyValueStore: BackupKeyValueStore {
    private var values: [String: Data] = [:]

    init() {}

    func data(forKey key: String) -> Data? {
        values[key]
    }

    func setData(_ data: Data, forKey key: String) {
        values[key] = data
    }

    func removeValue(forKey key: String) {
        values[key] = nil
    }

    @discardableResult func synchronize() -> Bool {
        true
    }
}

extension Notification.Name {
    /// Posted on the main thread after a backup was written into UserDefaults. Every store that
    /// keeps a backed up value in memory reads it again now (`RestoreObserver`); otherwise its
    /// next change would save its old list over the restored one.
    static let fiveSkiesBackupRestored = Notification.Name("FiveSkies.backup.restored")
}

/// One backup, stored as JSON under a single key. `payload` is a binary property list of the
/// included UserDefaults values, so numbers, true or false, text, lists and data keep their types.
/// From version 4 on the property list is compressed (zlib).
struct BackupSnapshot: Codable, Equatable {
    let version: Int
    let createdAt: Date
    /// The keys inside `payload`, sorted, for a readable record.
    let keys: [String]
    let payload: Data
}

enum BackupError: LocalizedError, Equatable {
    case nothingToRestore
    case unreadable
    case newerVersion
    case tooLarge
    case unavailable

    var errorDescription: String? {
        switch self {
        case .nothingToRestore:
            return "There is no backup yet."
        case .unreadable:
            return "That backup could not be read."
        case .newerVersion:
            return "That backup was made by a newer version of Five Skies. Update the app, then try again."
        case .tooLarge:
            return "The backup is too large for iCloud key-value storage."
        case .unavailable:
            return "iCloud backup is not available on this device right now."
        }
    }
}

/// Copies the app's own settings and progress into iCloud key-value storage and back.
/// Never includes secrets, the first name (device only), caches, or anything from
/// Quran Foundation content sync.
final class BackupService {
    static let cloudKey = "fiveSkies.backup"
    /// Version 2 (Dec 2026) adds `version2Keys`. The payload format is the same, so a
    /// version 1 backup restores as before: it simply holds fewer keys.
    /// Version 3 (Dec 2026) adds `version3Keys` and `version3Prefixes`, the same way.
    /// Version 4 (Dec 2026) compresses the payload, so someone who knows the whole Quran by
    /// heart still fits, and adds `version4Keys` and `version4Prefixes`.
    static let currentVersion = 4
    /// The first version whose payload is compressed.
    static let firstCompressedVersion = 4
    /// iCloud key-value storage allows 1 MB in total; keep well under it.
    static let maxBytes = 900_000
    /// The most a payload may unpack to. The whole Quran known by heart is under 1 MB.
    static let maxPlainBytes = 20_000_000

    /// Exact keys included in the backup.
    static let includedKeys: Set<String> = [
        PrayedStore.storageKey,              // "prayedByDay"
        PauseStore.storageKey,               // "tracker.pauses"
        FastingLogStore.ramadanKey,          // "ramadan.fastedDays"
        FastingLogStore.voluntaryKey,        // "ramadan.voluntaryFasts"
        FastingLogStore.taraweehKey,         // "ramadan.taraweehNights"
        MemorizeProgressStore.storageKey,    // "memorizeProgress"
        QuranBookmarksStore.storageKey,      // "quranBookmarks"
        QuranLastReadStore.storageKey,       // "quranLastRead"
        SurahReaderView.textSizeKey,         // "quranArabicTextSize"
        SkyTheme.storageKey                  // "appearance.skyTheme"
    ]

    /// Keys added in version 2: choices and progress that were left out before. Choices and
    /// positions only. No downloaded text is in any of them: the saved hadith key is the list of
    /// references (collection and number), and the translation key is the chosen id.
    /// Written as text because some of the owning types belong to the main actor; the
    /// constant each one mirrors is named beside it.
    static let version2Keys: Set<String> = [
        "hadith.bookmarks",            // HadithStore.bookmarksKey
        "translationSelectedID",       // TranslationStore.selectedIDKey
        "transliterationOn",           // TranslationStore.transliterationOnKey
        "listen.playModes",            // ListenPlayer.modesKey
        "hifz.repeatCount",            // HifzRepeat.storageKey
        "hifz.sessionLength",          // HifzSessionLength.storageKey
        "stories.progress",            // StoriesStore.furthestKey
        "stories.read",                // StoriesStore.readKey
        "narration.voiceIdentifier"    // NarrationVoice.savedKey
    ]

    /// Keys added in version 3: where the prayer guide was left, the opening screen switch and
    /// the reading speed of the narration. The welcome choice ("settings.welcomeIntent") and the
    /// narration voice, Apple or studio ("narration.voiceIdentifier"), were already included.
    static let version3Keys: Set<String> = [
        "guide.lastStep",              // GuideMemory.key
        "intro.enabled",               // IntroStore.enabledKey
        "narration.speed"              // NarrationSpeed.key
    ]

    /// Key prefixes added in version 3: memorizing progress and the daily reading.
    static let version3Prefixes: [String] = [
        "hifz.",
        "dailyReading."
    ]

    /// Keys added in version 4: the chosen alert sound.
    static let version4Keys: Set<String> = [
        AdhanAlarmStore.Keys.voice     // "adhanAlarm.voice"
    ]

    /// Key prefixes added in version 4: what each prayer plays.
    static let version4Prefixes: [String] = [
        "adhanAlarm.choice.",
        "lessons."
    ]

    /// Key prefixes included in the backup: settings, tasbih, Ramadan, tracker, and the
    /// goals, dhikr and alerts keys other features add.
    static let includedPrefixes: [String] = [
        "settings.",
        "tasbih.",
        "ramadan.",
        "tracker.",
        "goals.",
        "dhikr.",
        "alerts.",
        "readingPlan."
    ]

    /// HifzBorrowedModes.storageKey: the reader's play modes, set aside while a Memorize session
    /// runs. It starts with "hifz." but is only for this phone and this moment.
    static let borrowedModesKey = "hifz.borrowedPlayModes"

    /// Whether a backup of `version` holds `key`. The reading plan ("readingPlan.") has been
    /// in the prefix list since version 1.
    static func isIncluded(_ key: String, version: Int = BackupService.currentVersion) -> Bool {
        guard key != borrowedModesKey else { return false }
        if includedKeys.contains(key) || includedPrefixes.contains(where: { key.hasPrefix($0) }) {
            return true
        }
        if version >= 2 && version2Keys.contains(key) {
            return true
        }
        if version >= 3 && (version3Keys.contains(key) || version3Prefixes.contains(where: { key.hasPrefix($0) })) {
            return true
        }
        guard version >= 4 else { return false }
        return version4Keys.contains(key) || version4Prefixes.contains(where: { key.hasPrefix($0) })
    }

    private let defaults: UserDefaults
    private let store: BackupKeyValueStore
    private let now: () -> Date

    init(
        defaults: UserDefaults = .standard,
        store: BackupKeyValueStore,
        now: @escaping () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.store = store
        self.now = now
    }

    /// iCloud in the app; a store in memory in screenshot mode and the unit test host,
    /// so neither touches iCloud.
    static func live() -> BackupService {
        let launch = LaunchOptions()
        if launch.fixedPhase != nil || launch.isUnitTestHost {
            return BackupService(store: InMemoryKeyValueStore())
        }
        return BackupService(store: ICloudKeyValueStore())
    }

    // MARK: - Snapshot

    func makeSnapshot() throws -> BackupSnapshot {
        var values: [String: Any] = [:]
        for (key, value) in defaults.dictionaryRepresentation() where Self.isIncluded(key) {
            values[key] = value
        }
        // Mid session the player holds the session's modes; the reader's own go in the backup.
        if let own = defaults.data(forKey: Self.borrowedModesKey) {
            values["listen.playModes"] = own
        }
        let payload: Data
        do {
            let list = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
            payload = try (list as NSData).compressed(using: .zlib) as Data
        } catch {
            throw BackupError.unreadable
        }
        return BackupSnapshot(
            version: Self.currentVersion,
            createdAt: now(),
            keys: values.keys.sorted(),
            payload: payload
        )
    }

    /// Inflates a payload into at most `maxPlainBytes`: a small file can unpack to hundreds of
    /// megabytes, and the phone would end the app. A longer or damaged one is unreadable.
    private static func decompressed(_ data: Data) throws -> Data {
        guard !data.isEmpty else { throw BackupError.unreadable }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: maxPlainBytes)
        defer { buffer.deallocate() }
        let count = data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
            guard let start = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(buffer, maxPlainBytes, start, source.count, nil, COMPRESSION_ZLIB)
        }
        // A full buffer means there was more.
        guard count > 0, count < maxPlainBytes else { throw BackupError.unreadable }
        return Data(bytes: buffer, count: count)
    }

    /// The property list inside a backup, whichever version wrote it.
    static func propertyList(in snapshot: BackupSnapshot) throws -> [String: Any] {
        do {
            let list = snapshot.version >= firstCompressedVersion
                ? try decompressed(snapshot.payload)
                : snapshot.payload
            let object = try PropertyListSerialization.propertyList(from: list, options: [], format: nil)
            guard let values = object as? [String: Any] else { throw BackupError.unreadable }
            return values
        } catch {
            throw BackupError.unreadable
        }
    }

    static func encode(_ snapshot: BackupSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    static func decode(_ data: Data) throws -> BackupSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(BackupSnapshot.self, from: data)
        } catch {
            throw BackupError.unreadable
        }
    }

    // MARK: - Back up and restore

    /// The backup currently in the store, if any and if readable.
    func latestSnapshot() -> BackupSnapshot? {
        guard let data = store.data(forKey: Self.cloudKey) else { return nil }
        return try? Self.decode(data)
    }

    /// Writes a fresh backup and returns its date.
    @discardableResult
    func backUp() throws -> Date {
        let snapshot = try makeSnapshot()
        let data = try Self.encode(snapshot)
        guard data.count <= Self.maxBytes else { throw BackupError.tooLarge }
        store.setData(data, forKey: Self.cloudKey)
        store.synchronize()
        guard store.data(forKey: Self.cloudKey) != nil else { throw BackupError.unavailable }
        return snapshot.createdAt
    }

    /// Writes the backed up values into UserDefaults and returns how many keys were restored.
    /// Keys not in the backup are left as they are. Keys outside the included list are ignored.
    /// Then tells the running stores to read their values again. Call on the main thread.
    @discardableResult
    func restore() throws -> Int {
        store.synchronize()
        guard let data = store.data(forKey: Self.cloudKey) else { throw BackupError.nothingToRestore }
        let snapshot = try Self.decode(data)
        guard snapshot.version <= Self.currentVersion else { throw BackupError.newerVersion }
        let values = try Self.propertyList(in: snapshot)
        var count = 0
        // The list of the backup's own version decides, so nothing outside it is ever written.
        for (key, value) in values where Self.isIncluded(key, version: snapshot.version) {
            defaults.set(value, forKey: key)
            count += 1
        }
        if values["listen.playModes"] != nil {
            // Left by a cut off session on this phone, these would replace the restored ones at launch.
            defaults.removeObject(forKey: Self.borrowedModesKey)
        }
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        return count
    }
}
