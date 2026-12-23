import XCTest
@testable import FiveSkies

/// Round 0, alerts, second round: what the independent check found. Which place may be planned for,
/// what happens after a flight, alarms the phone refuses, and a restored backup's odd cases.
final class AlertsRound2Tests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        for name in suiteNames {
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
        suiteNames = []
        super.tearDown()
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "AlertsRound2Tests-\(UUID().uuidString)"
        suiteNames.append(name)
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    private func zone(_ identifier: String) throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: identifier))
    }

    private func place(_ identifier: String) throws -> Place {
        Place(coordinate: Coordinate(latitude: 40.71, longitude: -74.01), timeZone: try zone(identifier), isFallback: false)
    }

    private let winter = Date(timeIntervalSince1970: 1_798_000_000)

    // MARK: - 1. A first location that is slow or fails

    /// Location is allowed and nothing has come yet, however long it takes: no place, so no plan.
    func testASlowOrFailedFirstLocationPlansNothing() throws {
        let known = NotificationPlaceRule.place(known: nil, isAwaitingFix: true)
        XCTAssertNil(known)
        XCTAssertEqual(NotificationScheduler.action(place: known, hasChosenCity: false, now: winter), .nothing)

        // The scheduler asks the app every time and does not fall back on anything of its own.
        let scheduler = NotificationScheduler(isEnabled: true)
        var asked = 0
        scheduler.refreshSource = {
            asked += 1
            return nil
        }
        scheduler.refreshNow()
        scheduler.refreshNow()
        XCTAssertEqual(asked, 2)
    }

    /// Location refused and no city chosen: Makkah's times, labelled, whatever the phone's zone.
    func testTheMakkahDefaultIsStillPlannedWhenNoLocationIsComing() throws {
        let place = NotificationPlaceRule.place(known: nil, isAwaitingFix: false)
        XCTAssertEqual(
            NotificationScheduler.action(place: place, hasChosenCity: false, now: winter, phoneZone: try zone("America/New_York")),
            .plan
        )
    }

    // MARK: - 2. After a flight

    func testAnOldPlaceIsNeverPlannedOnANewClock() throws {
        func action(_ place: Place, phone: String, chosen: Bool = false) throws -> NotificationScheduler.RefreshAction {
            NotificationScheduler.action(place: place, hasChosenCity: chosen, now: winter, phoneZone: try zone(phone))
        }
        let home = try place("America/New_York")
        XCTAssertEqual(try action(home, phone: "America/New_York"), .plan)
        // Landed in London, app not opened or its location failed: every alert stays where it is.
        XCTAssertEqual(try action(home, phone: "Europe/London"), .hold)
        // The location came in: found on London's clock.
        XCTAssertEqual(try action(try place("Europe/London"), phone: "Europe/London"), .plan)
        // Home again without ever opening the app.
        XCTAssertEqual(try action(home, phone: "America/New_York"), .plan)
        // Another name for the same time is not another clock.
        XCTAssertEqual(try action(home, phone: "America/Detroit"), .plan)
        // A chosen city does not depend on where the phone is.
        XCTAssertEqual(try action(home, phone: "Europe/London", chosen: true), .plan)
    }

    func testWhileWaitingOnlySwitchedOffAndSilencedAlertsChange() {
        var modes: [Prayer: AlertMode] = [:]
        for prayer in Prayer.allCases {
            modes[prayer] = .sound
        }
        modes[.dhuhr] = .off
        modes[.asr] = .silent
        let preferences = AlertPreferences(modes: modes, reminderMinutesBefore: 10)
        func change(_ id: String) -> NotificationPlan.HeldChange {
            NotificationPlan.heldChange(id: id, preferences: preferences)
        }
        XCTAssertEqual(change("prayer-2026-12-24-fajr"), .keep(isSilent: false))
        XCTAssertEqual(change("adhan-alert-2026-12-24-fajr"), .keep(isSilent: false))
        XCTAssertEqual(change("prayer-2026-12-24-dhuhr"), .remove)
        XCTAssertEqual(change("adhan-alert-2026-12-24-dhuhr"), .remove)
        XCTAssertEqual(change("reminder-2026-12-24-dhuhr"), .remove)
        XCTAssertEqual(change("prayer-2026-12-24-asr"), .keep(isSilent: true))
        XCTAssertEqual(change("reminder-2026-12-24-isha"), .keep(isSilent: false))
        XCTAssertEqual(change("end-2026-12-24-isha"), .remove, "that reminder is off")
        XCTAssertEqual(change("night-2026-12-24"), .remove, "the night alarm is off")
    }

    func testPrivateWordsMatchANewPlan() throws {
        let night = PlannedNightAlarm(id: "night-2026-12-24", fireDate: winter)
        let planned = try XCTUnwrap(NotificationPlan.nightAlarmNotifications([night], isPrivate: true).first)
        XCTAssertEqual(NotificationPlan.privateWords(id: night.id).title, planned.title)
        XCTAssertEqual(NotificationPlan.privateWords(id: night.id).body, planned.body)
        XCTAssertEqual(NotificationPlan.privateWords(id: "prayer-2026-12-24-asr").title, NotificationPlan.privateTitle)
    }

    func testSettingsSayWhyAlertsWait() {
        for source in [PlaceSource.device, .lastKnown] {
            XCTAssertEqual(
                PlaceStatusText.note(
                    source: source, hasPassedPlace: true, isAwaitingFix: false,
                    permissionRefused: false, isOnAnotherClock: true
                ),
                PlaceStatusText.movedNote
            )
        }
    }

    // MARK: - 4 and 5. A phone that refuses alarms

    /// A made up phone with room for a number of alarms, or that refuses certain ones.
    @MainActor
    private final class FakePhone {
        var alarms: [UUID] = []
        var ringing: Set<UUID> = []
        var room = Int.max
        var refused: Set<UUID> = []
        var added: [UUID] = []
        var cancelled: [UUID] = []

        struct Refusal: Error {}

        var book: AlarmBook {
            AlarmBook(
                entries: { self.alarms.map { AlarmBook.Entry(id: $0, isRinging: self.ringing.contains($0)) } },
                cancel: { id in
                    self.alarms.removeAll { $0 == id }
                    self.cancelled.append(id)
                },
                add: { id in
                    guard self.alarms.count < self.room, !self.refused.contains(id) else { throw Refusal() }
                    self.alarms.append(id)
                    self.added.append(id)
                }
            )
        }
    }

    private func prayerAlerts() -> [PlannedAdhanAlert] {
        ["2026-12-24", "2026-12-25"].enumerated().flatMap { day, key in
            Prayer.allCases.enumerated().map { index, prayer in
                PlannedAdhanAlert(
                    id: AdhanAlarmPlan.notificationID(dayKey: key, prayer: prayer), dayKey: key, prayer: prayer,
                    fireDate: winter.addingTimeInterval(Double(day * 24 + index * 3) * 3600), soundFile: "full.caf"
                )
            }
        }
    }

    private func wanted(_ alerts: [PlannedAdhanAlert]) throws -> [WantedAlarm] {
        try alerts.map { alert in
            WantedAlarm(
                id: try XCTUnwrap(AdhanAlarmPlan.alarmID(for: alert)),
                signature: AdhanAlarmPlan.signature(for: alert, isPrivate: false)
            )
        }
    }

    /// Nine alarms are set, today's Dhuhr is switched to the alarm and refused. No later prayer may
    /// get a banner on top of the alarm it still has.
    @MainActor
    func testARefusedAlarmNeverRingsTwice() async throws {
        let defaults = try makeDefaults()
        let phone = FakePhone()
        let alerts = prayerAlerts()
        let all = try wanted(alerts)
        let dhuhr = all[1]
        let first = await AlarmKeeper.sync(all.filter { $0 != dhuhr }, in: phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertEqual(first.count, 9)

        phone.refused = [dhuhr.id]
        phone.added = []
        let held = await AlarmKeeper.sync(all, in: phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertTrue(phone.added.isEmpty)
        XCTAssertTrue(phone.cancelled.isEmpty, "alarms that are right stay")

        let plan = AdhanAlarmPlan.keepingAlarms(
            in: AdhanAlarmPlanResult(alarms: alerts, notifications: [], resolutions: [:]),
            openingFile: "opening.caf",
            reason: .schedulingFailed,
            where: { alert in AdhanAlarmPlan.alarmID(for: alert).map(held.contains) ?? false }
        )
        XCTAssertEqual(plan.notifications.map(\.id), [alerts[1].id], "a banner only for the refused one")
        XCTAssertEqual(Set(plan.alarms.compactMap { AdhanAlarmPlan.alarmID(for: $0) }), Set(phone.alarms))
        XCTAssertEqual(plan.resolutions[.dhuhr] == nil, true, "Dhuhr still has an alarm the next day")
    }

    /// The phone has room for one night of seven: the next two nights come as notifications.
    @MainActor
    func testEveryNightOfTheNextTwoIsCovered() async throws {
        let nights = (0..<7).map { day in
            PlannedNightAlarm(id: "night-2026-12-2\(day)", fireDate: winter.addingTimeInterval(Double(day) * 86_400))
        }
        let ids = Dictionary(uniqueKeysWithValues: nights.map { ($0.id, UUID()) })
        func wantedNights() -> [WantedAlarm] {
            nights.map { WantedAlarm(id: ids[$0.id]!, signature: NightAlarmPlan.signature(for: $0, isPrivate: false)) }
        }
        let phone = FakePhone()
        phone.room = 1
        let held = await AlarmKeeper.sync(wantedNights(), in: phone.book, defaults: try makeDefaults(), signaturesKey: "n")
        let names = Set(nights.filter { held.contains(ids[$0.id]!) }.map(\.id))
        XCTAssertEqual(names, [nights[0].id])
        XCTAssertEqual(
            NightAlarmPlan.notifications(for: nights, held: names).map(\.id), [nights[1].id, nights[2].id]
        )
        XCTAssertEqual(NightAlarmPlan.notifications(for: nights, held: []).count, NightAlarmPlan.maxScheduled)
        XCTAssertTrue(NightAlarmPlan.notifications(for: nights, held: Set(nights.map(\.id))).isEmpty)
    }

    /// A refresh in the background that may not set alarms must not lose the ones that are right.
    @MainActor
    func testUnchangedAlarmsAreLeftAloneAndChangedOnesAreMadeAgain() async throws {
        let defaults = try makeDefaults()
        let phone = FakePhone()
        let all = Array(try wanted(prayerAlerts()).prefix(3))
        _ = await AlarmKeeper.sync(all, in: phone.book, defaults: defaults, signaturesKey: "s")
        phone.added = []

        phone.room = 0
        let again = await AlarmKeeper.sync(all, in: phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertEqual(again, Set(all.map(\.id)))
        XCTAssertTrue(phone.added.isEmpty && phone.cancelled.isEmpty)

        phone.room = Int.max
        let moved = [all[0], WantedAlarm(id: all[1].id, signature: "moved")]
        let after = await AlarmKeeper.sync(moved, in: phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertEqual(after, [all[0].id, all[1].id])
        XCTAssertEqual(phone.added, [all[1].id])
        XCTAssertEqual(Set(phone.cancelled), [all[1].id, all[2].id])
    }

    @MainActor
    func testARingingAlarmIsNeverCancelled() async throws {
        let defaults = try makeDefaults()
        let phone = FakePhone()
        let ringing = UUID()
        phone.alarms = [ringing]
        phone.ringing = [ringing]
        let held = await AlarmKeeper.sync([], in: phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertTrue(held.isEmpty)
        AlarmKeeper.clear(phone.book, defaults: defaults, signaturesKey: "s")
        XCTAssertEqual(phone.alarms, [ringing])
    }

    /// While no new plan can be made, a prayer moved from alarm to a tone keeps its alarm: cancelling
    /// it would leave that prayer with nothing. Only off and silent take it away.
    func testAWaitingAlarmGoesOnlyWhenItsPrayerIsOffOrSilent() throws {
        let settings = AdhanAlarmSettings(choices: [.fajr: .full, .dhuhr: .off, .asr: .silent, .maghrib: .opening, .isha: .tone])
        for alert in prayerAlerts() {
            let id = try XCTUnwrap(AdhanAlarmPlan.alarmID(for: alert))
            let isGone = alert.prayer == .dhuhr || alert.prayer == .asr
            XCTAssertEqual(AdhanAlarmPlan.keepsAlarm(id, settings: settings), !isGone, alert.id)
        }
    }

    // MARK: - 6. A backup that unpacks to too much

    private func restore(payload: Data) throws {
        let store = InMemoryKeyValueStore()
        store.setData(try BackupService.encode(BackupSnapshot(
            version: BackupService.currentVersion, createdAt: winter, keys: [], payload: payload
        )), forKey: BackupService.cloudKey)
        try BackupService(defaults: try makeDefaults(), store: store).restore()
    }

    func testAPayloadThatUnpacksToTooMuchIsUnreadable() throws {
        let huge = try (NSData(data: Data(count: BackupService.maxPlainBytes + 1))).compressed(using: .zlib) as Data
        XCTAssertLessThan(huge.count, BackupService.maxBytes / 10)
        XCTAssertThrowsError(try restore(payload: huge)) { XCTAssertEqual($0 as? BackupError, .unreadable) }
    }

    func testADamagedOrEmptyPayloadIsUnreadable() throws {
        let list = try PropertyListSerialization.data(
            fromPropertyList: ["settings.asrRule": "hanafi", "memorizeProgress": Data(repeating: 7, count: 5000)] as [String: Any],
            format: .binary, options: 0
        )
        let good = try (list as NSData).compressed(using: .zlib) as Data
        XCTAssertNoThrow(try restore(payload: good))
        for bad in [Data(good.prefix(good.count / 2)), Data()] {
            XCTAssertThrowsError(try restore(payload: bad)) { XCTAssertEqual($0 as? BackupError, .unreadable) }
        }
    }

    // MARK: - 7. New to Islam from a backup

    func testARestoredNewToIslamIsNotTakenForAChoice() throws {
        let defaults = try makeDefaults()
        let settings = AppSettings(defaults: defaults)
        settings.newToIslam = true
        XCTAssertFalse(settings.takeNewToIslamCameFromBackup(), "switched on by hand")
        settings.newToIslam = false

        defaults.set(true, forKey: AppSettings.Keys.newToIslam)
        settings.reload()
        XCTAssertTrue(settings.newToIslam)
        XCTAssertTrue(settings.takeNewToIslamCameFromBackup())
        XCTAssertFalse(settings.takeNewToIslamCameFromBackup(), "asked once")

        // The same value again changes nothing, so nothing is left for the next choice to trip on.
        settings.reload()
        XCTAssertFalse(settings.takeNewToIslamCameFromBackup())
    }

    // MARK: - A story's place without a count

    @MainActor
    func testAStoryPlaceFromBeforeTheCountGetsOne() throws {
        let defaults = try makeDefaults()
        let story = StoryCollectionKind.prophets.rawValue
        let key = StoriesRules.storyKey(collection: story, story: "a")
        defaults.set([key: 4], forKey: StoriesStore.furthestKey)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suiteNames[0], isDirectory: true)
        let store = StoriesStore(fetcher: nil, directory: folder, defaults: defaults, arguments: [])
        store.noteReached(section: 1, sectionCount: 6, collection: story, story: "a")
        XCTAssertEqual(store.progress(collection: story, story: "a", sectionCount: 6).furthestSection, 4)
        XCTAssertNil(
            store.progress(collection: story, story: "a", sectionCount: 13).furthestSection,
            "the story changed shape, so the old number is another section"
        )
    }
}
