import XCTest
@testable import FiveSkies

/// A chosen city carries its own time zone, and the high latitude settings are stored where
/// the app and the widgets both read them.
final class PlaceZoneTests: XCTestCase {
    private func makeDefaults() throws -> UserDefaults {
        let name = "PlaceZoneTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func zone(_ identifier: String) throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: identifier))
    }

    private let london = CityRecord(
        name: "London",
        countryCode: "GB",
        latitude: 51.5085,
        longitude: -0.1257,
        timeZoneIdentifier: "Europe/London"
    )

    // MARK: - City list

    func testCityListReadsTheTimeZoneColumn() {
        let text = "London\tGB\t51.5085\t-0.1257\tEurope/London\nOld Row\tXX\t10.0\t20.0\nNo Zone\tXX\t11.0\t21.0\t\nBad Zone\tXX\t12.0\t22.0\textra\n"
        let index = CityIndex.parse(text)
        XCTAssertEqual(index.cities.map { $0.name }, ["Old Row", "No Zone", "London"])
        XCTAssertEqual(index.cities.map { $0.timeZoneIdentifier }, [nil, nil, "Europe/London"])
        XCTAssertEqual(index.cities.last?.timeZone?.identifier, "Europe/London")
        XCTAssertNil(CityRecord(name: "A", countryCode: "AA", latitude: 1, longitude: 2).timeZone)
        XCTAssertNil(CityRecord(name: "A", countryCode: "AA", latitude: 1, longitude: 2, timeZoneIdentifier: "Not/AZone").timeZone)
    }

    func testNearestCityGivesItsTimeZone() async {
        let list = CityIndex(cities: [london])
        let provider = PlaceNameProvider(loadIndex: { list })
        let near = await provider.timeZoneIdentifier(near: Coordinate(latitude: 51.51, longitude: -0.13))
        XCTAssertEqual(near, "Europe/London")
        let far = await provider.timeZoneIdentifier(near: Coordinate(latitude: 40.52, longitude: -74.41))
        XCTAssertNil(far)
        let empty = PlaceNameProvider(loadIndex: { nil })
        let none = await empty.timeZoneIdentifier(near: Coordinate(latitude: 51.51, longitude: -0.13))
        XCTAssertNil(none)
    }

    // MARK: - Saved place

    func testAChosenCityKeepsItsOwnTimeZoneWhateverThePhoneZoneIs() throws {
        let store = SavedPlaceStore(defaults: try makeDefaults())
        store.setChosenCity(london, timeZone: try zone("America/New_York"))
        let saved = try XCTUnwrap(store.chosenCity())
        XCTAssertEqual(saved.timeZoneIdentifier, "Europe/London")
        XCTAssertEqual(saved.ownTimeZone?.identifier, "Europe/London")
        XCTAssertEqual(store.displayTimeZone(deviceZone: try zone("America/New_York")).identifier, "Europe/London")
        XCTAssertFalse(PlaceResolver.usesDeviceZoneForCity(chosenCity: saved))

        let place = try XCTUnwrap(PlaceResolver.place(
            chosenCity: saved,
            deviceFix: Coordinate(latitude: 40.52, longitude: -74.41),
            lastKnown: nil,
            deviceZone: try zone("America/New_York")
        ))
        XCTAssertEqual(place.timeZone.identifier, "Europe/London")
        XCTAssertEqual(place.coordinate, saved.coordinate)
        XCTAssertFalse(place.isFallback)
    }

    func testACityWithoutAZoneUsesThePhoneZoneUntilOneIsFound() throws {
        let store = SavedPlaceStore(defaults: try makeDefaults())
        let newYork = try zone("America/New_York")
        let bare = CityRecord(name: "London", countryCode: "GB", latitude: 51.5085, longitude: -0.1257)
        store.setChosenCity(bare, timeZone: newYork)
        let saved = try XCTUnwrap(store.chosenCity())
        XCTAssertNil(saved.ownTimeZone)
        XCTAssertTrue(PlaceResolver.usesDeviceZoneForCity(chosenCity: saved))
        XCTAssertEqual(store.displayTimeZone(deviceZone: newYork), newYork)
        let before = try XCTUnwrap(PlaceResolver.place(chosenCity: saved, deviceFix: nil, lastKnown: nil, deviceZone: newYork))
        XCTAssertEqual(before.timeZone, newYork)

        XCTAssertFalse(store.setChosenCityTimeZone("Not/AZone"))
        XCTAssertTrue(store.setChosenCityTimeZone("Europe/London"))
        let found = try XCTUnwrap(store.chosenCity())
        XCTAssertEqual(found.ownTimeZone?.identifier, "Europe/London")
        XCTAssertEqual(found.cityName, "London, GB")
        XCTAssertEqual(found.coordinate, saved.coordinate)
        // A known zone is never replaced by a later lookup.
        XCTAssertFalse(store.setChosenCityTimeZone("Europe/Paris"))
        XCTAssertEqual(store.chosenCity()?.timeZoneIdentifier, "Europe/London")
    }

    func testAPlaceSavedBeforeTimeZonesExistedStillLoads() throws {
        let defaults = try makeDefaults()
        let old = "{\"latitude\":51.51,\"longitude\":-0.13,\"timeZoneIdentifier\":\"America/New_York\",\"cityName\":\"London, GB\"}"
        defaults.set(try XCTUnwrap(old.data(using: .utf8)), forKey: SavedPlaceStore.chosenCityKey)
        let saved = try XCTUnwrap(SavedPlaceStore(defaults: defaults).chosenCity())
        XCTAssertNil(saved.hasOwnTimeZone)
        XCTAssertNil(saved.ownTimeZone)
        XCTAssertTrue(PlaceResolver.usesDeviceZoneForCity(chosenCity: saved))
        XCTAssertFalse(PlaceResolver.usesDeviceZoneForCity(chosenCity: nil))
    }

    func testOtherSourcesKeepTheirZones() throws {
        let tokyo = try zone("Asia/Tokyo")
        let newYork = try zone("America/New_York")
        let last = SavedPlace(latitude: 35.68, longitude: 139.69, timeZoneIdentifier: tokyo.identifier)
        let fix = Coordinate(latitude: 40.52, longitude: -74.41)
        XCTAssertEqual(PlaceResolver.place(chosenCity: nil, deviceFix: fix, lastKnown: last, deviceZone: newYork)?.timeZone, newYork)
        XCTAssertEqual(PlaceResolver.place(chosenCity: nil, deviceFix: nil, lastKnown: last, deviceZone: newYork)?.timeZone, tokyo)
        XCTAssertNil(PlaceResolver.place(chosenCity: nil, deviceFix: nil, lastKnown: nil, deviceZone: newYork))
    }

    /// London chosen on a phone in New Jersey: the times are London's, on London's clock.
    func testLondonTimesAreOnLondonsClock() throws {
        let store = SavedPlaceStore(defaults: try makeDefaults())
        let newYork = try zone("America/New_York")
        store.setChosenCity(london, timeZone: newYork)
        let place = try XCTUnwrap(PlaceResolver.place(chosenCity: store.chosenCity(), deviceFix: nil, lastKnown: nil, deviceZone: newYork))
        let noon = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12)))
        let day = try XCTUnwrap(PrayerTimesService().prayerDay(for: place, on: noon))
        // Midday in London in December is close to noon on London's clock, not 7 in the morning.
        XCTAssertEqual(place.calendar.component(.hour, from: day.dhuhr), 11)
        XCTAssertTrue(place.calendar.isDate(day.fajr, inSameDayAs: noon))
        XCTAssertTrue(place.calendar.isDate(day.isha, inSameDayAs: noon))
    }

    // MARK: - Settings storage

    func testHighLatitudeSettingsAreStoredUnderTheirOwnKeys() throws {
        let defaults = try makeDefaults()
        let writer = AppSettings(defaults: defaults)
        XCTAssertEqual(writer.highLatitude, HighLatitudeSetting.defaultSetting)
        XCTAssertEqual(writer.polarFallback, PolarFallback.defaultSetting)
        let before = writer.snapshot

        writer.highLatitude = .seventhOfNight
        XCTAssertNotEqual(writer.snapshot, before)
        let middle = writer.snapshot
        writer.polarFallback = .nearestLatitude
        XCTAssertNotEqual(writer.snapshot, middle)
        let later = writer.snapshot
        writer.hijriAdjustment = 1
        XCTAssertNotEqual(writer.snapshot, later)

        XCTAssertEqual(defaults.string(forKey: HighLatitudeSetting.storageKey), "seventhOfNight")
        XCTAssertEqual(defaults.string(forKey: PolarFallback.storageKey), "nearestLatitude")
        XCTAssertEqual(HighLatitudeSetting.stored(in: defaults), .seventhOfNight)
        XCTAssertEqual(PolarFallback.stored(in: defaults), .nearestLatitude)

        let reader = AppSettings(defaults: defaults)
        XCTAssertEqual(reader.highLatitude, .seventhOfNight)
        XCTAssertEqual(reader.polarFallback, .nearestLatitude)
        XCTAssertEqual(reader.snapshot, writer.snapshot)
    }

    // MARK: - Widgets

    func testSharedConfigCarriesTheNewSettings() throws {
        let place = Place(coordinate: london.coordinate, timeZone: try zone("Europe/London"), isFallback: false)
        let config = SharedPrayerConfig(
            place: place,
            calculationMethod: .ummAlQura,
            asrRule: .hanafi,
            highLatitude: .twilightAngle,
            polarFallback: .nearestLatitude,
            hijriAdjustment: -1
        )
        let data = try JSONEncoder().encode(config)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains(HighLatitudeSetting.storageKey))
        XCTAssertTrue(text.contains(PolarFallback.storageKey))
        XCTAssertTrue(text.contains(AppSettings.Keys.hijriAdjustment))
        XCTAssertEqual(try JSONDecoder().decode(SharedPrayerConfig.self, from: data), config)
        XCTAssertEqual(config.place.timeZone.identifier, "Europe/London")

        let service = config.configured(PrayerTimesService())
        XCTAssertEqual(service.highLatitude, .twilightAngle)
        XCTAssertEqual(service.polarFallback, .nearestLatitude)
        XCTAssertEqual(service.hijriAdjustment, -1)
        XCTAssertEqual(service.method, PrayerCalculationMethod.ummAlQura.adhanMethod)
        XCTAssertEqual(service.madhab, AsrRule.hanafi.madhab)
    }

    func testAConfigStoredBeforeTheNewSettingsStillLoads() throws {
        let old = "{\"latitude\":51.51,\"longitude\":-0.13,\"timeZoneIdentifier\":\"Europe/London\",\"isFallback\":false,\"calculationMethod\":\"egyptian\",\"asrRule\":\"standard\"}"
        let config = try JSONDecoder().decode(SharedPrayerConfig.self, from: try XCTUnwrap(old.data(using: .utf8)))
        XCTAssertEqual(config.calculationMethod, .egyptian)
        XCTAssertEqual(config.highLatitude, HighLatitudeSetting.defaultSetting)
        XCTAssertEqual(config.polarFallback, PolarFallback.defaultSetting)
        XCTAssertEqual(config.hijriAdjustment, 0)
        XCTAssertTrue(config.isValid)
    }

    /// The widget rows follow the stored high latitude choice, like the app.
    func testWidgetTimesFollowTheHighLatitudeChoice() throws {
        let londonZone = try zone("Europe/London")
        let place = Place(coordinate: london.coordinate, timeZone: londonZone, isFallback: false)
        let noon = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        for choice in [HighLatitudeSetting.middleOfNight, .seventhOfNight] {
            let config = SharedPrayerConfig(place: place, calculationMethod: .muslimWorldLeague, asrRule: .standard, highLatitude: choice)
            let app = try XCTUnwrap(
                PrayerTimesService()
                    .applying(method: .muslimWorldLeague, asrRule: .standard)
                    .applying(highLatitude: choice, polarFallback: .off)
                    .prayerDay(for: place, on: noon)
            )
            let entry = try XCTUnwrap(PrayerWidgetTimeline.entry(at: noon, config: config))
            XCTAssertEqual(entry.rows.first { $0.prayer == .fajr }?.time, app.fajr, choice.rawValue)
            XCTAssertEqual(entry.rows.first { $0.prayer == .isha }?.time, app.isha, choice.rawValue)
            XCTAssertEqual(entry.timeZone, londonZone)
        }
    }

    // MARK: - Substitute times

    func testSubstituteNoteNamesTheLatitude() {
        let day = PrayerDay(
            fajr: Date(timeIntervalSince1970: 0),
            sunrise: Date(timeIntervalSince1970: 1),
            dhuhr: Date(timeIntervalSince1970: 2),
            asr: Date(timeIntervalSince1970: 3),
            maghrib: Date(timeIntervalSince1970: 4),
            isha: Date(timeIntervalSince1970: 5),
            tomorrowFajr: Date(timeIntervalSince1970: 6)
        )
        XCTAssertNil(PrayerDayOutcome(day: day, reason: nil, substituteLatitude: nil).substituteNote)
        let north = PrayerDayOutcome(day: day, reason: .sunDoesNotSet, substituteLatitude: 48.5).substituteNote
        XCTAssertEqual(north, "These times are for latitude 48.5 north on your longitude, not for this place.")
        let south = PrayerDayOutcome(day: day, reason: .sunDoesNotRise, substituteLatitude: -48.5).substituteNote
        XCTAssertEqual(south, "These times are for latitude 48.5 south on your longitude, not for this place.")
    }

    // MARK: - Alerts

    /// The plan is built from prayer days in the place's own zone, so an Isha after midnight
    /// stays in it.
    func testPlanningDaysKeepAnIshaAfterMidnight() throws {
        let reykjavik = try zone("Atlantic/Reykjavik")
        let place = Place(coordinate: Coordinate(latitude: 64.1466, longitude: -21.9426), timeZone: reykjavik, isFallback: false)
        let service = PrayerTimesService()
        let noon = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        let evening = try XCTUnwrap(service.prayerDay(for: place, on: noon))
        let now = evening.isha.addingTimeInterval(-5 * 60)
        XCTAssertFalse(place.calendar.isDate(now, inSameDayAs: noon))
        let days = service.prayerDays(for: place, from: now, count: 2)
        XCTAssertEqual(days.first, evening)
        XCTAssertEqual(days.count, 3)
        let schedules = service.daySchedules(for: place, from: now, count: 2)
        XCTAssertEqual(schedules.map { $0.day }, days)
    }
}

#if canImport(UIKit)
extension PlaceZoneTests {
    func testSettingsPlaceUsesTheZoneItIsGiven() throws {
        let city = Coordinate(latitude: 51.51, longitude: -0.13)
        let londonZone = try zone("Europe/London")
        let resolved = SettingsPlace.resolve(passed: nil, coordinate: city, prefersCoordinate: true, zone: londonZone)
        XCTAssertEqual(resolved, Place(coordinate: city, timeZone: londonZone, isFallback: false))
        XCTAssertEqual(SettingsPlace.resolve(passed: nil, coordinate: city), Place.device(city))
    }

    func testHighLatitudeChoicesShowInTheOpenOnlyAbove45Degrees() throws {
        let utc = try zone("UTC")
        func place(_ latitude: Double) -> Place {
            Place(coordinate: Coordinate(latitude: latitude, longitude: 0), timeZone: utc, isFallback: false)
        }
        XCTAssertTrue(SettingsPlace.showsHighLatitudeChoices(for: place(51.5)))
        XCTAssertTrue(SettingsPlace.showsHighLatitudeChoices(for: place(-46)))
        XCTAssertFalse(SettingsPlace.showsHighLatitudeChoices(for: place(45)))
        XCTAssertFalse(SettingsPlace.showsHighLatitudeChoices(for: place(40.5)))
        XCTAssertFalse(SettingsPlace.showsHighLatitudeChoices(for: Place.makkahFallback))
    }

    func testZoneNoteNamesTheZoneInUse() throws {
        let note = PlaceStatusText.zoneNote(deviceZone: try zone("America/New_York"))
        XCTAssertTrue(note.contains("America/New_York"))
    }
}
#endif
