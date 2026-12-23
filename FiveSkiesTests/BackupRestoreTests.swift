import XCTest
@testable import FiveSkies

/// Restore while the app is running: every store that keeps a value in memory must read it again,
/// or its next change saves the old list over the restored one. And the compressed version 4.
final class BackupRestoreTests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        for name in suiteNames {
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
        suiteNames = []
        super.tearDown()
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "BackupRestoreTests-\(UUID().uuidString)"
        suiteNames.append(name)
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    /// Lets the stores hear the restore notice, which reaches them on the main queue.
    private func letStoresReload() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 2)
    }

    private let chime = AdhanVoiceCatalog(
        voices: [
            AdhanVoice(
                id: AdhanVoice.chimeID, name: "Chime", kind: .chime, credit: "", licence: "",
                files: AdhanVoice.Files(full: "a.caf", fajr: nil, opening: "b.caf")
            )
        ],
        hasFile: { _ in true }
    )

    // MARK: - Restore, change, relaunch

    func testRestoredSettingsSurviveTheNextChange() throws {
        let old = try makeDefaults()
        let source = AppSettings(defaults: old)
        source.calculationMethod = .egyptian
        source.asrRule = .hanafi
        source.setAlertMode(.silent, for: .fajr)
        source.setAlertMode(.off, for: .isha)
        source.nightAlarmEnabled = true
        source.nightAlarmWeekdays = [2, 5]
        source.reminderMinutesBefore = 15
        source.hijriAdjustment = -1
        source.newToIslam = true
        let store = InMemoryKeyValueStore()
        try BackupService(defaults: old, store: store).backUp()

        // The new phone: the app is already running with its defaults.
        let fresh = try makeDefaults()
        let running = AppSettings(defaults: fresh)
        XCTAssertNotEqual(running.snapshot, source.snapshot)
        try BackupService(defaults: fresh, store: store).restore()
        running.reload()
        XCTAssertEqual(running.snapshot, source.snapshot)
        XCTAssertTrue(running.newToIslam)

        running.setAlertMode(.sound, for: .asr)
        running.endReminderMinutes = 10

        let relaunched = AppSettings(defaults: fresh)
        XCTAssertEqual(relaunched.snapshot, running.snapshot)
        XCTAssertEqual(relaunched.calculationMethod, .egyptian)
        XCTAssertEqual(relaunched.alertMode(for: .fajr), .silent)
        XCTAssertEqual(relaunched.alertMode(for: .isha), .off)
        XCTAssertEqual(relaunched.nightAlarmWeekdays, [2, 5])
        XCTAssertEqual(relaunched.endReminderMinutes, 10)
    }

    func testReloadWritesNothingWhenNothingChanged() throws {
        let defaults = try makeDefaults()
        AppSettings(defaults: defaults).reload()
        XCTAssertNil(defaults.object(forKey: AppSettings.Keys.calculationMethod))
        XCTAssertNil(defaults.object(forKey: AppSettings.Keys.nightAlarmWeekdays))
    }

    func testRestoredAlertSoundsReachTheRunningStoreAndSurviveTheNextChange() throws {
        let old = try makeDefaults()
        let source = AdhanAlarmStore(defaults: old, catalog: chime)
        source.setChoice(.full, for: .fajr)
        source.setChoice(.opening, for: .maghrib)
        source.setVoice(id: "some-voice")
        source.setFullAdhanExplained(true)
        let store = InMemoryKeyValueStore()
        try BackupService(defaults: old, store: store).backUp()

        let fresh = try makeDefaults()
        let running = AdhanAlarmStore(defaults: fresh, catalog: chime)
        try BackupService(defaults: fresh, store: store).restore()
        letStoresReload()
        XCTAssertEqual(running.storedChoices, source.storedChoices)
        XCTAssertEqual(running.voiceID, "some-voice")
        XCTAssertFalse(running.fullAdhanExplained, "a new phone explains alarms again before asking")

        running.setChoice(.opening, for: .isha)
        let relaunched = AdhanAlarmStore(defaults: fresh, catalog: chime)
        XCTAssertEqual(relaunched.storedChoices, [.fajr: .full, .maghrib: .opening, .isha: .opening])
    }

    /// The case from the review: 300 known ayahs restored, one more marked, 301 after a relaunch.
    @MainActor
    func testRestoredMemorizingSurvivesTheNextMark() async throws {
        let old = try makeDefaults()
        let source = MemorizeProgressStore(defaults: old)
        for ayah in 1...286 {
            source.markKnown(AyahRef(sura: 2, aya: ayah))
        }
        let store = InMemoryKeyValueStore()
        try BackupService(defaults: old, store: store).backUp()

        let fresh = try makeDefaults()
        let running = MemorizeProgressStore(defaults: fresh)
        try BackupService(defaults: fresh, store: store).restore()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
        XCTAssertEqual(running.statuses.count, 286)
        running.markKnown(AyahRef(sura: 112, aya: 1))
        XCTAssertEqual(MemorizeProgressStore(defaults: fresh).statuses.count, 287)
    }

    /// A Memorize session borrows the player: the backup must carry the reader's modes, not its own.
    @MainActor
    func testABackupMadeInAMemorizeSessionHoldsTheReadersPlayModes() throws {
        XCTAssertEqual(BackupService.borrowedModesKey, HifzBorrowedModes.storageKey)
        let source = try makeDefaults()
        source.set(Data([1]), forKey: HifzBorrowedModes.storageKey)
        source.set(Data([2]), forKey: ListenPlayer.modesKey)
        let store = InMemoryKeyValueStore()
        try BackupService(defaults: source, store: store).backUp()

        let target = try makeDefaults()
        target.set(Data([3]), forKey: HifzBorrowedModes.storageKey)
        try BackupService(defaults: target, store: store).restore()
        XCTAssertEqual(target.data(forKey: ListenPlayer.modesKey), Data([1]))
        XCTAssertNil(target.object(forKey: HifzBorrowedModes.storageKey), "nothing left to give back at launch")
    }

    func testTheNoticeIsPostedOnlyAfterARestoreThatWorked() throws {
        let service = BackupService(defaults: try makeDefaults(), store: InMemoryKeyValueStore())
        var count = 0
        let token = NotificationCenter.default.addObserver(forName: .fiveSkiesBackupRestored, object: nil, queue: nil) { _ in
            count += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }
        XCTAssertThrowsError(try service.restore())
        XCTAssertEqual(count, 0)
        try service.backUp()
        try service.restore()
        XCTAssertEqual(count, 1)
    }

    // MARK: - Version 4

    /// All 6,236 ayahs known, each with its dates. Uncompressed this went over the limit.
    func testAWholeQuranOfProgressFits() throws {
        let entries = (0..<6236).map { index in
            "{\"sura\":\(index % 114 + 1),\"aya\":\(index % 286 + 1),\"status\":\"known\","
                + "\"knownSince\":\(780_000_000 + index * 977).123,\"reviewStage\":\(index % 6),"
                + "\"nextReview\":\(790_000_000 + index * 1009).456}"
        }
        let list = Data(("[" + entries.joined(separator: ",") + "]").utf8)
        XCTAssertGreaterThan(list.count * 4 / 3, BackupService.maxBytes * 8 / 10)
        let source = try makeDefaults()
        source.set(list, forKey: "memorizeProgress")
        source.set(Data(list.prefix(300_000)), forKey: "quranBookmarks")
        let store = InMemoryKeyValueStore()
        try BackupService(defaults: source, store: store).backUp()
        let saved = try XCTUnwrap(store.data(forKey: BackupService.cloudKey))
        XCTAssertLessThan(saved.count, BackupService.maxBytes / 2)

        let target = try makeDefaults()
        try BackupService(defaults: target, store: store).restore()
        XCTAssertEqual(target.data(forKey: "memorizeProgress"), list)
    }

    func testVersionsOneToThreeStillRestore() throws {
        for version in 1...3 {
            let payload = try PropertyListSerialization.data(
                fromPropertyList: [
                    "settings.asrRule": "hanafi",
                    "guide.lastStep": ["a": 1],
                    // Added in version 4, so an older backup never writes it.
                    "adhanAlarm.choice.fajr": "full"
                ] as [String: Any],
                format: .binary,
                options: 0
            )
            let store = InMemoryKeyValueStore()
            store.setData(try BackupService.encode(BackupSnapshot(
                version: version,
                createdAt: Date(timeIntervalSince1970: 1_795_000_000),
                keys: ["adhanAlarm.choice.fajr", "guide.lastStep", "settings.asrRule"],
                payload: payload
            )), forKey: BackupService.cloudKey)
            let target = try makeDefaults()
            XCTAssertEqual(try BackupService(defaults: target, store: store).restore(), version == 3 ? 2 : 1)
            XCTAssertEqual(target.string(forKey: "settings.asrRule"), "hanafi")
            XCTAssertNil(target.object(forKey: "adhanAlarm.choice.fajr"))
        }
    }

    func testAVersionFourPayloadThatIsNotCompressedIsUnreadable() throws {
        let store = InMemoryKeyValueStore()
        store.setData(try BackupService.encode(BackupSnapshot(
            version: 4, createdAt: Date(timeIntervalSince1970: 1_795_000_000), keys: [], payload: Data([1, 2, 3])
        )), forKey: BackupService.cloudKey)
        XCTAssertThrowsError(try BackupService(defaults: try makeDefaults(), store: store).restore()) { error in
            XCTAssertEqual(error as? BackupError, .unreadable)
        }
    }

    func testVersionFourKeys() {
        XCTAssertTrue(BackupService.isIncluded("adhanAlarm.choice.fajr"))
        XCTAssertTrue(BackupService.isIncluded(AdhanAlarmStore.Keys.voice))
        XCTAssertFalse(BackupService.isIncluded(AdhanAlarmStore.Keys.voice, version: 3))
        XCTAssertFalse(BackupService.isIncluded(AdhanAlarmStore.Keys.explained))
        XCTAssertFalse(BackupService.isIncluded(AdhanAlarmKitBridge.signaturesKey))
    }
}
