import XCTest
@testable import FiveSkies

// Core audit, round D4. Expected values in this file were worked out outside the app with an
// independent method (Astronomical Almanac low precision Sun, true altitude found by bisection
// in continuous time, sunrise and sunset at -0.8333 degrees). They are not copied from the app
// or from the Adhan library. See CORE_AUDIT.md (kept outside the repository) for the findings.

/// Wraps a check that documents a known bug. It is recorded as an expected failure so the
/// build stays green. Set `reportAsFailures` to true to see the known bugs as red failures.
/// A bug that has been fixed moves from `check` to `fixed`, which is an ordinary assertion.
enum CoreAuditKnown {
    static let reportAsFailures = false

    /// A check for a bug that is now fixed: it runs as an ordinary assertion and fails the
    /// build if the bug comes back. `reason` names the bug it guards against.
    static func fixed(_ reason: String, _ body: () -> Void) {
        body()
    }

    static func check(_ reason: String, _ body: () -> Void) {
        if reportAsFailures {
            body()
            return
        }
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure(reason, options: options) {
            body()
        }
    }
}

/// One place on one day with the independent times as seconds since 1970 (0 means the Sun
/// never reaches that altitude on that side of noon).
struct CoreAuditRow {
    static let sunrise = 0
    static let transit = 1
    static let asrStandard = 2
    static let asrHanafi = 3
    static let sunset = 4
    static let maghribAngle = 5
    static let valueCount = 22

    let name: String
    let latitude: Double
    let longitude: Double
    let zone: TimeZone
    let year: Int
    let month: Int
    let day: Int
    /// False where the library gives no times at all (polar day or polar night).
    let appHasTimes: Bool
    /// False where the library's Asr is known to differ from the independent value.
    let asrStandardClose: Bool
    let asrHanafiClose: Bool
    let values: [Double]

    var place: Place {
        Place(
            coordinate: Coordinate(latitude: latitude, longitude: longitude),
            timeZone: zone,
            isFallback: false
        )
    }

    /// Noon on the row's day in the place's own zone.
    var noon: Date? {
        place.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    var label: String {
        "\(name) \(year)-\(month)-\(day)"
    }

    func value(_ column: Int) -> Date? {
        guard column >= 0, column < values.count, values[column] > 0 else { return nil }
        return Date(timeIntervalSince1970: values[column])
    }

    static func parse(_ text: String) -> [CoreAuditRow] {
        var rows: [CoreAuditRow] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ").map { String($0) }
            guard parts.count == 10 + valueCount,
                  let latitude = Double(parts[1]),
                  let longitude = Double(parts[2]),
                  let zone = TimeZone(identifier: parts[3]),
                  let year = Int(parts[4]),
                  let month = Int(parts[5]),
                  let day = Int(parts[6])
            else { continue }
            let values = parts[10...].compactMap { Double($0) }
            guard values.count == valueCount else { continue }
            rows.append(CoreAuditRow(
                name: parts[0],
                latitude: latitude,
                longitude: longitude,
                zone: zone,
                year: year,
                month: month,
                day: day,
                appHasTimes: parts[7] == "1",
                asrStandardClose: parts[8] == "1",
                asrHanafiClose: parts[9] == "1",
                values: values
            ))
        }
        return rows
    }
}

/// What each calculation method means, written out here from the published definitions so the
/// test does not lean on the app's own mapping. Offsets are the whole minutes the method adds.
struct CoreAuditMethod {
    let method: PrayerCalculationMethod
    /// Column of the Fajr angle time.
    let fajrColumn: Int
    /// Column of the Isha angle time, or -1 when Isha is a fixed interval after sunset.
    let ishaColumn: Int
    let ishaIntervalMinutes: Double
    /// Column of tomorrow's Fajr angle time, or -1 when the table does not hold it.
    let nextFajrColumn: Int
    let usesMaghribAngle: Bool
    let sunriseOffset: Double
    let dhuhrOffset: Double
    let asrOffset: Double
    let maghribOffset: Double
    /// Singapore rounds every time up to the next minute; the others round to the nearest.
    let roundsUp: Bool

    static let all: [CoreAuditMethod] = [
        CoreAuditMethod(method: .muslimWorldLeague, fajrColumn: 8, ishaColumn: 15, ishaIntervalMinutes: 0, nextFajrColumn: 20,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 1, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .egyptian, fajrColumn: 11, ishaColumn: 16, ishaIntervalMinutes: 0, nextFajrColumn: -1,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 1, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .karachi, fajrColumn: 8, ishaColumn: 17, ishaIntervalMinutes: 0, nextFajrColumn: 20,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 1, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .ummAlQura, fajrColumn: 10, ishaColumn: -1, ishaIntervalMinutes: 90, nextFajrColumn: 21,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 0, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .dubai, fajrColumn: 9, ishaColumn: 18, ishaIntervalMinutes: 0, nextFajrColumn: -1,
                        usesMaghribAngle: false, sunriseOffset: -3, dhuhrOffset: 3, asrOffset: 3, maghribOffset: 3, roundsUp: false),
        CoreAuditMethod(method: .moonsightingCommittee, fajrColumn: 8, ishaColumn: 17, ishaIntervalMinutes: 0, nextFajrColumn: -1,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 5, asrOffset: 0, maghribOffset: 3, roundsUp: false),
        CoreAuditMethod(method: .northAmerica, fajrColumn: 6, ishaColumn: 14, ishaIntervalMinutes: 0, nextFajrColumn: 19,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 1, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .kuwait, fajrColumn: 8, ishaColumn: 16, ishaIntervalMinutes: 0, nextFajrColumn: 20,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 0, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .qatar, fajrColumn: 8, ishaColumn: -1, ishaIntervalMinutes: 90, nextFajrColumn: 20,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 0, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .singapore, fajrColumn: 12, ishaColumn: 17, ishaIntervalMinutes: 0, nextFajrColumn: -1,
                        usesMaghribAngle: false, sunriseOffset: 0, dhuhrOffset: 1, asrOffset: 0, maghribOffset: 0, roundsUp: true),
        CoreAuditMethod(method: .tehran, fajrColumn: 7, ishaColumn: 13, ishaIntervalMinutes: 0, nextFajrColumn: -1,
                        usesMaghribAngle: true, sunriseOffset: 0, dhuhrOffset: 0, asrOffset: 0, maghribOffset: 0, roundsUp: false),
        CoreAuditMethod(method: .turkey, fajrColumn: 8, ishaColumn: 15, ishaIntervalMinutes: 0, nextFajrColumn: 20,
                        usesMaghribAngle: false, sunriseOffset: -7, dhuhrOffset: 5, asrOffset: 4, maghribOffset: 7, roundsUp: false)
    ]

    /// The days of the table that fall in Ramadan in the Umm al-Qura calendar (year, month, day).
    static let ramadanDays: [[Int]] = [[2026, 2, 18], [2026, 3, 8], [2027, 2, 8]]
    /// The Umm al-Qura method puts Isha this many minutes after Maghrib in Ramadan.
    static let ummAlQuraRamadanIshaMinutes: Double = 120

    /// The independent Isha for a row: the fixed interval after sunset, or the angle time.
    /// Umm al-Qura uses 120 minutes instead of 90 on the Ramadan days.
    func expectedIsha(in row: CoreAuditRow) -> Date? {
        if ishaColumn < 0 {
            var minutes = ishaIntervalMinutes
            if method == .ummAlQura, Self.ramadanDays.contains([row.year, row.month, row.day]) {
                minutes = Self.ummAlQuraRamadanIshaMinutes
            }
            return row.value(CoreAuditRow.sunset)?.addingTimeInterval(minutes * 60)
        }
        return row.value(ishaColumn)
    }

    func expectedMaghrib(in row: CoreAuditRow) -> Date? {
        row.value(usesMaghribAngle ? CoreAuditRow.maghribAngle : CoreAuditRow.sunset)
    }
}

final class CoreAuditPrayerTests: XCTestCase {
    /// The latitude above which the library swaps to its high latitude rule.
    private static let highLatitude: Double = 48
    private static let rows = CoreAuditRow.parse(CoreAuditData.table)

    /// Rows where the place's zone and its longitude put solar noon on the next local day.
    private static func isAcrossTheDateLine(_ row: CoreAuditRow) -> Bool {
        row.name == "Apia"
    }

    private func service(_ method: CoreAuditMethod, _ rule: AsrRule) -> PrayerTimesService {
        PrayerTimesService().applying(method: method.method, asrRule: rule)
    }

    /// Asserts `actual` is within `tolerance` seconds of the independent time plus the
    /// method's whole minute offset. For a method that rounds up, the window is centred
    /// half a minute later.
    private func assertClose(
        _ actual: Date,
        _ expected: Date?,
        offsetMinutes: Double,
        roundsUp: Bool,
        _ what: String,
        tolerance: TimeInterval = 60,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let expected = expected else {
            XCTFail("No independent value for \(what)", file: file, line: line)
            return
        }
        let centre = expected.addingTimeInterval(offsetMinutes * 60 + (roundsUp ? 30 : 0))
        XCTAssertEqual(
            actual.timeIntervalSince1970,
            centre.timeIntervalSince1970,
            accuracy: tolerance,
            what,
            file: file,
            line: line
        )
    }

    func testTableLoads() {
        XCTAssertEqual(Self.rows.count, 170)
        XCTAssertEqual(Set(Self.rows.map { $0.name }).count, 17)
        XCTAssertEqual(CoreAuditMethod.all.count, PrayerCalculationMethod.allCases.count)
        XCTAssertEqual(Set(CoreAuditMethod.all.map { $0.method }).count, PrayerCalculationMethod.allCases.count)
    }

    // MARK: - Expected to pass

    /// Sunrise, Dhuhr and Maghrib for every place, date and method, within one minute.
    func testSunriseDhuhrAndMaghribMatchIndependentAstronomy() throws {
        var checked = 0
        for row in Self.rows where row.appHasTimes && !Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            for method in CoreAuditMethod.all {
                let day = try XCTUnwrap(service(method, .standard).prayerDay(for: row.place, on: noon), row.label)
                let tag = "\(row.label) \(method.method.rawValue)"
                assertClose(day.sunrise, row.value(CoreAuditRow.sunrise), offsetMinutes: method.sunriseOffset,
                            roundsUp: method.roundsUp, "sunrise \(tag)")
                assertClose(day.dhuhr, row.value(CoreAuditRow.transit), offsetMinutes: method.dhuhrOffset,
                            roundsUp: method.roundsUp, "dhuhr \(tag)")
                // The Tehran Maghrib angle falls back to sunset at high latitudes in summer.
                if !method.usesMaghribAngle || abs(row.latitude) <= Self.highLatitude {
                    assertClose(day.maghrib, method.expectedMaghrib(in: row), offsetMinutes: method.maghribOffset,
                                roundsUp: method.roundsUp, "maghrib \(tag)")
                }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 1800)
    }

    /// Fajr and Isha by each method's angle (or its fixed interval) up to 48 degrees of latitude.
    /// The Moonsighting Committee method is left out: its seasonal rule is its own definition.
    func testFajrAndIshaMatchTheMethodAnglesUpTo48Degrees() throws {
        var checked = 0
        for row in Self.rows where abs(row.latitude) <= Self.highLatitude && !Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            for method in CoreAuditMethod.all where method.method != .moonsightingCommittee {
                let day = try XCTUnwrap(service(method, .standard).prayerDay(for: row.place, on: noon), row.label)
                let tag = "\(row.label) \(method.method.rawValue)"
                assertClose(day.fajr, row.value(method.fajrColumn), offsetMinutes: 0,
                            roundsUp: method.roundsUp, "fajr \(tag)")
                assertClose(day.isha, method.expectedIsha(in: row), offsetMinutes: 0,
                            roundsUp: method.roundsUp, "isha \(tag)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 1000)
    }

    /// Asr for both schools on the rows where the library's value is close to the true one.
    func testAsrMatchesForBothSchoolsWhereTheLibraryIsClose() throws {
        var checked = 0
        for row in Self.rows where row.appHasTimes && !Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            for method in CoreAuditMethod.all {
                let tag = "\(row.label) \(method.method.rawValue)"
                if row.asrStandardClose {
                    let day = try XCTUnwrap(service(method, .standard).prayerDay(for: row.place, on: noon), row.label)
                    assertClose(day.asr, row.value(CoreAuditRow.asrStandard), offsetMinutes: method.asrOffset,
                                roundsUp: method.roundsUp, "standard asr \(tag)")
                    checked += 1
                }
                if row.asrHanafiClose {
                    let day = try XCTUnwrap(service(method, .hanafi).prayerDay(for: row.place, on: noon), row.label)
                    assertClose(day.asr, row.value(CoreAuditRow.asrHanafi), offsetMinutes: method.asrOffset,
                                roundsUp: method.roundsUp, "hanafi asr \(tag)")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 2000)
    }

    /// Hanafi Asr is never before standard Asr, and both sit between Dhuhr and Maghrib.
    func testHanafiAsrIsLaterThanStandardAsr() throws {
        for row in Self.rows where row.appHasTimes {
            let noon = try XCTUnwrap(row.noon)
            let base = PrayerTimesService()
            let standard = try XCTUnwrap(base.applying(method: .northAmerica, asrRule: .standard).prayerDay(for: row.place, on: noon))
            let hanafi = try XCTUnwrap(base.applying(method: .northAmerica, asrRule: .hanafi).prayerDay(for: row.place, on: noon))
            XCTAssertGreaterThanOrEqual(hanafi.asr, standard.asr, row.label)
            XCTAssertGreaterThan(standard.asr, standard.dhuhr, row.label)
            XCTAssertLessThanOrEqual(hanafi.asr, hanafi.maghrib, row.label)
        }
    }

    /// The middle of the night is half way from Maghrib to the next Fajr. It is built from two
    /// rounded times, so the tolerance here is 90 seconds.
    func testMiddleOfNightMatchesIndependentValue() throws {
        var checked = 0
        let methods = CoreAuditMethod.all.filter {
            $0.method == .northAmerica || $0.method == .muslimWorldLeague || $0.method == .ummAlQura
        }
        for row in Self.rows where abs(row.latitude) <= Self.highLatitude && !Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            for method in methods {
                let schedule = try XCTUnwrap(service(method, .standard).daySchedule(for: row.place, on: noon), row.label)
                let sunset = try XCTUnwrap(row.value(CoreAuditRow.sunset))
                let nextFajr = try XCTUnwrap(row.value(method.nextFajrColumn))
                let expected = sunset.addingTimeInterval(nextFajr.timeIntervalSince(sunset) / 2)
                XCTAssertEqual(
                    schedule.middleOfNight.timeIntervalSince1970,
                    expected.timeIntervalSince1970,
                    accuracy: 90,
                    "\(row.label) \(method.method.rawValue)"
                )
                XCTAssertGreaterThan(schedule.lastThirdOfNight, schedule.middleOfNight, row.label)
                XCTAssertLessThan(schedule.lastThirdOfNight, schedule.day.tomorrowFajr, row.label)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 300)
    }

    // MARK: - Time zones, daylight saving and day rollover (expected to pass)

    private struct ChangeDay {
        let name: String
        let zone: String
        let latitude: Double
        let longitude: Double
        let year: Int
        let month: Int
        let day: Int
        /// Hours between this day's local noon and the next day's local noon.
        let hoursToNextNoon: Double
    }

    private static let changeDays: [ChangeDay] = [
        ChangeDay(name: "New York spring", zone: "America/New_York", latitude: 40.7128, longitude: -74.0060, year: 2026, month: 3, day: 7, hoursToNextNoon: 23),
        ChangeDay(name: "New York autumn", zone: "America/New_York", latitude: 40.7128, longitude: -74.0060, year: 2026, month: 10, day: 31, hoursToNextNoon: 25),
        ChangeDay(name: "London spring", zone: "Europe/London", latitude: 51.5074, longitude: -0.1278, year: 2026, month: 3, day: 28, hoursToNextNoon: 23),
        ChangeDay(name: "London autumn", zone: "Europe/London", latitude: 51.5074, longitude: -0.1278, year: 2026, month: 10, day: 24, hoursToNextNoon: 25),
        ChangeDay(name: "Sydney autumn", zone: "Australia/Sydney", latitude: -33.8688, longitude: 151.2093, year: 2026, month: 4, day: 4, hoursToNextNoon: 25),
        ChangeDay(name: "Sydney spring", zone: "Australia/Sydney", latitude: -33.8688, longitude: 151.2093, year: 2026, month: 10, day: 3, hoursToNextNoon: 23)
    ]

    /// Across a clock change the real gap between two Dhuhr times stays 24 hours (the Sun does
    /// not jump), while the wall clock gap between two local noons is 23 or 25 hours.
    func testClockChangeDoesNotMoveTheSun() throws {
        for change in Self.changeDays {
            let zone = try XCTUnwrap(TimeZone(identifier: change.zone))
            let place = Place(coordinate: Coordinate(latitude: change.latitude, longitude: change.longitude), timeZone: zone, isFallback: false)
            let calendar = place.calendar
            let before = try XCTUnwrap(calendar.date(from: DateComponents(year: change.year, month: change.month, day: change.day, hour: 12)))
            let after = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: before))
            XCTAssertEqual(after.timeIntervalSince(before), change.hoursToNextNoon * 3600, accuracy: 1, change.name)

            let service = PrayerTimesService()
            let first = try XCTUnwrap(service.prayerDay(for: place, on: before))
            let second = try XCTUnwrap(service.prayerDay(for: place, on: after))
            XCTAssertEqual(second.dhuhr.timeIntervalSince(first.dhuhr), 24 * 3600, accuracy: 120, change.name)
            XCTAssertEqual(first.tomorrowFajr, second.fajr, change.name)
            XCTAssertTrue(calendar.isDate(first.dhuhr, inSameDayAs: before), change.name)
            XCTAssertTrue(calendar.isDate(second.dhuhr, inSameDayAs: after), change.name)
            // The clock shows Dhuhr about an hour apart on the two days.
            let firstMinutes = calendar.component(.hour, from: first.dhuhr) * 60 + calendar.component(.minute, from: first.dhuhr)
            let secondMinutes = calendar.component(.hour, from: second.dhuhr) * 60 + calendar.component(.minute, from: second.dhuhr)
            XCTAssertEqual(abs(Double(secondMinutes - firstMinutes)), 60, accuracy: 3, change.name)
        }
    }

    /// Any moment of a local day gives the same day of times, also on clock change days.
    func testAnyHourOfTheLocalDayGivesTheSameTimes() throws {
        for change in Self.changeDays {
            let zone = try XCTUnwrap(TimeZone(identifier: change.zone))
            let place = Place(coordinate: Coordinate(latitude: change.latitude, longitude: change.longitude), timeZone: zone, isFallback: false)
            let calendar = place.calendar
            let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: change.year, month: change.month, day: change.day, hour: 12)))
            let changeNoon = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: noon))
            let parts = calendar.dateComponents([.year, .month, .day], from: changeNoon)
            let early = try XCTUnwrap(calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 0, minute: 30)))
            let late = try XCTUnwrap(calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 23, minute: 30)))
            let service = PrayerTimesService()
            let reference = try XCTUnwrap(service.prayerDay(for: place, on: changeNoon))
            XCTAssertEqual(service.prayerDay(for: place, on: early), reference, change.name)
            XCTAssertEqual(service.prayerDay(for: place, on: late), reference, change.name)
        }
    }

    /// The place's zone decides the day, whatever zone the service was built with.
    func testThePlaceZoneDecidesTheDayNotTheDeviceZone() throws {
        let kathmandu = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        let place = Place(coordinate: Coordinate(latitude: 27.7172, longitude: 85.3240), timeZone: kathmandu, isFallback: false)
        // 00:20 on Dec 21 in Kathmandu is still Dec 20 in most of the world.
        let moment = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 0, minute: 20)))
        let reference = try XCTUnwrap(PrayerTimesService(timeZone: kathmandu).prayerDay(for: place, on: moment))
        XCTAssertTrue(place.calendar.isDate(reference.dhuhr, inSameDayAs: moment))
        for identifier in ["America/Los_Angeles", "UTC", "Asia/Tokyo", "Pacific/Kiritimati", "Australia/Adelaide"] {
            let device = try XCTUnwrap(TimeZone(identifier: identifier))
            XCTAssertEqual(PrayerTimesService(timeZone: device).prayerDay(for: place, on: moment), reference, identifier)
        }
        // Kathmandu is 5 hours 45 minutes ahead of UTC: Dhuhr shows just before noon there.
        let hour = place.calendar.component(.hour, from: reference.dhuhr)
        XCTAssertTrue(hour == 11 || hour == 12, "Dhuhr hour \(hour)")
    }

    /// After Isha the next prayer is tomorrow's Fajr; after midnight the new day carries on from it.
    func testNextPrayerAcrossMidnightWithRealTimes() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let place = Place(coordinate: Coordinate(latitude: 40.7128, longitude: -74.0060), timeZone: zone, isFallback: false)
        let calendar = place.calendar
        let service = PrayerTimesService()
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12)))
        let today = try XCTUnwrap(service.prayerDay(for: place, on: noon))

        let afterIsha = today.isha.addingTimeInterval(60)
        XCTAssertEqual(today.nextPrayer(after: afterIsha), UpcomingPrayer(prayer: .fajr, time: today.tomorrowFajr))
        XCTAssertEqual(today.currentPrayer(at: afterIsha), .isha)
        // Exactly at a prayer's start the next one is the one after it.
        XCTAssertEqual(today.nextPrayer(after: today.maghrib).prayer, .isha)
        XCTAssertEqual(today.currentPrayer(at: today.maghrib), .maghrib)

        let afterMidnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 0, minute: 30)))
        let newDay = try XCTUnwrap(service.prayerDay(for: place, on: afterMidnight))
        XCTAssertEqual(newDay.fajr, today.tomorrowFajr)
        XCTAssertEqual(newDay.nextPrayer(after: afterMidnight), UpcomingPrayer(prayer: .fajr, time: today.tomorrowFajr))
        XCTAssertEqual(newDay.currentPrayer(at: afterMidnight), .isha)
        XCTAssertEqual(newDay.skyPhase(at: afterMidnight), .isha)

        let arrival = PrayerArrivalMonitor.nextArrival(after: afterIsha, day: today, tomorrow: nil)
        XCTAssertEqual(arrival, PrayerArrival(prayer: .fajr, time: today.tomorrowFajr))
    }

    /// The discouraged windows sit at the offsets in DayDefinitions on a real day.
    func testDiscouragedWindowsOnARealDay() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata"))
        let place = Place(coordinate: Coordinate(latitude: 22.5726, longitude: 88.3639), timeZone: zone, isFallback: false)
        let noon = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        let schedule = try XCTUnwrap(PrayerTimesService().daySchedule(for: place, on: noon))
        XCTAssertEqual(schedule.discouraged.count, 3)
        for period in schedule.discouraged {
            switch period.kind {
            case .sunrise:
                XCTAssertEqual(period.interval.start, schedule.day.sunrise)
                XCTAssertEqual(period.interval.duration, DayDefinitions.afterSunriseMinutes * 60, accuracy: 0.5)
            case .zenith:
                XCTAssertEqual(period.interval.end, schedule.day.dhuhr)
                XCTAssertEqual(period.interval.duration, DayDefinitions.beforeDhuhrMinutes * 60, accuracy: 0.5)
            case .sunset:
                XCTAssertEqual(period.interval.end, schedule.day.maghrib)
                XCTAssertEqual(period.interval.duration, DayDefinitions.beforeMaghribMinutes * 60, accuracy: 0.5)
            }
        }
    }

    // MARK: - Known bugs (recorded as expected failures; see CORE_AUDIT.md)

    /// The library works out the noon shadow from the Sun's position at 00:00 UTC, not at local
    /// noon. Asr then drifts: about a minute in North America, several minutes in the far north.
    func testKnownBugAsrDriftsWhereNoonIsFarFromMidnightUTC() throws {
        var pending: [(Date, Date?, Double, Bool, String)] = []
        for row in Self.rows where row.appHasTimes && !Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            for method in CoreAuditMethod.all {
                let tag = "\(row.label) \(method.method.rawValue)"
                if !row.asrStandardClose {
                    let day = try XCTUnwrap(service(method, .standard).prayerDay(for: row.place, on: noon), row.label)
                    pending.append((day.asr, row.value(CoreAuditRow.asrStandard), method.asrOffset, method.roundsUp, "standard asr \(tag)"))
                }
                if !row.asrHanafiClose {
                    let day = try XCTUnwrap(service(method, .hanafi).prayerDay(for: row.place, on: noon), row.label)
                    pending.append((day.asr, row.value(CoreAuditRow.asrHanafi), method.asrOffset, method.roundsUp, "hanafi asr \(tag)"))
                }
            }
        }
        XCTAssertFalse(pending.isEmpty)
        CoreAuditKnown.fixed("Asr uses the Sun's declination at 00:00 UTC instead of at local noon") {
            for item in pending {
                assertClose(item.0, item.1, offsetMinutes: item.2, roundsUp: item.3, item.4)
            }
        }
    }

    /// Above 48 degrees the library caps Fajr and Isha at one seventh of the night even on days
    /// when the method's angle is reached. The app then shows a later Fajr and an earlier Isha
    /// than a timetable built from the angle.
    func testKnownBugFajrAndIshaAbove48DegreesDoNotFollowTheMethodAngle() throws {
        var pending: [(Date, Date, Bool, String)] = []
        for row in Self.rows where row.appHasTimes && abs(row.latitude) > Self.highLatitude {
            let noon = try XCTUnwrap(row.noon)
            for method in CoreAuditMethod.all where method.method != .moonsightingCommittee {
                let day = try XCTUnwrap(service(method, .standard).prayerDay(for: row.place, on: noon), row.label)
                let tag = "\(row.label) \(method.method.rawValue)"
                if let fajr = row.value(method.fajrColumn) {
                    pending.append((day.fajr, fajr, method.roundsUp, "fajr \(tag)"))
                }
                if method.ishaColumn >= 0, let isha = row.value(method.ishaColumn) {
                    pending.append((day.isha, isha, method.roundsUp, "isha \(tag)"))
                }
            }
        }
        XCTAssertFalse(pending.isEmpty)
        CoreAuditKnown.fixed("Above 48 degrees Fajr and Isha are capped at a seventh of the night") {
            for item in pending {
                assertClose(item.0, item.1, offsetMinutes: 0, roundsUp: item.2, item.3)
            }
        }
    }

    /// The Umm al-Qura calendar puts Isha 120 minutes after Maghrib in Ramadan. The app keeps 90.
    func testKnownBugUmmAlQuraIshaIsTwoHoursAfterMaghribInRamadan() throws {
        let place = Place.makkahFallback
        let service = PrayerTimesService().applying(method: .ummAlQura, asrRule: .standard)
        // 1 Ramadan 1447 and 1 Ramadan 1448 in the Umm al-Qura calendar.
        let first = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 2, day: 18, hour: 12)))
        let second = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2027, month: 2, day: 8, hour: 12)))
        let days = [try XCTUnwrap(service.prayerDay(for: place, on: first)), try XCTUnwrap(service.prayerDay(for: place, on: second))]
        // Outside Ramadan the interval is 90 minutes. This part is expected to pass.
        let ordinary = try XCTUnwrap(place.calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        let ordinaryDay = try XCTUnwrap(service.prayerDay(for: place, on: ordinary))
        XCTAssertEqual(ordinaryDay.isha.timeIntervalSince(ordinaryDay.maghrib), 90 * 60, accuracy: 60)
        CoreAuditKnown.fixed("Umm al-Qura Isha stays at 90 minutes in Ramadan instead of 120") {
            for day in days {
                XCTAssertEqual(day.isha.timeIntervalSince(day.maghrib), 120 * 60, accuracy: 60)
            }
        }
    }

    /// Samoa, Tonga and Kiritimati sit east of the date line by longitude but west of it by
    /// clock. The library returns the next local day's times for them.
    func testKnownBugTimesFallOnTheLocalDayAcrossTheDateLine() throws {
        var pending: [(CoreAuditRow, Date, PrayerDay)] = []
        for row in Self.rows where Self.isAcrossTheDateLine(row) {
            let noon = try XCTUnwrap(row.noon)
            let day = try XCTUnwrap(PrayerTimesService().applying(method: .muslimWorldLeague, asrRule: .standard).prayerDay(for: row.place, on: noon), row.label)
            pending.append((row, noon, day))
        }
        XCTAssertEqual(pending.count, 10)
        CoreAuditKnown.fixed("Times for Apia come back one day late") {
            for item in pending {
                let calendar = item.0.place.calendar
                XCTAssertTrue(calendar.isDate(item.2.dhuhr, inSameDayAs: item.1), "dhuhr day \(item.0.label)")
                XCTAssertTrue(calendar.isDate(item.2.fajr, inSameDayAs: item.1), "fajr day \(item.0.label)")
                if let transit = item.0.value(CoreAuditRow.transit) {
                    XCTAssertEqual(item.2.dhuhr.timeIntervalSince1970, transit.timeIntervalSince1970 + 60, accuracy: 60, "dhuhr \(item.0.label)")
                }
            }
        }
    }

    /// Where the Sun does not rise or set the library returns nothing, so the app shows
    /// "Prayer times are not available for this location."
    func testKnownBugPolarDayAndPolarNightHaveNoTimes() throws {
        var results: [(String, Bool)] = []
        for row in Self.rows where !row.appHasTimes {
            let noon = try XCTUnwrap(row.noon)
            let day = PrayerTimesService().prayerDay(for: row.place, on: noon)
            results.append((row.label, day != nil))
        }
        XCTAssertEqual(results.count, 2)
        CoreAuditKnown.check("No times at all in polar day and polar night") {
            for result in results {
                XCTAssertTrue(result.1, "no times for \(result.0)")
            }
        }
    }

    /// In Reykjavik in June, Isha begins after local midnight. From midnight until that Isha the
    /// app has already moved to the new day, so it names Fajr as the next prayer and skips Isha.
    func testKnownBugNextPrayerWhenIshaFallsAfterLocalMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Atlantic/Reykjavik"))
        let place = Place(coordinate: Coordinate(latitude: 64.1466, longitude: -21.9426), timeZone: zone, isFallback: false)
        let calendar = place.calendar
        let service = PrayerTimesService()
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        let nextNoon = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: noon))
        let evening = try XCTUnwrap(service.prayerDay(for: place, on: noon))
        let justBeforeIsha = evening.isha.addingTimeInterval(-5 * 60)
        let shown = try XCTUnwrap(service.prayerDay(for: place, on: justBeforeIsha))
        CoreAuditKnown.fixed("Isha after local midnight is skipped by the next prayer logic") {
            // The setup this bug needs: the Isha of June 21 starts on June 22 by the clock.
            XCTAssertTrue(calendar.isDate(evening.isha, inSameDayAs: nextNoon), "Isha is not after midnight here")
            XCTAssertEqual(shown.nextPrayer(after: justBeforeIsha), UpcomingPrayer(prayer: .isha, time: evening.isha))
            XCTAssertEqual(shown.currentPrayer(at: justBeforeIsha), .maghrib)
        }
    }
}

/// name latitude longitude zone year month day appHasTimes asrStandardClose asrHanafiClose, then
/// sunrise transit asrStandard asrHanafi sunset maghrib4.5, Fajr at 15 17.7 18 18.2 18.5 19.5 20,
/// Isha at 14 15 17 17.5 18 18.2, and the next day's Fajr at 15 18 18.5.
enum CoreAuditData {
    static let table = """
Makkah 21.4225 39.8262 Asia/Riyadh 2026 2 18 1 1 1 1771386570 1771407275 1771419174 1771422193 1771427997 1771428962 1771382867 1771382167 1771382089 1771382037 1771381960 1771381701 1771381571 1771431441 1771431701 1771432220 1771432349 1771432479 1771432531 1771469231 1771468454 1771468325
Makkah 21.4225 39.8262 Asia/Riyadh 2026 3 8 1 1 1 1772940940 1772962289 1772974469 1772977715 1772983656 1772984604 1772937286 1772936590 1772936513 1772936461 1772936384 1772936126 1772935997 1772987055 1772987312 1772987828 1772987957 1772988086 1772988138 1773023635 1773022862 1773022733
Makkah 21.4225 39.8262 Asia/Riyadh 2026 3 29 1 1 1 1774754203 1774776329 1774788652 1774792249 1774798475 1774799424 1774750525 1774749818 1774749739 1774749687 1774749608 1774749345 1774749213 1774801896 1774802157 1774802682 1774802813 1774802945 1774802997 1774836867 1774836080 1774835948
Makkah 21.4225 39.8262 Asia/Riyadh 2026 4 5 1 1 1 1775358622 1775381005 1775393322 1775397057 1775403408 1775404362 1775354917 1775354202 1775354122 1775354069 1775353989 1775353722 1775353589 1775406854 1775407119 1775407649 1775407782 1775407916 1775407969 1775441259 1775440462 1775440329
Makkah 21.4225 39.8262 Asia/Riyadh 2026 6 21 1 1 1 1782009558 1782033750 1782045741 1782050490 1782057942 1782058998 1782005369 1782004528 1782004434 1782004371 1782004276 1782003957 1782003797 1782061824 1782062131 1782062751 1782062908 1782063066 1782063129 1782091782 1782090847 1782090689
Makkah 21.4225 39.8262 Asia/Riyadh 2026 10 4 1 0 1 1791083563 1791104966 1791117143 1791120403 1791126351 1791127298 1791079907 1791079210 1791079133 1791079081 1791079004 1791078746 1791078616 1791129747 1791130005 1791130520 1791130649 1791130778 1791130829 1791166324 1791165550 1791165421
Makkah 21.4225 39.8262 Asia/Riyadh 2026 10 25 1 0 1 1792898423 1792919086 1792930937 1792933938 1792939734 1792940700 1792894713 1792894011 1792893933 1792893882 1792893804 1792893545 1792893415 1792943184 1792943444 1792943963 1792944093 1792944223 1792944275 1792981135 1792980355 1792980226
Makkah 21.4225 39.8262 Asia/Riyadh 2026 11 1 1 1 1 1793503422 1793523856 1793535573 1793538506 1793544276 1793545252 1793499679 1793498973 1793498895 1793498843 1793498764 1793498504 1793498373 1793547757 1793548019 1793548542 1793548672 1793548803 1793548855 1793586104 1793585319 1793585189
Makkah 21.4225 39.8262 Asia/Riyadh 2026 12 21 1 1 1 1797825228 1797844722 1797855765 1797858469 1797864216 1797865253 1797821280 1797820542 1797820461 1797820406 1797820325 1797820053 1797819917 1797867890 1797868164 1797868711 1797868847 1797868983 1797869038 1797907710 1797906891 1797906755
Makkah 21.4225 39.8262 Asia/Riyadh 2027 2 8 1 1 1 1802058922 1802079289 1802090989 1802093908 1802099672 1802100651 1802055170 1802054463 1802054384 1802054332 1802054254 1802053993 1802053862 1802103161 1802103424 1802103948 1802104078 1802104209 1802104261 1802141546 1802140761 1802140631
Quito -0.1807 -78.4678 America/Guayaquil 2026 2 18 1 0 1 1771413853 1771435664 1771447485 1771451279 1771457476 1771458373 1771410380 1771409718 1771409644 1771409595 1771409521 1771409276 1771409153 1771460700 1771460945 1771461436 1771461558 1771461681 1771461730 1771496780 1771496045 1771495922
Quito -0.1807 -78.4678 America/Guayaquil 2026 3 8 1 0 1 1772968874 1772990674 1773001956 1773006089 1773012475 1773013358 1772965462 1772964812 1772964739 1772964691 1772964619 1772964378 1772964257 1773015645 1773015885 1773016367 1773016487 1773016608 1773016656 1773051849 1773051127 1773051007
Quito -0.1807 -78.4678 America/Guayaquil 2026 3 29 1 0 1 1774782921 1774804714 1774815919 1774820095 1774826507 1774827389 1774779515 1774778866 1774778794 1774778746 1774778674 1774778433 1774778313 1774829673 1774829913 1774830394 1774830515 1774830635 1774830683 1774865896 1774865174 1774865054
Quito -0.1807 -78.4678 America/Guayaquil 2026 4 5 1 0 1 1775387598 1775409390 1775420841 1775424864 1775431182 1775432068 1775384179 1775383527 1775383455 1775383406 1775383334 1775383092 1775382972 1775434362 1775434603 1775435086 1775435207 1775435328 1775435376 1775470559 1775469834 1775469714
Quito -0.1807 -78.4678 America/Guayaquil 2026 6 21 1 1 1 1782040342 1782062145 1782074483 1782077861 1782083947 1782084907 1782036628 1782035916 1782035837 1782035784 1782035705 1782035440 1782035308 1782087398 1782087661 1782088188 1782088320 1782088452 1782088505 1782123041 1782122250 1782122118
Quito -0.1807 -78.4678 America/Guayaquil 2026 10 4 1 0 1 1791111551 1791133351 1791144617 1791148758 1791155150 1791156033 1791108141 1791107491 1791107419 1791107371 1791107299 1791107058 1791106938 1791158320 1791158561 1791159043 1791159163 1791159284 1791159332 1791194521 1791193798 1791193678
Quito -0.1807 -78.4678 America/Guayaquil 2026 10 25 1 1 1 1792925663 1792947475 1792959343 1792963104 1792969287 1792970188 1792922182 1792921518 1792921444 1792921395 1792921321 1792921075 1792920952 1792972524 1792972770 1792973263 1792973386 1792973509 1792973558 1793008571 1793007831 1793007708
Quito -0.1807 -78.4678 America/Guayaquil 2026 11 1 1 1 1 1793530429 1793552246 1793564248 1793567918 1793574064 1793574974 1793526914 1793526243 1793526168 1793526118 1793526044 1793525795 1793525670 1793577334 1793577582 1793578080 1793578205 1793578329 1793578379 1793613307 1793612560 1793612435
Quito -0.1807 -78.4678 America/Guayaquil 2026 12 21 1 1 1 1797851278 1797873122 1797885473 1797888867 1797894967 1797895927 1797847562 1797846849 1797846770 1797846717 1797846637 1797846373 1797846240 1797898420 1797898683 1797899211 1797899343 1797899475 1797899528 1797933992 1797933200 1797933067
Quito -0.1807 -78.4678 America/Guayaquil 2027 2 8 1 1 1 1802085862 1802107681 1802119705 1802123361 1802129500 1802130410 1802082338 1802081665 1802081590 1802081540 1802081465 1802081215 1802081091 1802132771 1802133020 1802133518 1802133643 1802133767 1802133817 1802168746 1802167999 1802167875
Singapore 1.3521 103.8198 Asia/Singapore 2026 2 18 1 1 1 1771370182 1771391918 1771403809 1771407518 1771413654 1771414553 1771366709 1771366047 1771365974 1771365925 1771365851 1771365606 1771365483 1771416880 1771417125 1771417615 1771417737 1771417860 1771417909 1771453107 1771452372 1771452250
Singapore 1.3521 103.8198 Asia/Singapore 2026 3 8 1 1 1 1772925164 1772946933 1772958358 1772962387 1772968703 1772969586 1772921751 1772921101 1772921029 1772920981 1772920908 1772920668 1772920547 1772971874 1772972114 1772972596 1772972716 1772972837 1772972885 1773008137 1773007414 1773007294
Singapore 1.3521 103.8198 Asia/Singapore 2026 3 29 1 1 1 1774739160 1774760974 1774772011 1774776299 1774782790 1774783671 1774735753 1774735104 1774735031 1774734983 1774734911 1774734671 1774734550 1774785957 1774786197 1774786678 1774786799 1774786919 1774786967 1774822131 1774821409 1774821289
Singapore 1.3521 103.8198 Asia/Singapore 2026 4 5 1 1 1 1775343819 1775365650 1775376964 1775381090 1775387482 1775388367 1775340399 1775339746 1775339674 1775339626 1775339553 1775339311 1775339191 1775390662 1775390904 1775391388 1775391509 1775391629 1775391678 1775426777 1775426051 1775425930
Singapore 1.3521 103.8198 Asia/Singapore 2026 6 21 1 1 1 1781996427 1782018389 1782030765 1782034209 1782040351 1782041311 1781992705 1781991990 1781991910 1781991857 1781991778 1781991512 1781991379 1782043809 1782044073 1782044603 1782044735 1782044868 1782044921 1782079118 1782078323 1782078191
Singapore 1.3521 103.8198 Asia/Singapore 2026 10 4 1 1 1 1791067839 1791089611 1791100987 1791105047 1791111382 1791112264 1791064430 1791063780 1791063708 1791063660 1791063588 1791063347 1791063227 1791114551 1791114792 1791115273 1791115393 1791115514 1791115562 1791150812 1791150090 1791149969
Singapore 1.3521 103.8198 Asia/Singapore 2026 10 25 1 1 1 1792881996 1792903729 1792915640 1792919332 1792925462 1792926362 1792878519 1792877857 1792877783 1792877734 1792877660 1792877415 1792877292 1792928695 1792928941 1792929432 1792929555 1792929678 1792929727 1792964910 1792964172 1792964049
Singapore 1.3521 103.8198 Asia/Singapore 2026 11 1 1 1 1 1793486775 1793508498 1793520525 1793524127 1793530220 1793531129 1793483265 1793482596 1793482521 1793482472 1793482397 1793482149 1793482025 1793533485 1793533733 1793534230 1793534354 1793534478 1793534528 1793569660 1793568915 1793568791
Singapore 1.3521 103.8198 Asia/Singapore 2026 12 21 1 1 1 1797807673 1797829358 1797841665 1797844995 1797851043 1797852003 1797803963 1797803252 1797803173 1797803121 1797803042 1797802778 1797802646 1797854492 1797854754 1797855280 1797855412 1797855543 1797855596 1797890392 1797889603 1797889471
Singapore 1.3521 103.8198 Asia/Singapore 2027 2 8 1 1 1 1802042210 1802063930 1802075991 1802079570 1802085651 1802086562 1802038687 1802038014 1802037940 1802037890 1802037815 1802037566 1802037441 1802088923 1802089172 1802089669 1802089794 1802089918 1802089968 1802125093 1802124347 1802124223
NewYork 40.7128 -74.006 America/New_York 2026 2 18 1 0 0 1771415148 1771434593 1771445284 1771447935 1771454074 1771455265 1771410608 1771409754 1771409659 1771409596 1771409501 1771409185 1771409026 1771458301 1771458618 1771459252 1771459411 1771459569 1771459632 1771496932 1771495982 1771495824
NewYork 40.7128 -74.006 America/New_York 2026 3 8 1 0 1 1772968733 1772989604 1773001319 1773004217 1773010514 1773011678 1772964244 1772963382 1772963285 1772963221 1772963125 1772962804 1772962642 1773014693 1773015012 1773015652 1773015812 1773015973 1773016037 1773050547 1773049588 1773049427
NewYork 40.7128 -74.006 America/New_York 2026 3 29 1 0 1 1774781065 1774803643 1774816406 1774819643 1774826264 1774827435 1774776480 1774775574 1774775472 1774775404 1774775302 1774774960 1774774788 1774830530 1774830863 1774831536 1774831705 1774831875 1774831944 1774862772 1774861761 1774861590
NewYork 40.7128 -74.006 America/New_York 2026 4 5 1 0 1 1775385178 1775408320 1775421378 1775424740 1775431504 1775432687 1775380521 1775379590 1775379485 1775379415 1775379309 1775378956 1775378778 1775435836 1775436178 1775436869 1775437044 1775437219 1775437290 1775466812 1775465771 1775465595
NewYork 40.7128 -74.006 America/New_York 2026 6 21 1 1 1 1782033902 1782061074 1782075491 1782079935 1782088245 1782089654 1782027907 1782026481 1782026312 1782026197 1782026023 1782025419 1782025102 1782093748 1782094239 1782095279 1782095553 1782095835 1782095949 1782114322 1782112726 1782112438
NewYork 40.7128 -74.006 America/New_York 2026 10 4 1 0 1 1791111340 1791132280 1791143986 1791146887 1791153182 1791154344 1791106842 1791105977 1791105880 1791105816 1791105719 1791105396 1791105235 1791157353 1791157671 1791158310 1791158470 1791158630 1791158694 1791193304 1791192344 1791192183
NewYork 40.7128 -74.006 America/New_York 2026 10 25 1 0 1 1792927102 1792946404 1792956929 1792959551 1792965673 1792966869 1792922544 1792921688 1792921593 1792921529 1792921434 1792921117 1792920959 1792969909 1792970226 1792970860 1792971018 1792971176 1792971239 1793009006 1793008054 1793007896
NewYork 40.7128 -74.006 America/New_York 2026 11 1 1 0 1 1793532385 1793551176 1793561304 1793563844 1793569935 1793571149 1793527780 1793526921 1793526826 1793526762 1793526667 1793526349 1793526191 1793574218 1793574537 1793575173 1793575332 1793575490 1793575554 1793614242 1793613287 1793613128
NewYork 40.7128 -74.006 America/New_York 2026 12 21 1 1 1 1797855393 1797872051 1797880454 1797882669 1797888709 1797890038 1797850455 1797849560 1797849462 1797849396 1797849297 1797848969 1797848806 1797893313 1797893647 1797894311 1797894476 1797894641 1797894706 1797936885 1797935891 1797935727
NewYork 40.7128 -74.006 America/New_York 2027 2 8 1 0 0 1802087923 1802106610 1802116709 1802119238 1802125328 1802126545 1802083313 1802082454 1802082359 1802082295 1802082200 1802081883 1802081724 1802129622 1802129941 1802130579 1802130738 1802130897 1802130960 1802169651 1802168698 1802168539
London 51.5074 -0.1278 Europe/London 2026 2 18 1 0 1 1771398516 1771416864 1771426174 1771428621 1771435260 1771436727 1771392973 1771391932 1771391817 1771391739 1771391623 1771391237 1771391043 1771440427 1771440813 1771441586 1771441779 1771441972 1771442050 1771479262 1771478105 1771477912
London 51.5074 -0.1278 Europe/London 2026 3 8 1 0 0 1772951429 1772971876 1772982755 1772985521 1772992379 1772993799 1772945948 1772944881 1772944761 1772944682 1772944562 1772944160 1772943957 1772997483 1772997877 1772998669 1772998869 1772999069 1772999149 1773032212 1773031022 1773030821
London 51.5074 -0.1278 Europe/London 2026 3 29 1 0 1 1774762972 1774785916 1774798474 1774801640 1774808923 1774810358 1774757273 1774756097 1774755963 1774755874 1774755739 1774755284 1774755053 1774814224 1774814652 1774815525 1774815747 1774815972 1774816062 1774843516 1774842198 1774841972
London 51.5074 -0.1278 Europe/London 2026 4 5 1 1 1 1775366823 1775390593 1775403648 1775406955 1775414427 1775415884 1775360964 1775359724 1775359582 1775359486 1775359343 1775358856 1775358608 1775419871 1775420320 1775421241 1775421477 1775421716 1775421812 1775447203 1775445808 1775445567
London 51.5074 -0.1278 Europe/London 2026 6 21 1 1 1 1782013386 1782043340 1782059111 1782063595 1782073294 1782075274 1782000938 0 0 0 0 0 0 1782083095 1782085736 0 0 0 0 1782087358 0 0
London 51.5074 -0.1278 Europe/London 2026 10 4 1 0 1 1791093956 1791114553 1791125456 1791128234 1791135094 1791136509 1791088457 1791087382 1791087262 1791087181 1791087060 1791086655 1791086451 1791140184 1791140577 1791141367 1791141567 1791141766 1791141846 1791174959 1791173767 1791173566
London 51.5074 -0.1278 Europe/London 2026 10 25 1 0 1 1792910496 1792928675 1792937777 1792940191 1792946807 1792948279 1792904926 1792903883 1792903767 1792903690 1792903574 1792903187 1792902993 1792951982 1792952367 1792953138 1792953330 1792953523 1792953600 1792991421 1792990263 1792990070
London 51.5074 -0.1278 Europe/London 2026 11 1 1 0 1 1793516034 1793533445 1793541952 1793544251 1793550813 1793552319 1793510388 1793509344 1793509228 1793509151 1793509035 1793508649 1793508456 1793556065 1793556452 1793557224 1793557417 1793557609 1793557686 1793596881 1793595721 1793595528
London 51.5074 -0.1278 Europe/London 2026 12 21 1 1 1 1797840223 1797854314 1797860253 1797862030 1797868406 1797870145 1797833972 1797832881 1797832761 1797832681 1797832561 1797832164 1797831966 1797874247 1797874656 1797875466 1797875667 1797875867 1797875947 1797920402 1797919191 1797918992
London 51.5074 -0.1278 Europe/London 2027 2 8 1 0 0 1802071663 1802088879 1802097304 1802099580 1802106137 1802107652 1802066006 1802064963 1802064848 1802064770 1802064655 1802064270 1802064077 1802111414 1802111802 1802112575 1802112769 1802112962 1802113039 1802152313 1802151156 1802150963
Sydney -33.8688 151.2093 Australia/Sydney 2026 2 18 1 1 1 1771356768 1771380545 1771393738 1771397465 1771404288 1771405389 1771352397 1771351521 1771351422 1771351356 1771351257 1771350925 1771350758 1771408326 1771408645 1771409290 1771409452 1771409616 1771409681 1771438865 1771437894 1771437730
Sydney -33.8688 151.2093 Australia/Sydney 2026 3 8 1 1 1 1772912909 1772935561 1772948359 1772951742 1772958180 1772959249 1772908720 1772907899 1772907808 1772907746 1772907654 1772907346 1772907192 1772962058 1772962358 1772962963 1772963115 1772963268 1772963329 1772995176 1772994266 1772994114
Sydney -33.8688 151.2093 Australia/Sydney 2026 3 29 1 1 1 1774728288 1774749603 1774761723 1774764766 1774770887 1774771947 1774724185 1774723397 1774723310 1774723251 1774723163 1774722870 1774722724 1774774694 1774774984 1774775565 1774775711 1774775857 1774775915 1774810630 1774809756 1774809610
Sydney -33.8688 151.2093 Australia/Sydney 2026 4 5 1 1 1 1775333401 1775354279 1775366132 1775369079 1775375127 1775376191 1775329297 1775328514 1775328427 1775328369 1775328282 1775327991 1775327846 1775378937 1775379226 1775379804 1775379949 1775380094 1775380152 1775415740 1775414871 1775414726
Sydney -33.8688 151.2093 Australia/Sydney 2026 6 21 1 1 1 1781989197 1782007014 1782016554 1782018956 1782024831 1782026017 1781984739 1781983920 1781983830 1781983769 1781983679 1781983378 1781983228 1782028983 1782029289 1782029896 1782030047 1782030198 1782030258 1782071152 1782070243 1782070092
Sydney -33.8688 151.2093 Australia/Sydney 2026 10 4 1 1 1 1791055725 1791078240 1791091013 1791094370 1791100787 1791101856 1791051559 1791050744 1791050653 1791050592 1791050501 1791050196 1791050043 1791104664 1791104964 1791105568 1791105720 1791105872 1791105933 1791137871 1791136963 1791136811
Sydney -33.8688 151.2093 Australia/Sydney 2026 10 25 1 1 1 1792868549 1792892357 1792905584 1792909336 1792916197 1792917303 1792864179 1792863303 1792863204 1792863138 1792863039 1792862707 1792862539 1792920260 1792920581 1792921232 1792921396 1792921561 1792921627 1792950500 1792949521 1792949355
Sydney -33.8688 151.2093 Australia/Sydney 2026 11 1 1 1 1 1793472910 1793497125 1793510449 1793514341 1793521371 1793522496 1793468446 1793467542 1793467440 1793467371 1793467269 1793466924 1793466751 1793525520 1793525851 1793526522 1793526691 1793526862 1793526931 1793554774 1793553763 1793553591
Sydney -33.8688 151.2093 Australia/Sydney 2026 12 21 1 1 1 1797792038 1797817981 1797831479 1797836034 1797843924 1797845158 1797786988 1797785900 1797785775 1797785691 1797785565 1797785137 1797784918 1797848587 1797848975 1797849775 1797849981 1797850188 1797850272 1797873416 1797872203 1797871993
Sydney -33.8688 151.2093 Australia/Sydney 2027 2 8 1 1 1 1802028181 1802052557 1802065893 1802069826 1802076900 1802078028 1802023668 1802022750 1802022646 1802022577 1802022472 1802022121 1802021944 1802081065 1802081397 1802082072 1802082243 1802082415 1802082484 1802110142 1802109124 1802108952
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 2 18 1 1 1 1771374991 1771395627 1771407485 1771410475 1771416281 1771417253 1771371258 1771370553 1771370474 1771370422 1771370344 1771370083 1771369953 1771419752 1771420014 1771420537 1771420668 1771420798 1771420850 1771457621 1771456837 1771456707
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 3 8 1 1 1 1772929324 1772950642 1772962823 1772966038 1772971979 1772972934 1772925640 1772924939 1772924861 1772924809 1772924731 1772924471 1772924341 1772975405 1772975665 1772976185 1772976315 1772976446 1772976498 1773011987 1773011208 1773011078
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 3 29 1 1 1 1774742541 1774764683 1774777060 1774780621 1774786845 1774787801 1774738832 1774738118 1774738039 1774737986 1774737906 1774737641 1774737508 1774790295 1774790559 1774791088 1774791221 1774791354 1774791407 1774825171 1774824377 1774824244
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 4 5 1 1 1 1775346945 1775369359 1775381748 1775385445 1775391793 1775392755 1775343207 1775342485 1775342404 1775342351 1775342270 1775342001 1775341866 1775395270 1775395537 1775396073 1775396207 1775396341 1775396395 1775429546 1775428742 1775428607
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 6 21 1 1 1 1781997764 1782022099 1782034004 1782038865 1782046435 1782047502 1781993521 1781992666 1781992570 1781992506 1781992409 1781992084 1781991921 1782050365 1782050677 1782051308 1782051468 1782051628 1782051693 1782079934 1782078983 1782078822
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 10 4 1 1 1 1791071933 1791093319 1791105503 1791108735 1791114686 1791115641 1791068248 1791067545 1791067467 1791067415 1791067337 1791067077 1791066947 1791118109 1791118369 1791118889 1791119019 1791119149 1791119201 1791154667 1791153887 1791153757
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 10 25 1 1 1 1792886837 1792907438 1792919249 1792922225 1792928023 1792928997 1792883098 1792882391 1792882313 1792882261 1792882182 1792881921 1792881791 1792931499 1792931761 1792932285 1792932415 1792932546 1792932598 1792969522 1792968737 1792968606
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 11 1 1 1 1 1793491850 1793512207 1793523870 1793526778 1793532550 1793533534 1793488077 1793487367 1793487288 1793487235 1793487156 1793486894 1793486762 1793536058 1793536322 1793536848 1793536980 1793537111 1793537164 1793574505 1793573714 1793573583
Kolkata 22.5726 88.3639 Asia/Kolkata 2026 12 21 1 1 1 1797813714 1797833069 1797843999 1797846674 1797852424 1797853470 1797809733 1797808990 1797808908 1797808853 1797808771 1797808497 1797808361 1797856128 1797856405 1797856955 1797857093 1797857230 1797857285 1797896163 1797895338 1797895201
Kolkata 22.5726 88.3639 Asia/Kolkata 2027 2 8 1 1 1 1802047362 1802067640 1802079277 1802082168 1802087934 1802088922 1802043580 1802042867 1802042788 1802042736 1802042657 1802042394 1802042262 1802091452 1802091716 1802092244 1802092376 1802092508 1802092560 1802129954 1802129163 1802129032
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 2 18 1 1 1 1771376024 1771396357 1771407991 1771410870 1771416711 1771417727 1771372133 1771371399 1771371317 1771371263 1771371182 1771370910 1771370774 1771420331 1771420603 1771421148 1771421284 1771421420 1771421474 1771458486 1771457671 1771457535
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 3 8 1 1 1 1772930175 1772951371 1772963515 1772966616 1772972592 1772973589 1772926333 1772925600 1772925519 1772925465 1772925383 1772925111 1772924975 1772976166 1772976438 1772976981 1772977117 1772977253 1772977307 1773012669 1773011855 1773011719
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 3 29 1 1 1 1774743173 1774765412 1774777985 1774781418 1774787676 1774788675 1774739295 1774738545 1774738461 1774738405 1774738322 1774738042 1774737902 1774791285 1774791562 1774792118 1774792258 1774792398 1774792453 1774825623 1774824788 1774824648
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 4 5 1 1 1 1775347506 1775370088 1775382753 1775386313 1775392696 1775393701 1775343591 1775342830 1775342745 1775342688 1775342603 1775342319 1775342176 1775396338 1775396619 1775397183 1775397325 1775397467 1775397524 1775429919 1775429071 1775428929
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 6 21 1 1 1 1781997812 1782022829 1782035394 1782040144 1782047845 1782048975 1781993276 1781992340 1781992234 1781992163 1781992056 1781991697 1781991515 1782052043 1782052382 1782053072 1782053247 1782053423 1782053494 1782079689 1782078647 1782078470
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 10 4 1 1 1 1791072767 1791094049 1791106205 1791109322 1791115307 1791116303 1791068922 1791068188 1791068106 1791068052 1791067970 1791067698 1791067561 1791118877 1791119148 1791119691 1791119827 1791119963 1791120017 1791155351 1791154536 1791154400
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 10 25 1 1 1 1792887880 1792908168 1792919738 1792922602 1792928434 1792929452 1792883982 1792883246 1792883165 1792883110 1792883029 1792882757 1792882621 1792932059 1792932331 1792932876 1792933012 1792933148 1792933202 1792970416 1792969598 1792969462
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 11 1 1 1 1 1793492958 1793512937 1793524294 1793527089 1793532896 1793533925 1793489025 1793488286 1793488204 1793488149 1793488067 1793487794 1793487658 1793536554 1793536828 1793537376 1793537513 1793537649 1793537704 1793575461 1793574639 1793574502
Kathmandu 27.7172 85.324 Asia/Kathmandu 2026 12 21 1 1 1 1797815099 1797833799 1797844163 1797846714 1797852498 1797853597 1797810939 1797810167 1797810082 1797810025 1797809940 1797809656 1797809515 1797856372 1797856659 1797857230 1797857373 1797857515 1797857572 1797897369 1797896512 1797896370
Kathmandu 27.7172 85.324 Asia/Kathmandu 2027 2 8 1 1 1 1802048491 1802068370 1802079688 1802082466 1802088268 1802089300 1802044548 1802043808 1802043726 1802043671 1802043589 1802043315 1802043179 1802091936 1802092211 1802092760 1802092897 1802093034 1802093089 1802130913 1802130092 1802129955
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 2 18 1 1 1 1771359714 1771383571 1771396828 1771400537 1771407393 1771408509 1771355275 1771354382 1771354281 1771354214 1771354113 1771353773 1771353602 1771411493 1771411817 1771412474 1771412640 1771412806 1771412873 1771441746 1771440757 1771440589
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 3 8 1 1 1 1772915901 1772938587 1772951405 1772954771 1772961238 1772962321 1772911654 1772910820 1772910726 1772910664 1772910570 1772910257 1772910100 1772965169 1772965474 1772966089 1772966243 1772966398 1772966460 1772998113 1772997188 1772997033
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 3 29 1 1 1 1774731333 1774752628 1774764718 1774767744 1774773891 1774774964 1774727177 1774726379 1774726290 1774726231 1774726142 1774725845 1774725696 1774777746 1774778040 1774778630 1774778777 1774778925 1774778984 1774813626 1774812740 1774812592
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 4 5 1 1 1 1775336464 1775357304 1775369111 1775372040 1775378113 1775379191 1775332308 1775331515 1775331427 1775331368 1775331279 1775330985 1775330837 1775381971 1775382264 1775382850 1775382997 1775383144 1775383203 1775418754 1775417873 1775417726
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 6 21 1 1 1 1781992388 1782010040 1782019421 1782021796 1782027692 1782028897 1781987868 1781987039 1781986948 1781986887 1781986795 1781986491 1781986339 1782031903 1782032213 1782032827 1782032980 1782033133 1782033194 1782074281 1782073361 1782073208
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 10 4 1 1 1 1791058718 1791081265 1791094059 1791097400 1791103847 1791104929 1791054493 1791053666 1791053574 1791053512 1791053419 1791053109 1791052953 1791107777 1791108082 1791108696 1791108850 1791109005 1791109067 1791140803 1791139880 1791139725
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 10 25 1 1 1 1792871490 1792895382 1792908678 1792912414 1792919309 1792920432 1792867050 1792866156 1792866056 1792865989 1792865887 1792865548 1792865377 1792923437 1792923764 1792924427 1792924595 1792924763 1792924831 1792953368 1792952369 1792952200
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 11 1 1 1 1 1793475834 1793500151 1793513559 1793517433 1793524501 1793525642 1793471295 1793470371 1793470267 1793470197 1793470092 1793469740 1793469562 1793528719 1793529056 1793529741 1793529915 1793530090 1793530160 1793557620 1793556587 1793556411
Adelaide -34.9285 138.6007 Australia/Adelaide 2026 12 21 1 1 1 1797794891 1797821008 1797834655 1797839187 1797847126 1797848381 1797789727 1797788603 1797788474 1797788387 1797788255 1797787810 1797787582 1797851890 1797852290 1797853116 1797853329 1797853544 1797853631 1797876155 1797874902 1797874684
Adelaide -34.9285 138.6007 Australia/Adelaide 2027 2 8 1 1 1 1802031103 1802055583 1802069006 1802072920 1802080030 1802081175 1802026513 1802025574 1802025468 1802025397 1802025290 1802024931 1802024749 1802084264 1802084603 1802085292 1802085467 1802085642 1802085713 1802112990 1802111950 1802111773
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 2 18 1 1 1 1771388653 1771412412 1771425602 1771429321 1771436137 1771437238 1771384283 1771383407 1771383309 1771383243 1771383144 1771382812 1771382645 1771440174 1771440492 1771441137 1771441299 1771441462 1771441528 1771470751 1771469781 1771469617
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 3 8 1 1 1 1772944794 1772967424 1772980213 1772983589 1772990022 1772991090 1772940605 1772939784 1772939692 1772939631 1772939539 1772939231 1772939076 1772993900 1772994200 1772994805 1772994957 1772995109 1772995170 1773027061 1773026151 1773025998
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 3 29 1 0 1 1774760174 1774781465 1774793569 1774796607 1774802725 1774803785 1774756068 1774755281 1774755193 1774755135 1774755047 1774754754 1774754607 1774806533 1774806824 1774807406 1774807551 1774807697 1774807755 1774842514 1774841640 1774841493
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 4 5 1 0 1 1775365287 1775386141 1775397977 1775400918 1775406965 1775408030 1775361181 1775360398 1775360310 1775360252 1775360165 1775359874 1775359729 1775410777 1775411066 1775411645 1775411790 1775411935 1775411993 1775447624 1775446754 1775446609
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 6 21 1 1 1 1782021079 1782038887 1782048419 1782050820 1782056695 1782057882 1782016618 1782015798 1782015708 1782015647 1782015557 1782015256 1782015106 1782060851 1782061156 1782061764 1782061915 1782062066 1782062127 1782103031 1782102121 1782101970
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 10 4 1 0 1 1791087562 1791110101 1791122886 1791126249 1791132673 1791133743 1791083390 1791082574 1791082483 1791082422 1791082331 1791082025 1791081871 1791136555 1791136856 1791137461 1791137614 1791137766 1791137827 1791169702 1791168793 1791168640
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 10 25 1 1 1 1792900389 1792924223 1792937459 1792941218 1792948089 1792949197 1792896010 1792895132 1792895033 1792894967 1792894867 1792894534 1792894366 1792952160 1792952482 1792953134 1792953298 1792953464 1792953530 1792982332 1792981350 1792981184
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 11 1 1 1 1 1793504752 1793528993 1793542326 1793546224 1793553265 1793554392 1793500279 1793499372 1793499269 1793499201 1793499098 1793498753 1793498578 1793557422 1793557754 1793558427 1793558597 1793558768 1793558837 1793586607 1793585593 1793585420
CapeTown -33.9249 18.4241 Africa/Johannesburg 2026 12 21 1 1 1 1797823908 1797849860 1797863366 1797867920 1797875813 1797877048 1797818852 1797817762 1797817637 1797817553 1797817426 1797816997 1797816778 1797880481 1797880870 1797881671 1797881877 1797882085 1797882169 1797905281 1797904066 1797903855
CapeTown -33.9249 18.4241 Africa/Johannesburg 2027 2 8 1 1 1 1802060066 1802084426 1802097763 1802101688 1802108754 1802109882 1802055555 1802054636 1802054533 1802054463 1802054359 1802054009 1802053832 1802112918 1802113250 1802113924 1802114095 1802114267 1802114336 1802142028 1802141011 1802140838
Oslo 59.9139 10.7522 Europe/Oslo 2026 2 18 1 0 0 1771397202 1771414253 1771421951 1771424154 1771431367 1771433222 1771390280 1771388984 1771388839 1771388743 1771388598 1771388113 1771387869 1771437827 1771438307 1771439270 1771439511 1771439753 1771439850 1771476528 1771475086 1771474844
Oslo 59.9139 10.7522 Europe/Oslo 2026 3 8 1 0 1 1772949295 1772969265 1772979101 1772981749 1772989312 1772991077 1772942456 1772941089 1772940935 1772940831 1772940675 1772940151 1772939885 1772995682 1772996181 1772997196 1772997454 1772997714 1772997818 1773028670 1773027141 1773026880
Oslo 59.9139 10.7522 Europe/Oslo 2026 3 29 1 0 0 1774759905 1774783306 1774795464 1774798623 1774806795 1774808593 1774752551 1774750892 1774750697 1774750566 1774750367 1774749682 1774749326 1774813623 1774814211 1774815443 1774815765 1774816095 1774816229 1774838722 1774836840 1774836504
Oslo 59.9139 10.7522 Europe/Oslo 2026 4 5 1 0 1 1775363440 1775387982 1775400842 1775404174 1775412616 1775414460 1775355695 1775353819 1775353592 1775353438 1775353203 1775352378 1775351936 1775419793 1775420442 1775421835 1775422209 1775422595 1775422754 1775441847 1775439695 1775439295
Oslo 59.9139 10.7522 Europe/Oslo 2026 6 21 1 1 1 1782006825 1782040729 1782057627 1782062368 1782074631 1782078352 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
Oslo 59.9139 10.7522 Europe/Oslo 2026 10 4 1 0 0 1791091757 1791111942 1791121820 1791124486 1791132052 1791133811 1791084881 1791083498 1791083341 1791083236 1791083078 1791082545 1791082275 1791138400 1791138898 1791139910 1791140167 1791140426 1791140530 1791171432 1791169901 1791169640
Oslo 59.9139 10.7522 Europe/Oslo 2026 10 25 1 0 0 1792909247 1792926064 1792933489 1792935645 1792942819 1792944686 1792902278 1792900980 1792900835 1792900739 1792900593 1792900108 1792899865 1792949293 1792949771 1792950729 1792950969 1792951209 1792951305 1792988813 1792987371 1792987130
Oslo 59.9139 10.7522 Europe/Oslo 2026 11 1 1 0 0 1793515115 1793530834 1793537453 1793539434 1793546497 1793548432 1793508005 1793506710 1793506566 1793506470 1793506326 1793505846 1793505605 1793553114 1793553594 1793554550 1793554789 1793555028 1793555124 1793594535 1793593096 1793592856
Oslo 59.9139 10.7522 Europe/Oslo 2026 12 21 1 1 1 1797841083 1797851702 1797854846 1797855943 1797862321 1797864839 1797832660 1797831295 1797831145 1797831046 1797830897 1797830403 1797830157 1797870227 1797870744 1797871759 1797872009 1797872259 1797872358 1797919091 1797917575 1797917327
Oslo 59.9139 10.7522 Europe/Oslo 2027 2 8 1 0 0 1802070834 1802086267 1802092767 1802094711 1802101756 1802103710 1802063701 1802062409 1802062266 1802062170 1802062027 1802061548 1802061309 1802108420 1802108902 1802109861 1802110101 1802110341 1802110437 1802149973 1802148538 1802148299
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 2 18 1 0 0 1771405984 1771422099 1771428728 1771430738 1771438288 1771440457 1771397980 1771396484 1771396317 1771396205 1771396037 1771395474 1771395190 1771445764 1771446316 1771447428 1771447707 1771447988 1771448100 1771484199 1771482533 1771482252
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 3 8 1 0 0 1772957460 1772977111 1772986248 1772988812 1772996851 1772998883 1772949557 1772947937 1772947752 1772947627 1772947440 1772946804 1772946480 1773004211 1773004798 1773006002 1773006311 1773006623 1773006749 1773035733 1773033912 1773033597
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 3 29 1 0 0 1774767396 1774791151 1774803024 1774806193 1774815014 1774817099 1774758581 1774756347 1774756069 1774755880 1774755588 1774754538 1774753953 1774823177 1774823935 1774825594 1774826050 1774826526 1774826724 1774844679 1774842091 1774841588
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 4 5 1 0 1 1775370700 1775395827 1775408531 1775411901 1775421069 1775423230 1775361113 1775358186 1775357771 1775357477 1775357001 1775354794 0 1775429904 1775430818 1775432980 1775433640 1775434385 1775434717 1775447153 1775443588 1775442706
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 6 21 1 1 1 1782010513 1782048577 1782066151 1782071139 1782086638 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 10 4 1 0 0 1791099916 1791119787 1791128949 1791131530 1791139570 1791141592 1791091959 1791090313 1791090124 1791089997 1791089806 1791089157 1791088825 1791146898 1791147482 1791148681 1791148988 1791149298 1791149423 1791178549 1791176729 1791176414
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 10 25 1 0 0 1792918123 1792933910 1792940194 1792942137 1792949626 1792951817 1792910047 1792908549 1792908382 1792908270 1792908102 1792907538 1792907255 1792957130 1792957680 1792958782 1792959059 1792959337 1792959448 1792996609 1792994947 1792994667
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 11 1 1 0 0 1793524257 1793538681 1793544021 1793545735 1793553039 1793555342 1793515964 1793514475 1793514309 1793514198 1793514032 1793513478 1793513200 1793560764 1793561315 1793562414 1793562689 1793562964 1793563074 1793602519 1793600865 1793600588
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2026 12 21 1 1 1 1797852136 1797859552 1797860823 1797861315 1797866967 1797870523 1797841386 1797839801 1797839629 1797839514 1797839342 1797838773 1797838490 1797877114 1797877717 1797878896 1797879186 1797879474 1797879589 1797927816 1797926059 1797925772
Reykjavik 64.1466 -21.9426 Atlantic/Reykjavik 2027 2 8 1 0 0 1802080010 1802094114 1802099337 1802101008 1802108283 1802110613 1802071684 1802070200 1802070035 1802069925 1802069760 1802069208 1802068932 1802116073 1802116626 1802117729 1802118005 1802118281 1802118392 1802157930 1802156281 1802156005
Tromso 69.6492 18.9553 Europe/Oslo 2026 2 18 1 0 0 1771398055 1771412284 1771417078 1771418672 1771426604 1771429449 1771387855 1771385962 1771385748 1771385605 1771385390 1771384665 1771384297 1771436148 1771436844 1771438252 1771438608 1771438967 1771439111 1771474019 1771471904 1771471544
Tromso 69.6492 18.9553 Europe/Oslo 2026 3 8 1 0 0 1772948301 1772967297 1772975225 1772977608 1772986407 1772988963 1772938265 1772936064 1772935804 1772935629 1772935362 1772934440 1772933955 1772995747 1772996526 1772998161 1772998591 1772999032 1772999212 1773024359 1773021858 1773021406
Tromso 69.6492 18.9553 Europe/Oslo 2026 3 29 1 0 0 1774756968 1774781337 1774792696 1774795877 1774805852 1774808523 1774744308 0 0 0 0 0 0 1774817395 1774818901 0 0 0 0 1774830072 0 0
Tromso 69.6492 18.9553 Europe/Oslo 2026 4 5 1 0 0 1775359825 1775386013 1775398421 1775401857 1775412362 1775415197 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
Tromso 69.6492 18.9553 Europe/Oslo 2026 6 21 0 1 1 0 1782038760 1782057467 1782062996 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
Tromso 69.6492 18.9553 Europe/Oslo 2026 10 4 1 0 0 1791090632 1791109974 1791117969 1791120385 1791129202 1791131741 1791080481 1791078207 1791077936 1791077752 1791077473 1791076501 1791075986 1791138494 1791139269 1791140898 1791141327 1791141765 1791141944 1791167154 1791164652 1791164200
Tromso 69.6492 18.9553 Europe/Oslo 2026 10 25 1 0 0 1792910277 1792924095 1792928497 1792930003 1792937826 1792940718 1792899949 1792898054 1792897840 1792897698 1792897482 1792896759 1792896392 1792947427 1792948117 1792949507 1792949858 1792950211 1792950353 1792986565 1792984463 1792984107
Tromso 69.6492 18.9553 Europe/Oslo 2026 11 1 1 0 0 1793517027 1793528865 1793532086 1793533245 1793540625 1793543787 1793506226 1793504355 1793504146 1793504007 1793503797 1793503095 1793502741 1793550707 1793551397 1793552774 1793553120 1793553466 1793553604 1793592831 1793590752 1793590404
Tromso 69.6492 18.9553 Europe/Oslo 2026 12 21 0 1 1 0 1797849733 1797851637 1797852508 0 1797855177 1797833153 1797831116 1797830896 1797830751 1797830533 1797829813 1797829457 1797865523 1797866312 1797867832 1797868202 1797868568 1797868714 1797919583 1797917327 1797916963
Tromso 69.6492 18.9553 Europe/Oslo 2027 2 8 1 0 0 1802072990 1802084299 1802087335 1802088415 1802095685 1802098928 1802062080 1802060220 1802060013 1802059874 1802059667 1802058971 1802058622 1802105929 1802106622 1802108006 1802108353 1802108700 1802108839 1802148278 1802146210 1802145863
Anchorage 61.2181 -149.9003 America/Anchorage 2026 2 18 1 0 0 1771435945 1771452807 1771460251 1771462414 1771469736 1771471672 1771428733 1771427382 1771427231 1771427131 1771426979 1771426472 1771426218 1771476467 1771476967 1771477971 1771478223 1771478476 1771478577 1771514973 1771513469 1771513216
Anchorage 61.2181 -149.9003 America/Anchorage 2026 3 8 1 0 0 1772987862 1773007815 1773017502 1773020139 1773027848 1773029686 1772980729 1772979291 1772979128 1772979019 1772978854 1772978299 1772978017 1773034492 1773035016 1773036084 1773036356 1773036631 1773036741 1773066932 1773065321 1773065045
Anchorage 61.2181 -149.9003 America/Anchorage 2026 3 29 1 0 0 1774798283 1774821854 1774833977 1774837149 1774845520 1774847398 1774790524 1774788719 1774788505 1774788359 1774788139 1774787373 1774786969 1774852719 1774853352 1774854692 1774855047 1774855411 1774855560 1774876676 1774874619 1774874244
Anchorage 61.2181 -149.9003 America/Anchorage 2026 4 5 1 0 0 1775401755 1775426531 1775439390 1775442743 1775451406 1775453339 1775393514 1775391410 1775391149 1775390970 1775390696 1775389710 1775389163 1775459033 1775459746 1775461307 1775461735 1775462183 1775462368 1775479639 1775477204 1775476732
Anchorage 61.2181 -149.9003 America/Anchorage 2026 6 21 1 1 1 1782044418 1782079291 1782096386 1782101192 1782114162 1782118929 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
Anchorage 61.2181 -149.9003 America/Anchorage 2026 10 4 1 0 0 1791130464 1791150491 1791160113 1791162746 1791170438 1791172270 1791123297 1791121848 1791121683 1791121573 1791121407 1791120846 1791120561 1791177051 1791177572 1791178631 1791178901 1791179172 1791179281 1791209858 1791208255 1791207980
Anchorage 61.2181 -149.9003 America/Anchorage 2026 10 25 1 0 0 1792948156 1792964617 1792971665 1792973752 1792981015 1792982973 1792940877 1792939525 1792939374 1792939273 1792939122 1792938616 1792938362 1792987778 1792988276 1792989273 1792989523 1792989773 1792989874 1793027419 1793025917 1793025666
Anchorage 61.2181 -149.9003 America/Anchorage 2026 11 1 1 0 0 1793554095 1793569390 1793575594 1793577491 1793584626 1793586664 1793546655 1793545306 1793545156 1793545057 1793544907 1793544406 1793544155 1793591554 1793592053 1793593049 1793593298 1793593547 1793593646 1793633191 1793631693 1793631443
Anchorage 61.2181 -149.9003 America/Anchorage 2026 12 21 1 1 1 1797880459 1797890272 1797892880 1797893818 1797900086 1797902830 1797871479 1797870054 1797869898 1797869794 1797869639 1797869125 1797868869 1797908526 1797909065 1797910125 1797910386 1797910646 1797910750 1797957908 1797956327 1797956068
Anchorage 61.2181 -149.9003 America/Anchorage 2027 2 8 1 0 0 1802109687 1802124825 1802131009 1802132891 1802140021 1802142069 1802102244 1802100899 1802100750 1802100650 1802100501 1802100002 1802099753 1802146978 1802147478 1802148477 1802148727 1802148977 1802149077 1802188508 1802187014 1802186765
Suva -18.1416 178.4419 Pacific/Fiji 2026 2 18 1 1 1 1771351254 1771374010 1771385869 1771390067 1771396750 1771397700 1771347542 1771346822 1771346742 1771346688 1771346607 1771346339 1771346204 1771400190 1771400455 1771400987 1771401120 1771401254 1771401307 1771433973 1771433174 1771433041
Suva -18.1416 178.4419 Pacific/Fiji 2026 3 8 1 1 1 1772906820 1772929027 1772941132 1772944913 1772951218 1772952148 1772903204 1772902509 1772902432 1772902380 1772902303 1772902044 1772901915 1772954572 1772954828 1772955342 1772955471 1772955599 1772955651 1772989624 1772988853 1772988724
Suva -18.1416 178.4419 Pacific/Fiji 2026 3 29 1 1 1 1774721514 1774743068 1774755223 1774758617 1774764607 1774765534 1774717935 1774717252 1774717176 1774717126 1774717050 1774716797 1774716671 1774767932 1774768185 1774768690 1774768816 1774768942 1774768993 1774804347 1774803589 1774803462
Suva -18.1416 178.4419 Pacific/Fiji 2026 4 5 1 1 1 1775326403 1775347744 1775359863 1775363153 1775369071 1775370001 1775322816 1775322134 1775322059 1775322008 1775321932 1775321680 1775321553 1775372403 1775372656 1775373161 1775373287 1775373413 1775373464 1775409228 1775408470 1775408343
Suva -18.1416 178.4419 Pacific/Fiji 2026 6 21 1 1 1 1781980602 1782000477 1782011814 1782014601 1782020352 1782021364 1781976736 1781976011 1781975930 1781975877 1781975796 1781975529 1781975395 1782023949 1782024218 1782024756 1782024890 1782025024 1782025077 1782063149 1782062343 1782062209
Suva -18.1416 178.4419 Pacific/Fiji 2026 10 4 1 1 1 1791049571 1791071705 1791083834 1791087580 1791093856 1791094786 1791045966 1791045274 1791045197 1791045146 1791045069 1791044811 1791044683 1791097208 1791097465 1791097978 1791098107 1791098235 1791098287 1791132314 1791131544 1791131415
Suva -18.1416 178.4419 Pacific/Fiji 2026 10 25 1 1 1 1792863055 1792885821 1792897669 1792901893 1792908603 1792909556 1792859343 1792858623 1792858543 1792858489 1792858409 1792858140 1792858006 1792912055 1792912321 1792912855 1792912989 1792913123 1792913177 1792945701 1792944899 1792944764
Suva -18.1416 178.4419 Pacific/Fiji 2026 11 1 1 1 1 1793467624 1793490589 1793502293 1793506693 1793513569 1793514533 1793463863 1793463130 1793463049 1793462994 1793462912 1793462638 1793462501 1793517067 1793517337 1793517880 1793518017 1793518153 1793518208 1793550226 1793549410 1793549273
Suva -18.1416 178.4419 Pacific/Fiji 2026 12 21 1 1 1 1797787643 1797811443 1797823634 1797828095 1797835243 1797836271 1797783586 1797782781 1797782690 1797782630 1797782539 1797782235 1797782083 1797839005 1797839300 1797839896 1797840046 1797840196 1797840257 1797870015 1797869119 1797868968
Suva -18.1416 178.4419 Pacific/Fiji 2027 2 8 1 1 1 1802022974 1802046021 1802057667 1802062126 1802069053 1802070020 1802019187 1802018448 1802018365 1802018310 1802018227 1802017951 1802017812 1802072561 1802072833 1802073378 1802073515 1802073652 1802073707 1802105624 1802104805 1802104668
Apia -13.8333 -171.7667 Pacific/Apia 2026 2 18 1 1 1 1771349143 1771371660 1771382994 1771387410 1771394165 1771395094 1771345527 1771344829 1771344751 1771344699 1771344621 1771344361 1771344231 1771397519 1771397776 1771398292 1771398421 1771398550 1771398602 1771431950 1771431175 1771431046
Apia -13.8333 -171.7667 Pacific/Apia 2026 3 8 1 1 1 1772904573 1772926677 1772938452 1772942408 1772948769 1772949679 1772901042 1772900365 1772900290 1772900240 1772900164 1772899913 1772899787 1772952046 1772952296 1772952797 1772952922 1772953048 1772953098 1772987454 1772986703 1772986577
Apia -13.8333 -171.7667 Pacific/Apia 2026 3 29 1 1 1 1774719106 1774740719 1774752750 1774756286 1774762320 1774763227 1774715603 1774714935 1774714861 1774714812 1774714738 1774714490 1774714367 1774765575 1774765822 1774766316 1774766440 1774766563 1774766613 1774802007 1774801266 1774801142
Apia -13.8333 -171.7667 Pacific/Apia 2026 4 5 1 1 1 1775323942 1775345395 1775357453 1775360878 1775366837 1775367747 1775320430 1775319762 1775319688 1775319639 1775319564 1775319317 1775319194 1775370100 1775370348 1775370842 1775370966 1775371089 1775371139 1775406834 1775406091 1775405968
Apia -13.8333 -171.7667 Pacific/Apia 2026 6 21 1 1 1 1781977769 1781998127 1782009798 1782012703 1782018485 1782019473 1781973981 1781973268 1781973188 1781973136 1781973056 1781972793 1781972661 1782022007 1782022272 1782022801 1782022933 1782023065 1782023118 1782060395 1782059602 1782059470
Apia -13.8333 -171.7667 Pacific/Apia 2026 10 4 1 1 1 1791047308 1791069356 1791081171 1791085085 1791091416 1791092326 1791043786 1791043112 1791043037 1791042986 1791042911 1791042661 1791042536 1791094691 1791094941 1791095441 1791095566 1791095692 1791095742 1791130142 1791129391 1791129266
Apia -13.8333 -171.7667 Pacific/Apia 2026 10 25 1 1 1 1792860947 1792883472 1792894782 1792899225 1792906007 1792906938 1792857332 1792856634 1792856556 1792856504 1792856426 1792856167 1792856037 1792909370 1792909628 1792910146 1792910276 1792910405 1792910457 1792943697 1792942920 1792942790
Apia -13.8333 -171.7667 Pacific/Apia 2026 11 1 1 1 1 1793465566 1793488239 1793499457 1793504021 1793510924 1793511865 1793461905 1793461197 1793461118 1793461065 1793460986 1793460722 1793460590 1793514328 1793514590 1793515115 1793515247 1793515379 1793515432 1793548276 1793547487 1793547355
Apia -13.8333 -171.7667 Pacific/Apia 2026 12 21 1 1 1 1797785788 1797809092 1797821450 1797825586 1797832397 1797833396 1797781866 1797781095 1797781009 1797780952 1797780865 1797780576 1797780431 1797836036 1797836319 1797836889 1797837032 1797837176 1797837233 1797868295 1797867438 1797867294
Apia -13.8333 -171.7667 Pacific/Apia 2027 2 8 1 1 1 1802020934 1802043671 1802055001 1802059517 1802066396 1802067340 1802017251 1802016537 1802016457 1802016404 1802016325 1802016058 1802015925 1802069811 1802070074 1802070601 1802070733 1802070865 1802070918 1802103681 1802102889 1802102757
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 2 18 1 0 1 1771433986 1771454717 1771466629 1771469657 1771475464 1771476427 1771430288 1771429589 1771429511 1771429460 1771429382 1771429123 1771428994 1771478903 1771479162 1771479681 1771479810 1771479940 1771479991 1771516652 1771515876 1771515747
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 3 8 1 0 1 1772988354 1773009725 1773021911 1773025168 1773031114 1773032061 1772984703 1772984007 1772983930 1772983879 1772983801 1772983544 1772983415 1773034510 1773034768 1773035283 1773035412 1773035541 1773035593 1773071052 1773070279 1773070150
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 3 29 1 0 1 1774801619 1774823764 1774836081 1774839692 1774845927 1774846876 1774797943 1774797236 1774797157 1774797104 1774797026 1774796763 1774796631 1774849347 1774849609 1774850133 1774850264 1774850396 1774850448 1774884285 1774883498 1774883366
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 4 5 1 0 1 1775406041 1775428440 1775440748 1775444498 1775450859 1775451813 1775402336 1775401621 1775401541 1775401488 1775401408 1775401142 1775401008 1775454305 1775454569 1775455100 1775455233 1775455366 1775455419 1775488678 1775487882 1775487748
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 6 21 1 1 1 1782057024 1782081201 1782093200 1782097939 1782105378 1782106434 1782052840 1782052001 1782051906 1782051843 1782051748 1782051431 1782051270 1782109256 1782109562 1782110182 1782110339 1782110496 1782110559 1782139254 1782138320 1782138162
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 10 4 1 0 1 1791131014 1791152400 1791164570 1791167825 1791173768 1791174715 1791127361 1791126665 1791126588 1791126536 1791126459 1791126201 1791126072 1791177162 1791177419 1791177934 1791178063 1791178192 1791178243 1791213778 1791213005 1791212876
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 10 25 1 0 1 1792945875 1792966527 1792978372 1792981370 1792987163 1792988129 1792942165 1792941464 1792941386 1792941335 1792941257 1792940998 1792940868 1792990612 1792990872 1792991392 1792991522 1792991651 1792991703 1793028588 1793027808 1793027679
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 11 1 1 0 1 1793550875 1793571300 1793583011 1793585943 1793591710 1793592687 1793547132 1793546426 1793546348 1793546296 1793546217 1793545957 1793545827 1793595191 1793595453 1793595976 1793596107 1793596237 1793596289 1793633557 1793632773 1793632642
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2026 12 21 1 1 1 1797872675 1797892183 1797903237 1797905943 1797911691 1797912726 1797868730 1797867993 1797867911 1797867857 1797867775 1797867504 1797867368 1797915361 1797915635 1797916182 1797916318 1797916454 1797916509 1797955160 1797954341 1797954205
Honolulu 21.3069 -157.8583 Pacific/Honolulu 2027 2 8 1 0 1 1802106341 1802126735 1802138451 1802141378 1802147143 1802148121 1802102596 1802101889 1802101811 1802101759 1802101681 1802101420 1802101289 1802150627 1802150889 1802151412 1802151543 1802151674 1802151726 1802188971 1802188187 1802188057
"""
}
