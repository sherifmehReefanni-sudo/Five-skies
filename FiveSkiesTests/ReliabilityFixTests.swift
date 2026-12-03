import XCTest
@testable import FiveSkies

/// The reliability fixes of Dec 3, 2026: alerts planned as far ahead as the pending limit
/// allows (with daylight saving days), the saved place and the city search, the Hijri
/// adjustment in the calendar grid, owner mode, and the wider backup. Pure logic only.
final class ReliabilityFixTests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        for name in suiteNames {
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
        suiteNames = []
        super.tearDown()
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "ReliabilityFixTests-\(UUID().uuidString)"
        suiteNames.append(name)
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    private func zone(_ identifier: String) throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: identifier))
    }

    private func calendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try zone(identifier)
        return calendar
    }

    private func date(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func preferences(
        off: Set<Prayer> = [],
        reminder: Int = 0,
        endReminder: Int = 0,
        nightAlarm: Bool = false
    ) -> AlertPreferences {
        var modes: [Prayer: AlertMode] = [:]
        for prayer in Prayer.allCases {
            modes[prayer] = off.contains(prayer) ? .off : .sound
        }
        var result = AlertPreferences(modes: modes, reminderMinutesBefore: reminder)
        result.endReminderMinutes = endReminder
        result.nightAlarm.isEnabled = nightAlarm
        return result
    }

    // MARK: - How many days fit

    func testAlertsPerDayCountsPrayersAndBothReminders() {
        let count = Prayer.allCases.count
        XCTAssertEqual(NotificationHorizon.alertsPerDay(preferences()), count)
        XCTAssertEqual(NotificationHorizon.alertsPerDay(preferences(reminder: 10)), count * 2)
        XCTAssertEqual(NotificationHorizon.alertsPerDay(preferences(reminder: 10, endReminder: 15)), count * 3)
        XCTAssertEqual(NotificationHorizon.alertsPerDay(preferences(off: Set(Prayer.allCases))), 0)
    }

    func testSlotsAreBudgetedBetweenTheUsers() {
        let limit = NotificationPlan.pendingLimit
        let plain = preferences()
        let withAlarm = preferences(nightAlarm: true)
        XCTAssertEqual(NotificationHorizon.planLimit(), limit - NotificationHorizon.otherPendingSlots)
        XCTAssertEqual(NotificationHorizon.prayerSlots(plain), limit - NotificationHorizon.otherPendingSlots)
        XCTAssertEqual(
            NotificationHorizon.prayerSlots(withAlarm),
            limit - NotificationHorizon.otherPendingSlots - NightAlarmPlan.maxScheduled
        )
    }

    func testDayCountFollowsTheSettingsAndIsNotFixed() {
        let plain = preferences()
        let heavy = preferences(reminder: 10, endReminder: 15, nightAlarm: true)
        let perDayPlain = NotificationHorizon.alertsPerDay(plain)
        let perDayHeavy = NotificationHorizon.alertsPerDay(heavy)

        XCTAssertEqual(NotificationHorizon.fullDays(plain), NotificationHorizon.prayerSlots(plain) / perDayPlain)
        XCTAssertEqual(NotificationHorizon.fullDays(heavy), NotificationHorizon.prayerSlots(heavy) / perDayHeavy)
        XCTAssertGreaterThan(NotificationHorizon.fullDays(plain), NotificationHorizon.fullDays(heavy))
        // Even with every reminder and the night alarm on, more than the old two days fit.
        XCTAssertGreaterThanOrEqual(NotificationHorizon.fullDays(heavy), 3)
        // Enough days are computed to fill every slot, with one to spare for the part of today that is over.
        XCTAssertGreaterThanOrEqual(NotificationHorizon.dayCount(plain) * perDayPlain, NotificationHorizon.prayerSlots(plain) + perDayPlain)
        XCTAssertEqual(NotificationHorizon.dayCount(preferences(off: Set(Prayer.allCases))), 0)
        XCTAssertEqual(NotificationHorizon.dayCount(plain, limit: 1), 0)
    }

    func testDatesAreOnePerDayAcrossSpringForward() throws {
        // Clocks in New York go forward on March 8, 2026.
        let newYork = try calendar("America/New_York")
        let now = try date(newYork, 2026, 3, 6, 23, 30)
        let dates = NotificationHorizon.dates(from: now, count: 6, calendar: newYork)
        XCTAssertEqual(
            dates.map { NotificationPlan.dayKey(for: $0, calendar: newYork) },
            ["2026-03-06", "2026-03-07", "2026-03-08", "2026-03-09", "2026-03-10", "2026-03-11"]
        )
    }

    func testDatesAreOnePerDayAcrossFallBack() throws {
        // Clocks in New York go back on November 1, 2026.
        let newYork = try calendar("America/New_York")
        let now = try date(newYork, 2026, 10, 30, 0, 30)
        let dates = NotificationHorizon.dates(from: now, count: 5, calendar: newYork)
        XCTAssertEqual(
            dates.map { NotificationPlan.dayKey(for: $0, calendar: newYork) },
            ["2026-10-30", "2026-10-31", "2026-11-01", "2026-11-02", "2026-11-03"]
        )
        XCTAssertTrue(NotificationHorizon.dates(from: now, count: 0, calendar: newYork).isEmpty)
    }

    // MARK: - The plan a phone would hold

    private func newYorkPlace() throws -> Place {
        Place(
            coordinate: Coordinate(latitude: 40.71, longitude: -74.01),
            timeZone: try zone("America/New_York"),
            isFallback: false
        )
    }

    func testPlanReachesDayFourAndBeyondAcrossSpringForward() throws {
        let place = try newYorkPlace()
        let service = PrayerTimesService(timeZone: place.timeZone)
        let now = try date(place.calendar, 2026, 3, 6, 12)
        let plan = NotificationScheduler.prayerPlan(service: service, place: place, preferences: preferences(), now: now)
        let ids = Set(plan.map { $0.id })

        XCTAssertLessThanOrEqual(plan.count, NotificationHorizon.planLimit())
        XCTAssertEqual(plan.count, NotificationHorizon.planLimit(), "every slot is used")
        XCTAssertEqual(ids.count, plan.count, "no id twice")
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > now })
        XCTAssertEqual(plan.map { $0.fireDate }, plan.map { $0.fireDate }.sorted(), "nearest first")
        // Day 4 after today, with the clock change on the way, and a week on.
        for day in ["2026-03-07", "2026-03-08", "2026-03-09", "2026-03-10", "2026-03-13"] {
            for prayer in Prayer.allCases {
                XCTAssertTrue(ids.contains("prayer-\(day)-\(prayer.rawValue)"), "\(day) \(prayer.rawValue)")
            }
        }
    }

    func testPlanAcrossFallBackHasEveryPrayerOnceADay() throws {
        let place = try newYorkPlace()
        let service = PrayerTimesService(timeZone: place.timeZone)
        let now = try date(place.calendar, 2026, 10, 30, 12)
        let plan = NotificationScheduler.prayerPlan(service: service, place: place, preferences: preferences(), now: now)
        let ids = plan.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count)
        for day in ["2026-10-31", "2026-11-01", "2026-11-02", "2026-11-03"] {
            XCTAssertEqual(ids.filter { $0.hasPrefix("prayer-\(day)-") }.count, Prayer.allCases.count, day)
        }
        // On the day the clocks go back, Dhuhr still comes at local midday, not an hour off.
        let dhuhr = try XCTUnwrap(plan.first { $0.id == "prayer-2026-11-01-dhuhr" })
        let hour = place.calendar.component(.hour, from: dhuhr.fireDate)
        XCTAssertTrue((11...12).contains(hour), "hour \(hour)")
    }

    func testPlanWithEveryReminderStillCoversDayThreeAndStaysInsideTheLimit() throws {
        let place = try newYorkPlace()
        let service = PrayerTimesService(timeZone: place.timeZone)
        let now = try date(place.calendar, 2026, 12, 3, 12)
        let heavy = preferences(reminder: 10, endReminder: 15, nightAlarm: true)
        let plan = NotificationScheduler.prayerPlan(service: service, place: place, preferences: heavy, now: now)
        let ids = Set(plan.map { $0.id })
        XCTAssertLessThanOrEqual(plan.count, NotificationHorizon.planLimit())
        XCTAssertEqual(ids.count, plan.count)
        for prayer in Prayer.allCases {
            XCTAssertTrue(ids.contains("prayer-2026-12-06-\(prayer.rawValue)"), prayer.rawValue)
        }
    }

    func testHorizonGivesNoDaysWhenEveryAlertIsOff() throws {
        let place = try newYorkPlace()
        let service = PrayerTimesService(timeZone: place.timeZone)
        let now = try date(place.calendar, 2026, 12, 3, 12)
        let planned = NotificationScheduler.horizon(
            service: service,
            place: place,
            preferences: preferences(off: Set(Prayer.allCases)),
            now: now
        )
        XCTAssertTrue(planned.days.isEmpty)
        XCTAssertTrue(planned.schedules.isEmpty)
    }

    // MARK: - Background refresh stays inert until declared

    func testBackgroundRefreshNeedsBothInfoPlistEntries() {
        let identifier = NotificationBackgroundRefresh.taskIdentifier
        XCTAssertFalse(NotificationBackgroundRefresh.isDeclared(info: nil))
        XCTAssertFalse(NotificationBackgroundRefresh.isDeclared(info: ["UIBackgroundModes": ["audio"]]))
        XCTAssertFalse(NotificationBackgroundRefresh.isDeclared(info: ["UIBackgroundModes": ["audio", "fetch"]]))
        XCTAssertFalse(NotificationBackgroundRefresh.isDeclared(info: [
            "UIBackgroundModes": ["audio"],
            "BGTaskSchedulerPermittedIdentifiers": [identifier]
        ]))
        XCTAssertTrue(NotificationBackgroundRefresh.isDeclared(info: [
            "UIBackgroundModes": ["audio", "fetch"],
            "BGTaskSchedulerPermittedIdentifiers": [identifier]
        ]))
    }

    func testDisabledSchedulerDoesNothing() {
        let scheduler = NotificationScheduler(isEnabled: false)
        var asked = 0
        scheduler.refreshSource = {
            asked += 1
            return nil
        }
        scheduler.refreshNow()
        XCTAssertEqual(asked, 0)
        XCTAssertFalse(scheduler.hasContext)
    }

    // MARK: - Which place alerts are planned for

    func testNotificationPlaceWaitsForTheFirstFix() throws {
        let home = try newYorkPlace()
        XCTAssertEqual(NotificationPlaceRule.place(known: home, isAwaitingFix: false), home)
        XCTAssertEqual(NotificationPlaceRule.place(known: home, isAwaitingFix: true), home)
        XCTAssertNil(NotificationPlaceRule.place(known: nil, isAwaitingFix: true))
        XCTAssertEqual(NotificationPlaceRule.place(known: nil, isAwaitingFix: false), Place.makkahFallback)
    }

    // MARK: - Saved place

    func testSavedPlaceIsRoundedToTwoDecimals() {
        let place = SavedPlace(latitude: 40.29876, longitude: -74.05123, timeZoneIdentifier: "America/New_York")
        XCTAssertEqual(place.latitude, 40.3, accuracy: 1e-9)
        XCTAssertEqual(place.longitude, -74.05, accuracy: 1e-9)
        XCTAssertTrue(place.isValid)
        XCTAssertEqual(place.timeZone().identifier, "America/New_York")
        XCTAssertNil(place.cityName)
        XCTAssertFalse(SavedPlace(latitude: 95, longitude: 0, timeZoneIdentifier: "UTC").isValid)
    }

    func testUnknownTimeZoneFallsBack() throws {
        let utc = try zone("UTC")
        let place = SavedPlace(latitude: 1, longitude: 2, timeZoneIdentifier: "Not/AZone")
        XCTAssertEqual(place.timeZone(fallback: utc), utc)
    }

    func testStoreKeepsLastKnownAndChosenCityApart() throws {
        let defaults = try makeDefaults()
        let store = SavedPlaceStore(defaults: defaults)
        XCTAssertNil(store.lastKnown())
        XCTAssertNil(store.chosenCity())

        store.saveLastKnown(Coordinate(latitude: 40.29876, longitude: -74.05123), timeZone: try zone("America/New_York"))
        let saved = try XCTUnwrap(store.lastKnown())
        XCTAssertEqual(saved.coordinate, Coordinate(latitude: 40.3, longitude: -74.05))
        XCTAssertEqual(saved.timeZoneIdentifier, "America/New_York")
        XCTAssertNil(store.chosenCity())

        let city = CityRecord(name: "Edison", countryCode: "US", latitude: 40.5187, longitude: -74.4121)
        store.setChosenCity(city, timeZone: try zone("America/New_York"))
        let chosen = try XCTUnwrap(store.chosenCity())
        XCTAssertEqual(chosen.cityName, "Edison, US")
        XCTAssertEqual(chosen.coordinate, Coordinate(latitude: 40.52, longitude: -74.41))
        XCTAssertNotNil(store.lastKnown(), "the last known place is kept for going back")

        store.clearChosenCity()
        XCTAssertNil(store.chosenCity())
        XCTAssertNotNil(store.lastKnown())
    }

    func testStoreIgnoresPlacesThatAreNotOnEarth() throws {
        let store = SavedPlaceStore(defaults: try makeDefaults())
        store.saveLastKnown(Coordinate(latitude: 120, longitude: 0))
        XCTAssertNil(store.lastKnown())
    }

    func testSavedPlacesAreNotInTheBackup() {
        XCTAssertFalse(BackupService.isIncluded(SavedPlaceStore.lastKnownKey))
        XCTAssertFalse(BackupService.isIncluded(SavedPlaceStore.chosenCityKey))
    }

    func testResolverOrder() {
        let city = SavedPlace(latitude: 1, longitude: 1, timeZoneIdentifier: "UTC", cityName: "A, AA")
        let last = SavedPlace(latitude: 2, longitude: 2, timeZoneIdentifier: "UTC")
        let fix = Coordinate(latitude: 3, longitude: 3)

        var resolved = PlaceResolver.resolve(chosenCity: city, deviceFix: fix, lastKnown: last)
        XCTAssertEqual(resolved.source, .chosenCity)
        XCTAssertEqual(resolved.coordinate, city.coordinate)

        resolved = PlaceResolver.resolve(chosenCity: nil, deviceFix: fix, lastKnown: last)
        XCTAssertEqual(resolved.source, .device)
        XCTAssertEqual(resolved.coordinate, fix)

        resolved = PlaceResolver.resolve(chosenCity: nil, deviceFix: nil, lastKnown: last)
        XCTAssertEqual(resolved.source, .lastKnown)
        XCTAssertEqual(resolved.coordinate, last.coordinate)

        resolved = PlaceResolver.resolve(chosenCity: nil, deviceFix: nil, lastKnown: nil)
        XCTAssertEqual(resolved.source, .unknown)
        XCTAssertNil(resolved.coordinate)
    }

    func testProviderReadsNoSavedPlaceInTheTestHost() {
        // The unit test host never reads the store, so tests cannot depend on an earlier run.
        let provider = LocationProvider()
        XCTAssertNil(provider.coordinate)
        XCTAssertEqual(provider.source, .unknown)
        XCTAssertNil(provider.knownPlace)
        XCTAssertFalse(provider.usesChosenCity)
        XCTAssertEqual(LocationPillText.current, LocationPillText.currentLocation)
    }

    // MARK: - Place words

    func testPlaceWordsSayMakkahOnlyWhenNothingIsKnown() {
        XCTAssertEqual(
            PlaceStatusText.value(source: .unknown, cityName: nil, hasPassedPlace: false, isAwaitingFix: false),
            PlaceStatusText.makkahDefault
        )
        XCTAssertEqual(
            PlaceStatusText.note(source: .unknown, hasPassedPlace: false, isAwaitingFix: false, permissionRefused: true),
            PlaceStatusText.makkahNote
        )
        XCTAssertEqual(
            PlaceStatusText.value(source: .unknown, cityName: nil, hasPassedPlace: false, isAwaitingFix: true),
            PlaceStatusText.finding
        )
        XCTAssertNil(PlaceStatusText.note(source: .unknown, hasPassedPlace: false, isAwaitingFix: true, permissionRefused: false))
        XCTAssertEqual(
            PlaceStatusText.value(source: .unknown, cityName: nil, hasPassedPlace: true, isAwaitingFix: false),
            PlaceStatusText.yourLocation
        )
        XCTAssertEqual(
            PlaceStatusText.value(source: .chosenCity, cityName: "Edison, US", hasPassedPlace: true, isAwaitingFix: false),
            "Edison, US"
        )
        XCTAssertEqual(
            PlaceStatusText.value(source: .lastKnown, cityName: nil, hasPassedPlace: false, isAwaitingFix: false),
            PlaceStatusText.lastKnown
        )
        XCTAssertEqual(
            PlaceStatusText.note(source: .lastKnown, hasPassedPlace: false, isAwaitingFix: false, permissionRefused: true),
            PlaceStatusText.lastKnownNote
        )
        XCTAssertNil(PlaceStatusText.note(source: .lastKnown, hasPassedPlace: false, isAwaitingFix: false, permissionRefused: false))
        XCTAssertNil(PlaceStatusText.note(source: .device, hasPassedPlace: false, isAwaitingFix: false, permissionRefused: false))
    }

    func testCityDetailLine() {
        let city = CityRecord(name: "Edison", countryCode: "US", latitude: 40.5187, longitude: -74.4121)
        XCTAssertEqual(PlaceStatusText.detail(for: city), "US \u{00B7} 40.5, -74.4")
        let bare = CityRecord(name: "Somewhere", countryCode: "", latitude: 1.04, longitude: 2.06)
        XCTAssertEqual(PlaceStatusText.detail(for: bare), "1.0, 2.1")
    }

    func testChosenCityWinsForSettingsPlace() {
        let home = Coordinate(latitude: 40.29, longitude: -74.05)
        let city = Coordinate(latitude: 51.51, longitude: -0.13)
        let passed = Place.device(home)
        XCTAssertEqual(SettingsPlace.resolve(passed: passed, coordinate: city, prefersCoordinate: true), Place.device(city))
        XCTAssertEqual(SettingsPlace.resolve(passed: passed, coordinate: city), passed)
        XCTAssertEqual(SettingsPlace.resolve(passed: passed, coordinate: nil, prefersCoordinate: true), passed)
    }

    // MARK: - City search

    private let cities = """
    Edison\tUS\t40.5187\t-74.4121
    New Edinburgh\tCA\t45.4400\t-75.6800
    Edinburgh\tGB\t55.9521\t-3.1965
    Edinburgh\tUS\t26.3017\t-98.1633
    Eden\tUS\t36.4885\t-79.7667
    Paris\tFR\t48.8534\t2.3488
    Paris\tUS\t33.6609\t-95.5555
    Sao Paulo\tBR\t-23.5475\t-46.6361
    """

    func testSearchPutsNamesThatStartWithTheQueryFirst() {
        let index = CityIndex.parse(cities)
        let found = index.search("edi")
        XCTAssertEqual(found.map(\.displayName), ["Edison, US", "Edinburgh, GB", "Edinburgh, US", "New Edinburgh, CA"])
    }

    func testSearchIgnoresCaseSpacesAndEmptyText() {
        let index = CityIndex.parse(cities)
        XCTAssertEqual(index.search("  PARIS ").map(\.countryCode), ["FR", "US"])
        XCTAssertTrue(index.search("").isEmpty)
        XCTAssertTrue(index.search("   ").isEmpty)
        XCTAssertTrue(index.search("zzz").isEmpty)
        XCTAssertEqual(index.search("sao").map(\.name), ["Sao Paulo"])
    }

    func testSearchNarrowsByCountryAfterAComma() {
        let index = CityIndex.parse(cities)
        XCTAssertEqual(index.search("paris, us").map(\.displayName), ["Paris, US"])
        XCTAssertEqual(index.search("edinburgh,gb").map(\.displayName), ["Edinburgh, GB"])
    }

    func testSearchRespectsTheLimit() {
        let index = CityIndex.parse(cities)
        XCTAssertEqual(index.search("e", limit: 2).count, 2)
        XCTAssertTrue(index.search("e", limit: 0).isEmpty)
    }

    func testProviderSearchUsesTheGivenList() async {
        let text = cities
        let provider = PlaceNameProvider(loadIndex: { CityIndex.parse(text) })
        let found = await provider.search("eden")
        XCTAssertEqual(found.map(\.displayName), ["Eden, US"])
        let hasList = await provider.hasCityList()
        XCTAssertTrue(hasList)

        let empty = PlaceNameProvider(loadIndex: { nil })
        let none = await empty.search("eden")
        XCTAssertTrue(none.isEmpty)
        let hasNone = await empty.hasCityList()
        XCTAssertFalse(hasNone)
    }

    // MARK: - Hijri adjustment in the calendar grid

    func testHijriGridFollowsTheAdjustment() throws {
        let utc = try zone("UTC")
        let locale = Locale(identifier: "en_US")
        let plain = HijriCalendarMath(timeZone: utc, locale: locale, hijriAdjustment: 0)
        let later = HijriCalendarMath(timeZone: utc, locale: locale, hijriAdjustment: 1)
        let earlier = HijriCalendarMath(timeZone: utc, locale: locale, hijriAdjustment: -1)
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let next = try XCTUnwrap(plain.gregorian.date(byAdding: .day, value: 1, to: day))
        let previous = try XCTUnwrap(plain.gregorian.date(byAdding: .day, value: -1, to: day))

        XCTAssertEqual(later.hijriComponents(for: day), plain.hijriComponents(for: next))
        XCTAssertEqual(earlier.hijriComponents(for: day), plain.hijriComponents(for: previous))
        XCTAssertEqual(later.adjusted(day), next)

        let start = plain.monthStart(containing: day)
        let plainDays = plain.slots(forMonthStarting: start).compactMap(\.cell)
        let laterDays = later.slots(forMonthStarting: start).compactMap(\.cell)
        XCTAssertEqual(plainDays.count, laterDays.count)
        XCTAssertEqual(plainDays.map(\.gregorianDay), laterDays.map(\.gregorianDay))
        // Each cell shows the Hijri day the plain calendar gives for the next day.
        XCTAssertEqual(Array(laterDays.dropLast().map(\.hijriDay)), Array(plainDays.dropFirst().map(\.hijriDay)))
    }

    func testHijriGridMatchesTheDayViewRule() throws {
        let utc = try zone("UTC")
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        for adjustment in AppSettings.hijriAdjustmentRange {
            let math = HijriCalendarMath(timeZone: utc, locale: Locale(identifier: "en_US"), hijriAdjustment: adjustment)
            let rules = DayCardRules(timeZone: utc, hijriAdjustment: adjustment)
            let parts = math.hijriComponents(for: day)
            let expected = try XCTUnwrap(rules.hijriDay(for: day))
            XCTAssertEqual(parts.year, expected.year)
            XCTAssertEqual(parts.month, expected.month)
            XCTAssertEqual(parts.day, expected.day)
        }
    }

    func testHijriAdjustmentIsClampedAndReadFromSettings() throws {
        let utc = try zone("UTC")
        XCTAssertEqual(HijriCalendarMath(timeZone: utc, hijriAdjustment: 9).hijriAdjustment, AppSettings.hijriAdjustmentRange.upperBound)
        XCTAssertEqual(HijriCalendarMath(timeZone: utc, hijriAdjustment: -9).hijriAdjustment, AppSettings.hijriAdjustmentRange.lowerBound)

        let defaults = try makeDefaults()
        XCTAssertEqual(HijriCalendarMath.storedAdjustment(defaults: defaults), 0)
        defaults.set(-1, forKey: AppSettings.Keys.hijriAdjustment)
        XCTAssertEqual(HijriCalendarMath.storedAdjustment(defaults: defaults), -1)
    }

    // MARK: - Owner mode

    func testOwnerModeByBuildKind() {
        // Run from Xcode.
        XCTAssertTrue(OwnerMode.resolve(isDebugBuild: true, receiptName: nil, arguments: []))
        // TestFlight.
        XCTAssertTrue(OwnerMode.resolve(isDebugBuild: false, receiptName: "sandboxReceipt", arguments: []))
        // App Store.
        XCTAssertFalse(OwnerMode.resolve(isDebugBuild: false, receiptName: "receipt", arguments: []))
        XCTAssertFalse(OwnerMode.resolve(isDebugBuild: false, receiptName: nil, arguments: []))
        XCTAssertFalse(OwnerMode.resolve(isDebugBuild: false, receiptName: "receipt", arguments: ["-FSSkin", "iznik"]))
    }

    func testOwnerModeByLaunchArgument() {
        XCTAssertTrue(OwnerMode.resolve(isDebugBuild: false, receiptName: "receipt", arguments: ["-FSOwnerMode"]))
        XCTAssertTrue(OwnerMode.resolve(isDebugBuild: false, receiptName: "receipt", arguments: ["-FSShowDrafts"]))
        XCTAssertTrue(OwnerMode.resolve(isDebugBuild: false, receiptName: "receipt", arguments: ["-FSFixedPhase", "isha"]))
        XCTAssertEqual(OwnerMode.sandboxReceiptName, "sandboxReceipt")
    }

    // MARK: - Backup, version 2

    func testVersionTwoKeysMatchTheStoresThatOwnThem() {
        XCTAssertEqual(BackupService.currentVersion, 3)
        XCTAssertTrue(BackupService.version2Keys.contains(HadithStore.bookmarksKey))
        XCTAssertTrue(BackupService.version2Keys.contains(TranslationStore.selectedIDKey))
        XCTAssertTrue(BackupService.version2Keys.contains(TranslationStore.transliterationOnKey))
        XCTAssertTrue(BackupService.version2Keys.contains(HifzRepeat.storageKey))
        XCTAssertTrue(BackupService.version2Keys.contains(HifzSessionLength.storageKey))
        XCTAssertTrue(BackupService.version2Keys.contains("listen.playModes"))
        XCTAssertTrue(BackupService.version2Keys.contains("stories.progress"))
        XCTAssertTrue(BackupService.version2Keys.contains("stories.read"))
        XCTAssertTrue(BackupService.version2Keys.contains("narration.voiceIdentifier"))
        XCTAssertTrue(BackupService.isIncluded("readingPlan.kind"))
    }

    func testVersionTwoKeysAreNotPartOfVersionOne() {
        for key in BackupService.version2Keys {
            XCTAssertTrue(BackupService.isIncluded(key, version: 2), key)
            XCTAssertFalse(BackupService.isIncluded(key, version: 1), key)
        }
        XCTAssertTrue(BackupService.isIncluded("prayedByDay", version: 1))
        XCTAssertFalse(BackupService.isIncluded("stories.showDrafts"))
        XCTAssertFalse(BackupService.isIncluded("stories.etag"))
        XCTAssertFalse(BackupService.isIncluded("listen.resume"))
    }

    func testVersionTwoRoundTrip() throws {
        let source = try makeDefaults()
        let target = try makeDefaults()
        source.set(Data([1]), forKey: "hadith.bookmarks")
        source.set(true, forKey: "transliterationOn")
        source.set(Data([2, 3]), forKey: "listen.playModes")
        source.set(5, forKey: "hifz.repeatCount")
        source.set("ayahs5", forKey: "hifz.sessionLength")
        source.set(Data([4]), forKey: "stories.progress")
        source.set(["adam"], forKey: "stories.read")
        source.set("voice.id", forKey: "narration.voiceIdentifier")
        source.set("days30", forKey: "readingPlan.kind")
        source.set(true, forKey: "stories.showDrafts")

        let store = InMemoryKeyValueStore()
        try BackupService(defaults: source, store: store).backUp()
        let restored = try BackupService(defaults: target, store: store).restore()
        XCTAssertGreaterThanOrEqual(restored, 9)

        XCTAssertEqual(target.data(forKey: "hadith.bookmarks"), Data([1]))
        XCTAssertEqual(target.object(forKey: "transliterationOn") as? Bool, true)
        XCTAssertEqual(target.data(forKey: "listen.playModes"), Data([2, 3]))
        XCTAssertEqual(target.object(forKey: "hifz.repeatCount") as? Int, 5)
        XCTAssertEqual(target.string(forKey: "hifz.sessionLength"), "ayahs5")
        XCTAssertEqual(target.data(forKey: "stories.progress"), Data([4]))
        XCTAssertEqual(target.stringArray(forKey: "stories.read"), ["adam"])
        XCTAssertEqual(target.string(forKey: "narration.voiceIdentifier"), "voice.id")
        XCTAssertEqual(target.string(forKey: "readingPlan.kind"), "days30")
        XCTAssertNil(target.object(forKey: "stories.showDrafts"), "the owner's switch is never backed up")
    }

    func testVersionOneBackupStillRestores() throws {
        let store = InMemoryKeyValueStore()
        let payload = try PropertyListSerialization.data(
            fromPropertyList: [
                "settings.asrRule": "hanafi",
                "prayedByDay": Data([1, 2]),
                // Not in the version 1 list, so an old backup can never write it.
                "transliterationOn": true
            ] as [String: Any],
            format: .binary,
            options: 0
        )
        let snapshot = BackupSnapshot(
            version: 1,
            createdAt: Date(timeIntervalSince1970: 1_795_000_000),
            keys: ["prayedByDay", "settings.asrRule", "transliterationOn"],
            payload: payload
        )
        store.setData(try BackupService.encode(snapshot), forKey: BackupService.cloudKey)

        let target = try makeDefaults()
        XCTAssertEqual(try BackupService(defaults: target, store: store).restore(), 2)
        XCTAssertEqual(target.string(forKey: "settings.asrRule"), "hanafi")
        XCTAssertEqual(target.data(forKey: "prayedByDay"), Data([1, 2]))
        XCTAssertNil(target.object(forKey: "transliterationOn"))
    }

    func testBackupFromANewerVersionIsRefused() throws {
        let store = InMemoryKeyValueStore()
        let payload = try PropertyListSerialization.data(fromPropertyList: [String: Any](), format: .binary, options: 0)
        let snapshot = BackupSnapshot(
            version: BackupService.currentVersion + 1,
            createdAt: Date(timeIntervalSince1970: 1_795_000_000),
            keys: [],
            payload: payload
        )
        store.setData(try BackupService.encode(snapshot), forKey: BackupService.cloudKey)
        XCTAssertThrowsError(try BackupService(defaults: try makeDefaults(), store: store).restore()) { error in
            XCTAssertEqual(error as? BackupError, .newerVersion)
        }
    }
}
