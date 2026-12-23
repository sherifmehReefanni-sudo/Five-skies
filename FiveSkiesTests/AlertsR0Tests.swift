import AVFoundation
import XCTest
@testable import FiveSkies

/// Round 0, alerts: the removed adhan recording falls back to the chime, the words are honest
/// about it, taps on every kind of alert go somewhere, and alerts keep their moment.
final class AlertsR0Tests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        for name in suiteNames {
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
        suiteNames = []
        super.tearDown()
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "AlertsR0Tests-\(UUID().uuidString)"
        suiteNames.append(name)
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    private func calendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: identifier))
        return calendar
    }

    private func voice(
        _ id: String,
        kind: AdhanVoice.Kind = .adhan,
        fajr: String? = nil
    ) -> AdhanVoice {
        AdhanVoice(
            id: id, name: id, kind: kind, credit: "", licence: "",
            files: AdhanVoice.Files(full: "\(id)-full.caf", fajr: fajr, opening: "\(id)-opening.caf")
        )
    }

    private var soundPreferences: AlertPreferences {
        var modes: [Prayer: AlertMode] = [:]
        for prayer in Prayer.allCases {
            modes[prayer] = .sound
        }
        return AlertPreferences(modes: modes, reminderMinutesBefore: 0)
    }

    // MARK: - The removed recording

    func testASavedVoiceThatIsGoneFallsBackToTheChime() throws {
        let defaults = try makeDefaults()
        defaults.set("removed-voice", forKey: AdhanAlarmStore.Keys.voice)
        // Even with another recording listed first, nobody gets a voice they did not pick.
        let catalog = AdhanVoiceCatalog(
            voices: [voice("new"), voice(AdhanVoice.chimeID, kind: .chime)],
            hasFile: { _ in true }
        )
        let store = AdhanAlarmStore(defaults: defaults, catalog: catalog)
        XCTAssertEqual(store.voice?.id, AdhanVoice.chimeID)
        XCTAssertEqual(store.voiceKind, .chime)
        XCTAssertTrue(store.hasAdhanRecording)
        XCTAssertEqual(store.settings(legacy: soundPreferences).voiceID, AdhanVoice.chimeID)
        store.setVoice(id: "new")
        XCTAssertEqual(store.voiceKind, .adhan)
    }

    /// Someone who had the recording at every prayer still gets an alert with a bundled sound.
    func testSavedFullAndOpeningChoicesStillSoundWithTheBundledVoice() throws {
        let defaults = try makeDefaults()
        defaults.set("removed-voice", forKey: AdhanAlarmStore.Keys.voice)
        let bundle = Bundle(for: AppSettings.self)
        let store = AdhanAlarmStore(defaults: defaults, catalog: AdhanVoiceCatalog.live(bundle: bundle))
        for (index, prayer) in Prayer.allCases.enumerated() {
            store.setChoice(index.isMultiple(of: 2) ? .full : .opening, for: prayer)
        }
        let settings = store.settings(legacy: soundPreferences)
        for prayer in Prayer.allCases {
            for access in [AdhanCapability.AlarmAccess.unsupported, .notAsked, .denied, .allowed] {
                let made = AdhanAlarmPlan.resolve(
                    choice: settings.choice(for: prayer),
                    prayer: prayer,
                    sounds: settings.sounds,
                    capability: AdhanCapability(alarmAccess: access)
                )
                XCTAssertTrue([.openingNotification, .fullAlarm].contains(made.delivery), "\(prayer) \(access)")
            }
        }
        for name in [settings.sounds.full, settings.sounds.opening] {
            let file = try XCTUnwrap(name) as NSString
            XCTAssertNotNil(bundle.url(forResource: file.deletingPathExtension, withExtension: file.pathExtension))
        }
    }

    /// With no voice at all the notification still comes, with the system tone.
    func testWithoutAnySoundFileTheAlertUsesTheTone() {
        let made = AdhanAlarmPlan.resolve(
            choice: .full, prayer: .isha, sounds: AdhanSoundSet(),
            capability: AdhanCapability(alarmAccess: .allowed)
        )
        XCTAssertEqual(made.delivery, .openingNotification)
        let alert = PlannedAdhanAlert(
            id: "adhan-alert-2026-12-23-isha", dayKey: "2026-12-23", prayer: .isha,
            fireDate: Date(timeIntervalSince1970: 1_000), soundFile: nil
        )
        let item = AdhanAlarmPlan.notification(for: alert, isPrivate: false)
        XCTAssertTrue(item.hasSound)
        XCTAssertNil(item.soundFile)
        XCTAssertEqual(item.title, "Isha")
        XCTAssertEqual(AdhanAlarmPlan.notification(for: alert, isPrivate: true).title, NotificationPlan.privateTitle)
    }

    // MARK: - Honest words

    func testWithTheChimeNothingPromisesAnAdhan() {
        for choice in AdhanAlertChoice.allCases {
            for text in [choice.displayName(for: .chime), choice.detail(for: .chime)] {
                XCTAssertFalse(text.lowercased().contains("adhan"), text)
            }
        }
        let words = [
            AdhanSettingsText.fullTitle(.chime), AdhanSettingsText.turnOn(.chime),
            AdhanSettingsText.explanation(.chime), AdhanSettingsText.playNow(.chime),
            AdhanSettingsText.testShort(.chime), AdhanSettingsText.testAlarm(.chime)
        ]
        for text in words {
            XCTAssertFalse(text.lowercased().contains("adhan"), text)
        }
        XCTAssertNil(AdhanSettingsText.fajrNote(.chime, hasFajrRecording: false))
        XCTAssertEqual(AdhanAlertChoice.full.displayName(for: .adhan), "Full adhan")
        XCTAssertEqual(AdhanAlertChoice.opening.displayName(for: .adhan), "Adhan opening")
        let names = Set(AdhanAlertChoice.allCases.map { $0.displayName(for: .chime) })
        XCTAssertEqual(names.count, AdhanAlertChoice.allCases.count)
    }

    func testTheFajrNoteSaysWhichRecordingPlays() throws {
        let own = try XCTUnwrap(AdhanSettingsText.fajrNote(.adhan, hasFajrRecording: true))
        let regular = try XCTUnwrap(AdhanSettingsText.fajrNote(.adhan, hasFajrRecording: false))
        XCTAssertNotEqual(own, regular)
    }

    // MARK: - Several voices

    /// A second voice is files and one entry in the list: each is offered, and Fajr has its own file.
    func testEveryVoiceWithFilesIsOfferedAndFajrUsesItsOwnFile() throws {
        let voices = [
            voice(AdhanVoice.chimeID, kind: .chime),
            voice("one", fajr: "one-fajr.caf"),
            voice("two", fajr: "two-fajr.caf")
        ]
        let catalog = AdhanVoiceCatalog(voices: voices, hasFile: { $0 != "two-fajr.caf" })
        XCTAssertEqual(catalog.voices.map(\.id), [AdhanVoice.chimeID, "one", "two"])
        let store = AdhanAlarmStore(defaults: try makeDefaults(), catalog: catalog)
        store.setVoice(id: "one")
        for prayer in Prayer.allCases {
            store.setChoice(.full, for: prayer)
        }
        let newYork = try calendar("America/New_York")
        let start = try XCTUnwrap(newYork.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 5)))
        func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
        let day = PrayerDay(
            fajr: at(1), sunrise: at(2), dhuhr: at(7), asr: at(9.5),
            maghrib: at(12), isha: at(13), tomorrowFajr: at(25)
        )
        func files() -> [Prayer: String] {
            let plan = AdhanAlarmPlan.plan(
                days: [day], settings: store.settings(legacy: soundPreferences),
                capability: AdhanCapability(alarmAccess: .allowed), now: start, calendar: newYork
            )
            return Dictionary(uniqueKeysWithValues: plan.alarms.compactMap { alarm in
                alarm.soundFile.map { (alarm.prayer, $0) }
            })
        }
        XCTAssertEqual(files()[.fajr], "one-fajr.caf")
        XCTAssertEqual(files()[.dhuhr], "one-full.caf")
        // Its Fajr file is listed but not on the phone: the regular recording plays.
        store.setVoice(id: "two")
        XCTAssertEqual(files()[.fajr], "two-full.caf")
    }

    /// A listed file that is missing, or a short clip that is too long, would play the system tone.
    func testEveryListedSoundIsBundledAndShortClipsAreShortEnough() throws {
        let bundle = Bundle(for: AppSettings.self)
        func url(_ name: String) throws -> URL {
            let file = name as NSString
            return try XCTUnwrap(bundle.url(forResource: file.deletingPathExtension, withExtension: file.pathExtension), name)
        }
        let list = try url(AdhanVoiceManifest.fileName + "." + AdhanVoiceManifest.fileExtension)
        let manifest = try XCTUnwrap(AdhanVoiceManifest.decode(try Data(contentsOf: list)))
        for voice in manifest.voices {
            for name in [voice.files.full, voice.files.fajr, voice.files.opening].compactMap({ $0 }) {
                _ = try url(name)
            }
            let clip = try AVAudioFile(forReading: try url(try XCTUnwrap(voice.files.opening, voice.id)))
            let seconds = Double(clip.length) / clip.processingFormat.sampleRate
            XCTAssertLessThan(seconds, AdhanVoiceCatalog.openingLimitSeconds, voice.id)
        }
    }

    // MARK: - Taps

    func testEveryKindOfAlertLeadsSomewhere() {
        func tap(_ id: String, isDefault: Bool = true, recording: Bool = true) -> AlertTap {
            AlertTap.destination(identifier: id, isDefaultAction: isDefault, hasRecording: recording)
        }
        for id in [
            "prayer-2026-12-23-asr", "reminder-2026-12-23-asr", "end-2026-12-23-asr",
            "night-2026-12-24", DailyReminderPlan.identifier
        ] {
            XCTAssertEqual(tap(id), .today, id)
        }
        XCTAssertEqual(tap("adhan-alert-2026-12-23-fajr"), .player(.fajr))
        XCTAssertEqual(tap(AdhanAlarmPlan.testNotificationID), .player(nil))
        // Only the chime: nothing more to hear, so the prayer times.
        XCTAssertEqual(tap("adhan-alert-2026-12-23-fajr", recording: false), .today)
        XCTAssertEqual(tap("prayer-2026-12-23-asr", isDefault: false), .nothing)
        XCTAssertEqual(tap("something-else"), .nothing)
    }

    func testTheRouterHandsTheTapOn() {
        let router = AdhanAlarmRouter()
        router.follow(.nothing, time: nil)
        XCTAssertNil(router.tab)
        XCTAssertNil(router.request)
        router.follow(.today, time: nil)
        XCTAssertEqual(router.tab, .today)
        XCTAssertNil(router.request)
        let fired = Date(timeIntervalSince1970: 1_000)
        router.follow(.player(.maghrib), time: fired)
        XCTAssertEqual(router.request?.prayer, .maghrib)
        XCTAssertEqual(router.request?.time, fired)

        let alarm = AdhanAlarmRouter()
        alarm.openFromAlarm(prayerRawValue: "fajr", hasRecording: false)
        XCTAssertEqual(alarm.tab, .today)
        XCTAssertNil(alarm.request)
    }

    // MARK: - What one refresh writes

    func testOneWriterManagesBothKindsButNotTheTestOrTheDailyReminder() {
        for id in ["prayer-a", "reminder-a", "end-a", "night-a", "adhan-alert-2026-12-23-fajr"] {
            XCTAssertTrue(NotificationScheduler.isManaged(id), id)
        }
        XCTAssertFalse(NotificationScheduler.isManaged(AdhanAlarmPlan.testNotificationID))
        XCTAssertFalse(NotificationScheduler.isManaged(DailyReminderPlan.identifier))
    }

    func testOnlyTheLatestAlertAsksToOpenTheApp() {
        func item(_ id: String, _ seconds: Double) -> PlannedNotification {
            PlannedNotification(
                id: id, fireDate: Date(timeIntervalSince1970: seconds), title: id, body: "Body.",
                hasSound: true, soundFile: "a.caf"
            )
        }
        // The adhan alerts come after the ordinary ones, so the list is not in time order.
        let plan = [item("a", 100), item("c", 300), item("b", 200)]
        let noted = NotificationPlan.notingTheEnd(of: plan)
        XCTAssertEqual(noted.map(\.id), ["a", "c", "b"])
        XCTAssertEqual(noted.map(\.body), ["Body.", "Body. " + NotificationPlan.lastAlertNote, "Body."])
        XCTAssertEqual(noted[1].soundFile, "a.caf")
        XCTAssertEqual(noted[1].fireDate, plan[1].fireDate)
        XCTAssertTrue(NotificationPlan.notingTheEnd(of: []).isEmpty)
        for prayer in Prayer.allCases {
            XCTAssertFalse(NotificationPlan.lastAlertNote.contains(prayer.displayName))
        }
    }

    func testAWeekOfNightAlarmsButOnlyTwoAsNotifications() {
        XCTAssertGreaterThanOrEqual(NightAlarmPlan.maxAlarms, 4)
        XCTAssertEqual(NightAlarmPlan.maxScheduled, 2)
        XCTAssertLessThanOrEqual(NightAlarmPlan.maxAlarms, 9, "nine nights are worked out")
    }

    // MARK: - Moments, travel and clock changes

    func testAlertsForTheIPhonesPlaceFollowItsClockAndOthersDoNot() throws {
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let london = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let here = Place(coordinate: .makkah, timeZone: newYork, isFallback: false)
        XCTAssertTrue(NotificationScheduler.followsPhoneClock(place: here, hasChosenCity: false, phoneZone: newYork))
        XCTAssertFalse(NotificationScheduler.followsPhoneClock(place: here, hasChosenCity: true, phoneZone: newYork))
        XCTAssertFalse(NotificationScheduler.followsPhoneClock(place: here, hasChosenCity: false, phoneZone: london))
    }

    /// London chosen on a phone in New York that then flies to Tokyo: the moment stays London's.
    func testAChosenCitysAlertIsTheSameMomentInAnyTimeZone() throws {
        let moment = Date(timeIntervalSince1970: 1_798_000_000)
        let newYork = try calendar("America/New_York")
        let tokyo = try calendar("Asia/Tokyo")
        let parts = NotificationScheduler.triggerComponents(for: moment, followsPhoneClock: false, calendar: newYork)
        XCTAssertNotNil(parts.timeZone)
        XCTAssertEqual(newYork.date(from: parts), moment)
        XCTAssertEqual(tokyo.date(from: parts), moment)
    }

    func testTheIPhonesOwnPlaceUsesLocalParts() throws {
        let newYork = try calendar("America/New_York")
        let moment = try XCTUnwrap(newYork.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 5, minute: 30)))
        let parts = NotificationScheduler.triggerComponents(for: moment, followsPhoneClock: true, calendar: newYork)
        XCTAssertNil(parts.timeZone)
        XCTAssertEqual(parts.hour, 5)
        XCTAssertEqual(parts.minute, 30)
        XCTAssertEqual(newYork.date(from: parts), moment)
    }

    /// 1:30 comes twice in New York on Nov 1, 2026. Neither alert may ring an hour off.
    func testTheRepeatedHourKeepsBothMoments() throws {
        let newYork = try calendar("America/New_York")
        let first = try XCTUnwrap(newYork.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 30)))
            .addingTimeInterval(3600)
        for moment in [first, first.addingTimeInterval(3600)] {
            XCTAssertEqual(newYork.component(.hour, from: moment), 1)
            let parts = NotificationScheduler.triggerComponents(for: moment, followsPhoneClock: true, calendar: newYork)
            XCTAssertEqual(newYork.date(from: parts), moment)
        }
    }

    // MARK: - Location

    func testALocationGoesStaleWithTimeAndWithTheTimeZone() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        func stale(_ age: TimeInterval?, zone: String? = "America/New_York") -> Bool {
            LocationProvider.isStale(
                fixDate: age.map { now.addingTimeInterval(-$0) }, fixZone: zone, now: now, zone: "America/New_York"
            )
        }
        XCTAssertTrue(stale(nil))
        XCTAssertFalse(stale(60))
        XCTAssertTrue(stale(LocationProvider.staleAfter + 1))
        XCTAssertTrue(stale(60, zone: "Europe/London"))
        XCTAssertTrue(stale(-60), "the clock was set back")
    }
}
