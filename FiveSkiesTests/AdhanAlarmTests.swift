import XCTest
@testable import FiveSkies

final class AdhanAlarmTests: XCTestCase {
    private var newYork = Calendar(identifier: .gregorian)

    override func setUpWithError() throws {
        newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
    }

    // MARK: - Helpers

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, in calendar: Calendar? = nil) throws -> Date {
        let used = calendar ?? newYork
        return try XCTUnwrap(used.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    /// A day with the same wall clock times in New York, whatever the date.
    private func prayerDay(_ year: Int, _ month: Int, _ day: Int) throws -> PrayerDay {
        let next = try XCTUnwrap(newYork.date(byAdding: .day, value: 1, to: try date(year, month, day, 5, 30)))
        return PrayerDay(
            fajr: try date(year, month, day, 5, 30),
            sunrise: try date(year, month, day, 6, 50),
            dhuhr: try date(year, month, day, 12, 0),
            asr: try date(year, month, day, 14, 40),
            maghrib: try date(year, month, day, 16, 35),
            isha: try date(year, month, day, 18, 0),
            tomorrowFajr: next
        )
    }

    private let chimeSounds = AdhanSoundSet(full: "full.caf", fajr: nil, opening: "opening.caf")

    private func settings(
        _ choices: [Prayer: AdhanAlertChoice],
        sounds: AdhanSoundSet? = nil
    ) -> AdhanAlarmSettings {
        var all: [Prayer: AdhanAlertChoice] = [:]
        for prayer in Prayer.allCases {
            all[prayer] = choices[prayer] ?? .tone
        }
        return AdhanAlarmSettings(choices: all, voiceID: "chime", sounds: sounds ?? chimeSounds)
    }

    private func everyPrayer(_ choice: AdhanAlertChoice) -> [Prayer: AdhanAlertChoice] {
        var all: [Prayer: AdhanAlertChoice] = [:]
        for prayer in Prayer.allCases {
            all[prayer] = choice
        }
        return all
    }

    private let allowed = AdhanCapability(alarmAccess: .allowed)

    // MARK: - Choices

    func testLegacyModeForEachChoice() {
        XCTAssertEqual(AdhanAlertChoice.off.legacyMode, .off)
        XCTAssertEqual(AdhanAlertChoice.silent.legacyMode, .silent)
        XCTAssertEqual(AdhanAlertChoice.tone.legacyMode, .sound)
        XCTAssertEqual(AdhanAlertChoice.opening.legacyMode, .sound)
        XCTAssertEqual(AdhanAlertChoice.full.legacyMode, .sound)
    }

    func testEffectiveChoiceFollowsTheOlderSettingWhenItIsOffOrSilent() {
        XCTAssertEqual(AdhanAlertChoice.effective(stored: .full, legacy: .off), .off)
        XCTAssertEqual(AdhanAlertChoice.effective(stored: .opening, legacy: .silent), .silent)
        XCTAssertEqual(AdhanAlertChoice.effective(stored: nil, legacy: .sound), .tone)
        XCTAssertEqual(AdhanAlertChoice.effective(stored: .off, legacy: .sound), .tone)
        XCTAssertEqual(AdhanAlertChoice.effective(stored: .full, legacy: .sound), .full)
        XCTAssertEqual(AdhanAlertChoice.effective(stored: .opening, legacy: .sound), .opening)
    }

    func testOnlyOpeningAndFullAreOwned() {
        XCTAssertFalse(AdhanAlertChoice.off.isOwnedByAdhanAlarm)
        XCTAssertFalse(AdhanAlertChoice.silent.isOwnedByAdhanAlarm)
        XCTAssertFalse(AdhanAlertChoice.tone.isOwnedByAdhanAlarm)
        XCTAssertTrue(AdhanAlertChoice.opening.isOwnedByAdhanAlarm)
        XCTAssertTrue(AdhanAlertChoice.full.isOwnedByAdhanAlarm)
    }

    func testStoreKeepsChoicesAndVoice() throws {
        let suite = "AdhanAlarmTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let voice = AdhanVoice(
            id: "chime", name: "Chime", kind: .chime, credit: "c", licence: "l",
            files: AdhanVoice.Files(full: "full.caf", fajr: nil, opening: "opening.caf")
        )
        let catalog = AdhanVoiceCatalog(voices: [voice], hasFile: { _ in true })

        let store = AdhanAlarmStore(defaults: defaults, catalog: catalog)
        XCTAssertEqual(store.choice(for: .fajr, legacy: .sound), .tone)
        XCTAssertFalse(store.fullAdhanExplained)
        store.setChoice(.full, for: .fajr)
        store.setChoice(.opening, for: .isha)
        store.setFullAdhanExplained(true)

        let again = AdhanAlarmStore(defaults: defaults, catalog: catalog)
        XCTAssertTrue(again.fullAdhanExplained)
        let preferences = AlertPreferences(modes: [.fajr: .sound, .dhuhr: .silent, .asr: .off, .maghrib: .sound, .isha: .sound], reminderMinutesBefore: 0)
        let made = again.settings(legacy: preferences)
        XCTAssertEqual(made.choice(for: .fajr), .full)
        XCTAssertEqual(made.choice(for: .dhuhr), .silent)
        XCTAssertEqual(made.choice(for: .asr), .off)
        XCTAssertEqual(made.choice(for: .maghrib), .tone)
        XCTAssertEqual(made.choice(for: .isha), .opening)
        XCTAssertEqual(made.voiceID, "chime")
        XCTAssertEqual(made.sounds, chimeSounds)
    }

    // MARK: - Voices

    func testManifestDecodes() throws {
        let json = """
        {"version":1,"voices":[
          {"id":"chime","name":"Chime","kind":"chime","credit":"a","licence":"b",
           "files":{"full":"x-29.caf","fajr":null,"opening":"x-20.caf"}},
          {"id":"later","name":"Later","kind":"adhan","credit":"a","licence":"b",
           "files":{"full":"later-full.caf","fajr":"later-fajr.caf","opening":"later-open.caf"}}
        ]}
        """
        let manifest = try XCTUnwrap(AdhanVoiceManifest.decode(Data(json.utf8)))
        XCTAssertEqual(manifest.voices.count, 2)
        XCTAssertEqual(manifest.voices[0].kind, .chime)
        XCTAssertFalse(manifest.voices[0].isAdhan)
        XCTAssertNil(manifest.voices[0].files.fajr)
        XCTAssertEqual(manifest.voices[1].files.fajr, "later-fajr.caf")
        XCTAssertNil(AdhanVoiceManifest.decode(Data("{\"version\":2,\"voices\":[]}".utf8)))
        XCTAssertNil(AdhanVoiceManifest.decode(Data("nonsense".utf8)))
    }

    func testVoicesWithoutFilesAreLeftOut() {
        let present = AdhanVoice(
            id: "a", name: "A", kind: .chime, credit: "", licence: "",
            files: AdhanVoice.Files(full: "a-full.caf", fajr: "a-fajr.caf", opening: "a-open.caf")
        )
        let missing = AdhanVoice(
            id: "b", name: "B", kind: .adhan, credit: "", licence: "",
            files: AdhanVoice.Files(full: "b-full.caf", fajr: nil, opening: nil)
        )
        let twice = AdhanVoice(
            id: "a", name: "A again", kind: .adhan, credit: "", licence: "",
            files: AdhanVoice.Files(full: "a-full.caf", fajr: nil, opening: nil)
        )
        let onDisk: Set<String> = ["a-full.caf", "a-open.caf"]
        let catalog = AdhanVoiceCatalog(voices: [present, missing, twice], hasFile: { onDisk.contains($0) })
        XCTAssertEqual(catalog.voices.map { $0.name }, ["A"])
        XCTAssertFalse(catalog.hasAdhanRecording)
        // The Fajr file is listed but not on disk, so Fajr uses the main recording.
        let sounds = catalog.sounds(for: present)
        XCTAssertEqual(sounds, AdhanSoundSet(full: "a-full.caf", fajr: nil, opening: "a-open.caf"))
        XCTAssertEqual(sounds.fullFile(for: .fajr), "a-full.caf")
    }

    func testFajrUsesItsOwnRecordingWhenThereIsOne() {
        let sounds = AdhanSoundSet(full: "full.caf", fajr: "fajr.caf", opening: "open.caf")
        XCTAssertEqual(sounds.fullFile(for: .fajr), "fajr.caf")
        XCTAssertEqual(sounds.fullFile(for: .dhuhr), "full.caf")
        XCTAssertEqual(sounds.fullFile(for: .isha), "full.caf")
        XCTAssertNil(AdhanSoundSet(full: nil, fajr: nil, opening: "open.caf").fullFile(for: .asr))
    }

    func testBundledManifestShipsOnlyTheChime() throws {
        let bundle = Bundle(for: AppSettings.self)
        let url = try XCTUnwrap(bundle.url(forResource: AdhanVoiceManifest.fileName, withExtension: AdhanVoiceManifest.fileExtension))
        let manifest = try XCTUnwrap(AdhanVoiceManifest.decode(try Data(contentsOf: url)))
        XCTAssertEqual(manifest.voices.map { $0.id }, [AdhanVoice.chimeID])
        XCTAssertEqual(manifest.voices.first?.name, "Chime")
        XCTAssertTrue(manifest.voices.filter { $0.isAdhan }.isEmpty)

        let catalog = AdhanVoiceCatalog.live(bundle: bundle)
        let chime = try XCTUnwrap(catalog.voice(id: AdhanVoice.chimeID))
        let sounds = catalog.sounds(for: chime)
        XCTAssertNotNil(sounds.full)
        XCTAssertNotNil(sounds.opening)
        XCTAssertNil(sounds.fajr)
        XCTAssertFalse(catalog.hasAdhanRecording)
    }

    func testComingNoteWording() {
        XCTAssertEqual(
            AdhanSettingsText.comingNote,
            "New adhan voices are on the way. Until then, alerts can play a tone or the chime."
        )
        for kind in [AdhanVoice.Kind.adhan, .chime] {
            XCTAssertTrue(AdhanSettingsText.explanation(kind).contains("silent"))
            XCTAssertTrue(AdhanSettingsText.explanation(kind).contains("alarm"))
            XCTAssertTrue(AdhanSettingsText.explanation(kind).contains("\(AdhanAlarmPlan.maxAlarms)"))
        }
    }

    // MARK: - Fallback rules

    func testResolveOrdinaryChoices() {
        let off = AdhanAlarmPlan.resolve(choice: .off, prayer: .asr, sounds: chimeSounds, capability: allowed)
        XCTAssertEqual(off, AdhanResolution(delivery: .none, fallback: nil))
        for choice in [AdhanAlertChoice.silent, .tone] {
            let made = AdhanAlarmPlan.resolve(choice: choice, prayer: .asr, sounds: chimeSounds, capability: allowed)
            XCTAssertEqual(made, AdhanResolution(delivery: .ordinary, fallback: nil))
        }
    }

    func testResolveOpening() {
        let withClip = AdhanAlarmPlan.resolve(choice: .opening, prayer: .asr, sounds: chimeSounds, capability: .none)
        XCTAssertEqual(withClip, AdhanResolution(delivery: .openingNotification, fallback: nil))
        let noClip = AdhanAlarmPlan.resolve(
            choice: .opening, prayer: .asr,
            sounds: AdhanSoundSet(full: "full.caf", fajr: nil, opening: nil),
            capability: allowed
        )
        XCTAssertEqual(noClip, AdhanResolution(delivery: .openingNotification, fallback: .noOpeningClip))
    }

    func testFullAdhanFallsBackToTheOpening() {
        func resolve(_ access: AdhanCapability.AlarmAccess, _ sounds: AdhanSoundSet) -> AdhanResolution {
            AdhanAlarmPlan.resolve(choice: .full, prayer: .maghrib, sounds: sounds, capability: AdhanCapability(alarmAccess: access))
        }
        XCTAssertEqual(resolve(.allowed, chimeSounds), AdhanResolution(delivery: .fullAlarm, fallback: nil))
        XCTAssertEqual(resolve(.unsupported, chimeSounds), AdhanResolution(delivery: .openingNotification, fallback: .needsNewerSystem))
        XCTAssertEqual(resolve(.notAsked, chimeSounds), AdhanResolution(delivery: .openingNotification, fallback: .alarmsNotAsked))
        XCTAssertEqual(resolve(.denied, chimeSounds), AdhanResolution(delivery: .openingNotification, fallback: .alarmsDenied))
        let openingOnly = AdhanSoundSet(full: nil, fajr: nil, opening: "opening.caf")
        XCTAssertEqual(resolve(.allowed, openingOnly), AdhanResolution(delivery: .openingNotification, fallback: .noFullRecording))
    }

    func testEveryFallbackHasPlainWords() {
        let reasons: [AdhanFallbackReason] = [
            .needsNewerSystem, .alarmsNotAsked, .alarmsDenied, .noFullRecording, .noOpeningClip, .schedulingFailed
        ]
        for reason in reasons {
            XCTAssertFalse(reason.message.isEmpty)
            XCTAssertFalse(reason.message.contains("\u{2014}"))
        }
    }

    // MARK: - Planning

    func testFullAdhanPlansAlarmsForTheComingPrayersNearestFirst() throws {
        let days = [try prayerDay(2026, 12, 3), try prayerDay(2026, 12, 4)]
        // 13:00 on the 3rd: Fajr and Dhuhr of the 3rd have passed.
        let plan = AdhanAlarmPlan.plan(
            days: days,
            settings: settings(everyPrayer(.full)),
            capability: allowed,
            now: try date(2026, 12, 3, 13, 0),
            calendar: newYork
        )
        XCTAssertEqual(plan.alarms.map { $0.id }, [
            "adhan-alert-2026-12-03-asr",
            "adhan-alert-2026-12-03-maghrib",
            "adhan-alert-2026-12-03-isha",
            "adhan-alert-2026-12-04-fajr",
            "adhan-alert-2026-12-04-dhuhr",
            "adhan-alert-2026-12-04-asr",
            "adhan-alert-2026-12-04-maghrib",
            "adhan-alert-2026-12-04-isha"
        ])
        XCTAssertEqual(plan.alarms.first?.fireDate, try date(2026, 12, 3, 14, 40))
        XCTAssertEqual(plan.alarms.compactMap { $0.soundFile }, Array(repeating: "full.caf", count: 8))
        XCTAssertTrue(plan.notifications.isEmpty)
        XCTAssertEqual(plan.resolutions[.asr], AdhanResolution(delivery: .fullAlarm, fallback: nil))
    }

    func testMixedChoicesPlanOnlyWhatThisModuleOwns() throws {
        let days = [try prayerDay(2026, 12, 3)]
        let fajrSounds = AdhanSoundSet(full: "full.caf", fajr: "fajr.caf", opening: "opening.caf")
        let plan = AdhanAlarmPlan.plan(
            days: days,
            settings: settings([.fajr: .full, .dhuhr: .off, .asr: .silent, .maghrib: .opening, .isha: .tone], sounds: fajrSounds),
            capability: allowed,
            now: try date(2026, 12, 3, 0, 0),
            calendar: newYork
        )
        XCTAssertEqual(plan.alarms.map { $0.id }, ["adhan-alert-2026-12-03-fajr"])
        XCTAssertEqual(plan.alarms.first?.soundFile, "fajr.caf")
        XCTAssertEqual(plan.notifications.map { $0.id }, ["adhan-alert-2026-12-03-maghrib"])
        XCTAssertEqual(plan.notifications.first?.soundFile, "opening.caf")
        XCTAssertEqual(plan.notifications.first?.fireDate, try date(2026, 12, 3, 16, 35))
    }

    func testWithoutAlarmAccessFullAdhanBecomesOpeningNotifications() throws {
        let days = [try prayerDay(2026, 12, 3)]
        for access in [AdhanCapability.AlarmAccess.unsupported, .notAsked, .denied] {
            let plan = AdhanAlarmPlan.plan(
                days: days,
                settings: settings(everyPrayer(.full)),
                capability: AdhanCapability(alarmAccess: access),
                now: try date(2026, 12, 3, 0, 0),
                calendar: newYork
            )
            XCTAssertTrue(plan.alarms.isEmpty)
            XCTAssertEqual(plan.notifications.count, 5)
            XCTAssertEqual(plan.notifications.compactMap { $0.soundFile }, Array(repeating: "opening.caf", count: 5))
            XCTAssertNotNil(plan.resolutions[.fajr]?.fallback)
        }
    }

    func testAlarmLimitKeepsTheNearestAndTurnsTheRestIntoNotifications() throws {
        let days = [try prayerDay(2026, 12, 3), try prayerDay(2026, 12, 4), try prayerDay(2026, 12, 5)]
        let plan = AdhanAlarmPlan.plan(
            days: days,
            settings: settings(everyPrayer(.full)),
            capability: allowed,
            now: try date(2026, 12, 3, 0, 0),
            calendar: newYork
        )
        XCTAssertEqual(plan.alarms.count, AdhanAlarmPlan.maxAlarms)
        XCTAssertEqual(plan.alarms.last?.id, "adhan-alert-2026-12-04-isha")
        XCTAssertEqual(plan.notifications.map { $0.dayKey }, Array(repeating: "2026-12-05", count: 5))
        XCTAssertEqual(plan.notifications.first?.soundFile, "opening.caf")
        let lastAlarm = try XCTUnwrap(plan.alarms.last)
        let firstNotification = try XCTUnwrap(plan.notifications.first)
        XCTAssertLessThan(lastAlarm.fireDate, firstNotification.fireDate)
        // Every prayer still has its nearest alarm, so none reports a fallback.
        XCTAssertNil(plan.resolutions[.fajr]?.fallback)

        let small = AdhanAlarmPlan.plan(
            days: days, settings: settings(everyPrayer(.full)), capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork, alarmLimit: 0
        )
        XCTAssertTrue(small.alarms.isEmpty)
        XCTAssertEqual(small.notifications.count, 15)
    }

    func testSlotsKeepOnlyTheNearestAlerts() throws {
        let days = [try prayerDay(2026, 12, 3), try prayerDay(2026, 12, 4), try prayerDay(2026, 12, 5)]
        // Fajr is a full adhan alarm and Isha an opening notification: six alerts in three days.
        let made = settings([.fajr: .full, .isha: .opening])
        let all = AdhanAlarmPlan.plan(
            days: days, settings: made, capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork
        )
        XCTAssertEqual(all.alarms.count + all.notifications.count, 6)
        let capped = AdhanAlarmPlan.plan(
            days: days, settings: made, capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork, slots: 3
        )
        XCTAssertEqual(capped.alarms.map { $0.id }, ["adhan-alert-2026-12-03-fajr", "adhan-alert-2026-12-04-fajr"])
        XCTAssertEqual(capped.notifications.map { $0.id }, ["adhan-alert-2026-12-03-isha"])
        let none = AdhanAlarmPlan.plan(
            days: days, settings: made, capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork, slots: 0
        )
        XCTAssertTrue(none.alarms.isEmpty)
        XCTAssertTrue(none.notifications.isEmpty)
    }

    func testARefusedAlarmFallsBackAndSaysSo() throws {
        let days = [try prayerDay(2026, 12, 3)]
        let wanted = AdhanAlarmPlan.plan(
            days: days, settings: settings(everyPrayer(.full)), capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork
        )
        // The phone took Fajr and Dhuhr and refused the third.
        let plan = AdhanAlarmPlan.keepingAlarms(
            in: wanted, openingFile: "opening.caf", reason: .schedulingFailed,
            where: { [.fajr, .dhuhr].contains($0.prayer) }
        )
        XCTAssertEqual(plan.alarms.map { $0.prayer }, [.fajr, .dhuhr])
        XCTAssertEqual(plan.notifications.map { $0.prayer }, [.asr, .maghrib, .isha])
        XCTAssertEqual(plan.notifications.compactMap { $0.soundFile }, Array(repeating: "opening.caf", count: 3))
        XCTAssertEqual(plan.resolutions[.fajr], AdhanResolution(delivery: .fullAlarm, fallback: nil))
        XCTAssertEqual(plan.resolutions[.asr], AdhanResolution(delivery: .openingNotification, fallback: .schedulingFailed))
        // All made: nothing changes.
        XCTAssertEqual(AdhanAlarmPlan.keepingAlarms(in: wanted, openingFile: "opening.caf", reason: .schedulingFailed, where: { _ in true }), wanted)
    }

    func testTheSameDayTwiceIsPlannedOnce() throws {
        let day = try prayerDay(2026, 12, 3)
        let plan = AdhanAlarmPlan.plan(
            days: [day, day], settings: settings(everyPrayer(.full)), capability: allowed,
            now: try date(2026, 12, 3, 0, 0), calendar: newYork
        )
        XCTAssertEqual(plan.alarms.count, 5)
        XCTAssertEqual(Set(plan.alarms.map { $0.id }).count, 5)
    }

    // MARK: - Daylight saving and time zones

    func testFallBackWeekendKeepsEveryPrayerOnItsOwnDay() throws {
        // Clocks go back in New York on Nov 1, 2026: that day is 25 hours long.
        let days = [try prayerDay(2026, 10, 31), try prayerDay(2026, 11, 1), try prayerDay(2026, 11, 2)]
        let plan = AdhanAlarmPlan.plan(
            days: days, settings: settings(everyPrayer(.full)), capability: allowed,
            now: try date(2026, 10, 31, 0, 0), calendar: newYork, alarmLimit: 15
        )
        XCTAssertEqual(plan.alarms.count, 15)
        XCTAssertEqual(Set(plan.alarms.map { $0.id }).count, 15)
        XCTAssertEqual(Set(plan.alarms.compactMap { AdhanAlarmPlan.alarmID(for: $0) }).count, 15)
        XCTAssertEqual(plan.alarms.filter { $0.dayKey == "2026-11-01" }.count, 5)
        // Fajr to Fajr across the change is 25 hours, and each alarm holds the exact moment.
        let before = try XCTUnwrap(plan.alarms.first { $0.id == "adhan-alert-2026-10-31-fajr" })
        let after = try XCTUnwrap(plan.alarms.first { $0.id == "adhan-alert-2026-11-01-fajr" })
        XCTAssertEqual(after.fireDate.timeIntervalSince(before.fireDate), 25 * 3600, accuracy: 1)
        XCTAssertEqual(after.fireDate, try date(2026, 11, 1, 5, 30))
    }

    func testSpringForwardDay() throws {
        // Clocks go forward in New York on Mar 14, 2027: that day is 23 hours long.
        let days = [try prayerDay(2027, 3, 13), try prayerDay(2027, 3, 14)]
        let plan = AdhanAlarmPlan.plan(
            days: days, settings: settings(everyPrayer(.full)), capability: allowed,
            now: try date(2027, 3, 13, 0, 0), calendar: newYork
        )
        XCTAssertEqual(plan.alarms.count, 10)
        let before = try XCTUnwrap(plan.alarms.first { $0.id == "adhan-alert-2027-03-13-fajr" })
        let after = try XCTUnwrap(plan.alarms.first { $0.id == "adhan-alert-2027-03-14-fajr" })
        XCTAssertEqual(after.fireDate.timeIntervalSince(before.fireDate), 23 * 3600, accuracy: 1)
        XCTAssertEqual(plan.alarms.map { $0.fireDate }, plan.alarms.map { $0.fireDate }.sorted())
    }

    func testATimeZoneChangeMovesTheDayKeysButNotTheMoments() throws {
        // The same prayer moments, planned with the calendar of a place far to the east.
        var kiritimati = Calendar(identifier: .gregorian)
        kiritimati.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
        let days = [try prayerDay(2026, 11, 10)]
        let now = try date(2026, 11, 10, 0, 0)
        let home = AdhanAlarmPlan.plan(days: days, settings: settings(everyPrayer(.full)), capability: allowed, now: now, calendar: newYork)
        let away = AdhanAlarmPlan.plan(days: days, settings: settings(everyPrayer(.full)), capability: allowed, now: now, calendar: kiritimati)
        XCTAssertEqual(home.alarms.map { $0.fireDate }, away.alarms.map { $0.fireDate })
        XCTAssertEqual(home.alarms.first?.dayKey, "2026-11-10")
        XCTAssertEqual(away.alarms.first?.dayKey, "2026-11-11")
        // The ids differ, so a sync after the change drops the old alarms and sets the new ones.
        let homeIDs = Set(home.alarms.compactMap { AdhanAlarmPlan.alarmID(for: $0) })
        let awayIDs = Set(away.alarms.compactMap { AdhanAlarmPlan.alarmID(for: $0) })
        XCTAssertEqual(homeIDs.count, 5)
        XCTAssertTrue(homeIDs.isDisjoint(with: awayIDs))
        XCTAssertTrue(awayIDs.allSatisfy { AdhanAlarmPlan.isOurs($0) })
    }

    // MARK: - Ids and ownership

    func testAlarmIDsAreStableValidAndOurs() throws {
        let alert = PlannedAdhanAlert(
            id: "adhan-alert-2026-12-03-asr", dayKey: "2026-12-03", prayer: .asr,
            fireDate: try date(2026, 12, 3, 14, 40), soundFile: "full.caf"
        )
        XCTAssertEqual(AdhanAlarmPlan.alarmIDString(for: alert), "ADA4A1A0-0000-4000-8000-002026120303")
        let id = try XCTUnwrap(AdhanAlarmPlan.alarmID(for: alert))
        XCTAssertTrue(AdhanAlarmPlan.isOurs(id))
        XCTAssertFalse(AdhanAlarmPlan.isTestAlarm(id))
        XCTAssertEqual(AdhanAlarmPlan.alarmID(for: alert), id)

        let bad = PlannedAdhanAlert(id: "x", dayKey: "today", prayer: .asr, fireDate: alert.fireDate, soundFile: nil)
        XCTAssertNil(AdhanAlarmPlan.alarmID(for: bad))

        let test = try XCTUnwrap(AdhanAlarmPlan.testAlarmID)
        XCTAssertTrue(AdhanAlarmPlan.isOurs(test))
        XCTAssertTrue(AdhanAlarmPlan.isTestAlarm(test))
    }

    func testPrayerNumbers() {
        XCTAssertEqual(Prayer.allCases.map { AdhanAlarmPlan.prayerNumber($0) }, [1, 2, 3, 4, 5])
    }

    func testOtherAlarmsAreNeverOurs() throws {
        // The night alarm (NightAlarmKitScheduler.idPrefix, iOS 26 only).
        let night = try XCTUnwrap(UUID(uuidString: "5E7A1A40-0000-4000-8000-000020261203"))
        XCTAssertFalse(AdhanAlarmPlan.isOurs(night))
    }

    func testNotificationIDsBelongToNoOtherPlan() {
        let id = AdhanAlarmPlan.notificationID(dayKey: "2026-12-03", prayer: .isha)
        XCTAssertEqual(id, "adhan-alert-2026-12-03-isha")
        XCTAssertTrue(AdhanAlarmPlan.isAdhanNotification(id))
        XCTAssertFalse(NotificationPlan.isOwned(id))
        XCTAssertFalse(NotificationPlan.isOwned(AdhanAlarmPlan.testNotificationID))
        XCTAssertFalse(AdhanAlarmPlan.isAdhanNotification("prayer-2026-12-03-isha"))
        XCTAssertEqual(AdhanAlarmPlan.prayer(fromNotificationID: id), .isha)
        XCTAssertNil(AdhanAlarmPlan.prayer(fromNotificationID: AdhanAlarmPlan.testNotificationID))
        XCTAssertNil(AdhanAlarmPlan.prayer(fromNotificationID: "prayer-2026-12-03-isha"))
    }

    func testSignatureChangesWithTimeSoundAndPrivacy() throws {
        let base = PlannedAdhanAlert(
            id: "a", dayKey: "2026-12-03", prayer: .asr,
            fireDate: try date(2026, 12, 3, 14, 40), soundFile: "full.caf"
        )
        let later = PlannedAdhanAlert(
            id: "a", dayKey: "2026-12-03", prayer: .asr,
            fireDate: try date(2026, 12, 3, 14, 41), soundFile: "full.caf"
        )
        let otherSound = PlannedAdhanAlert(
            id: "a", dayKey: "2026-12-03", prayer: .asr,
            fireDate: try date(2026, 12, 3, 14, 40), soundFile: "other.caf"
        )
        let signature = AdhanAlarmPlan.signature(for: base, isPrivate: false)
        XCTAssertEqual(signature, AdhanAlarmPlan.signature(for: base, isPrivate: false))
        XCTAssertNotEqual(signature, AdhanAlarmPlan.signature(for: later, isPrivate: false))
        XCTAssertNotEqual(signature, AdhanAlarmPlan.signature(for: otherSound, isPrivate: false))
        XCTAssertNotEqual(signature, AdhanAlarmPlan.signature(for: base, isPrivate: true))
    }

    // MARK: - Suppression

    func testOwnsPrayer() {
        let made = settings([.fajr: .full, .dhuhr: .opening, .asr: .tone, .maghrib: .silent, .isha: .off])
        XCTAssertTrue(AdhanAlarmPlan.ownsPrayer(.fajr, settings: made))
        XCTAssertTrue(AdhanAlarmPlan.ownsPrayer(.dhuhr, settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsPrayer(.asr, settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsPrayer(.maghrib, settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsPrayer(.isha, settings: made))
        XCTAssertTrue(AdhanAlarmPlan.ownsNotification(id: "prayer-2026-12-03-fajr", settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsNotification(id: "prayer-2026-12-03-asr", settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsNotification(id: "reminder-2026-12-03-fajr", settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsNotification(id: "end-2026-12-03-fajr", settings: made))
        XCTAssertFalse(AdhanAlarmPlan.ownsNotification(id: "night-2026-12-03", settings: made))
    }

    func testOrdinaryPlanLosesOnlyTheOwnedPrayerAlerts() throws {
        let days = [try prayerDay(2026, 12, 3)]
        var modes: [Prayer: AlertMode] = [:]
        for prayer in Prayer.allCases {
            modes[prayer] = .sound
        }
        let preferences = AlertPreferences(modes: modes, reminderMinutesBefore: 10)
        let ordinary = NotificationPlan.make(days: days, preferences: preferences, now: try date(2026, 12, 3, 0, 0), calendar: newYork)
        XCTAssertEqual(ordinary.count, 10)

        let made = settings([.fajr: .full, .maghrib: .opening])
        let kept = AdhanAlarmPlan.removingOwnedPrayers(from: ordinary, settings: made)
        XCTAssertEqual(kept.count, 8)
        XCTAssertFalse(kept.contains { $0.id == "prayer-2026-12-03-fajr" })
        XCTAssertFalse(kept.contains { $0.id == "prayer-2026-12-03-maghrib" })
        XCTAssertTrue(kept.contains { $0.id == "reminder-2026-12-03-fajr" })
        XCTAssertTrue(kept.contains { $0.id == "reminder-2026-12-03-maghrib" })
        XCTAssertTrue(kept.contains { $0.id == "prayer-2026-12-03-asr" })

        // Nothing owned: the plan comes back untouched.
        XCTAssertEqual(AdhanAlarmPlan.removingOwnedPrayers(from: ordinary, settings: settings([:])), ordinary)

        // Together the two plans alert once for each prayer.
        let adhan = AdhanAlarmPlan.plan(days: days, settings: made, capability: allowed, now: try date(2026, 12, 3, 0, 0), calendar: newYork)
        let prayerAlerts = kept.filter { $0.id.hasPrefix(NotificationPlan.prayerPrefix) }.count
        XCTAssertEqual(prayerAlerts + adhan.alarms.count + adhan.notifications.count, 5)
    }

    // MARK: - Wording

    func testPrivateModeHidesThePrayerName() {
        XCTAssertEqual(AdhanAlarmPlan.title(for: .asr, isPrivate: false), "Asr")
        XCTAssertEqual(AdhanAlarmPlan.title(for: .asr, isPrivate: true), NotificationPlan.privateTitle)
        XCTAssertEqual(AdhanAlarmPlan.body(for: .asr, isPrivate: true), NotificationPlan.privateBody)
        XCTAssertFalse(AdhanAlarmPlan.body(for: .asr, isPrivate: true).contains("Asr"))
    }

    func testTestFiresInOneMinute() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(AdhanAlarmPlan.testFireDate(now: now), now.addingTimeInterval(60))
    }

    // MARK: - Scheduler and router stay quiet in tests

    @MainActor
    func testDisabledSchedulerDoesNothing() async throws {
        let scheduler = AdhanAlarmScheduler(isEnabled: false)
        let wanted = await scheduler.sync(
            times: [try prayerDay(2026, 12, 3)],
            settings: settings(everyPrayer(.full)),
            now: try date(2026, 12, 3, 0, 0),
            calendar: newYork,
            isPrivate: false,
            slots: nil
        )
        XCTAssertTrue(wanted.isEmpty)
        XCTAssertTrue(scheduler.resolutions.isEmpty)
        XCTAssertEqual(scheduler.alarmAccess, .unsupported)
    }

    func testRouterOpensAndCloses() {
        let router = AdhanAlarmRouter()
        XCTAssertNil(router.request)
        router.openFromAlarm(prayerRawValue: "maghrib", hasRecording: true)
        XCTAssertEqual(router.request?.prayer, .maghrib)
        router.openFromAlarm(prayerRawValue: "", hasRecording: true)
        XCTAssertNil(router.request?.prayer)
        XCTAssertNotNil(router.request)
        router.close()
        XCTAssertNil(router.request)
    }
}
