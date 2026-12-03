import XCTest
@testable import FiveSkies

// Round D4 prayer fixes. Expected instants in this file come from the core audit's
// independent calculation (Astronomical Almanac low precision Sun, altitude found by
// bisection in continuous time), as seconds since 1970. They are not taken from the app.

/// One place on one day with the independent Asr for both schools.
private struct PrayerFixRow {
    let name: String
    let latitude: Double
    let longitude: Double
    let zone: TimeZone
    let year: Int
    let month: Int
    let day: Int
    let asrStandard: Double
    let asrHanafi: Double

    var place: Place {
        Place(
            coordinate: Coordinate(latitude: latitude, longitude: longitude),
            timeZone: zone,
            isFallback: false
        )
    }

    var noon: Date? {
        place.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    var label: String {
        "\(name) \(year)-\(month)-\(day)"
    }

    func asr(_ rule: AsrRule) -> Double {
        rule == .hanafi ? asrHanafi : asrStandard
    }

    /// Lines of: name latitude longitude zone year month day asrStandard asrHanafi.
    static func parse(_ text: String) -> [PrayerFixRow] {
        var rows: [PrayerFixRow] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ").map { String($0) }
            guard parts.count == 9,
                  let latitude = Double(parts[1]),
                  let longitude = Double(parts[2]),
                  let zone = TimeZone(identifier: parts[3]),
                  let year = Int(parts[4]),
                  let month = Int(parts[5]),
                  let day = Int(parts[6]),
                  let asrStandard = Double(parts[7]),
                  let asrHanafi = Double(parts[8])
            else { continue }
            rows.append(PrayerFixRow(
                name: parts[0],
                latitude: latitude,
                longitude: longitude,
                zone: zone,
                year: year,
                month: month,
                day: day,
                asrStandard: asrStandard,
                asrHanafi: asrHanafi
            ))
        }
        return rows
    }
}

private enum PrayerFixData {
    /// The audited places where Asr drifted: ten dates each.
    static let audited = """
NewYork 40.7128 -74.006 America/New_York 2026 2 18 1771445284 1771447935
NewYork 40.7128 -74.006 America/New_York 2026 3 8 1773001319 1773004217
NewYork 40.7128 -74.006 America/New_York 2026 3 29 1774816406 1774819643
NewYork 40.7128 -74.006 America/New_York 2026 4 5 1775421378 1775424740
NewYork 40.7128 -74.006 America/New_York 2026 6 21 1782075491 1782079935
NewYork 40.7128 -74.006 America/New_York 2026 10 4 1791143986 1791146887
NewYork 40.7128 -74.006 America/New_York 2026 10 25 1792956929 1792959551
NewYork 40.7128 -74.006 America/New_York 2026 11 1 1793561304 1793563844
NewYork 40.7128 -74.006 America/New_York 2026 12 21 1797880454 1797882669
NewYork 40.7128 -74.006 America/New_York 2027 2 8 1802116709 1802119238
London 51.5074 -0.1278 Europe/London 2026 2 18 1771426174 1771428621
London 51.5074 -0.1278 Europe/London 2026 3 8 1772982755 1772985521
London 51.5074 -0.1278 Europe/London 2026 3 29 1774798474 1774801640
London 51.5074 -0.1278 Europe/London 2026 4 5 1775403648 1775406955
London 51.5074 -0.1278 Europe/London 2026 6 21 1782059111 1782063595
London 51.5074 -0.1278 Europe/London 2026 10 4 1791125456 1791128234
London 51.5074 -0.1278 Europe/London 2026 10 25 1792937777 1792940191
London 51.5074 -0.1278 Europe/London 2026 11 1 1793541952 1793544251
London 51.5074 -0.1278 Europe/London 2026 12 21 1797860253 1797862030
London 51.5074 -0.1278 Europe/London 2027 2 8 1802097304 1802099580
Anchorage 61.2181 -149.9003 America/Anchorage 2026 2 18 1771460251 1771462414
Anchorage 61.2181 -149.9003 America/Anchorage 2026 3 8 1773017502 1773020139
Anchorage 61.2181 -149.9003 America/Anchorage 2026 3 29 1774833977 1774837149
Anchorage 61.2181 -149.9003 America/Anchorage 2026 4 5 1775439390 1775442743
Anchorage 61.2181 -149.9003 America/Anchorage 2026 6 21 1782096386 1782101192
Anchorage 61.2181 -149.9003 America/Anchorage 2026 10 4 1791160113 1791162746
Anchorage 61.2181 -149.9003 America/Anchorage 2026 10 25 1792971665 1792973752
Anchorage 61.2181 -149.9003 America/Anchorage 2026 11 1 1793575594 1793577491
Anchorage 61.2181 -149.9003 America/Anchorage 2026 12 21 1797892880 1797893818
Anchorage 61.2181 -149.9003 America/Anchorage 2027 2 8 1802131009 1802132891
"""

    /// Five cities on the equinoxes and solstices of 2026, for the regression tests.
    static let regression = """
NewYork 40.7128 -74.006 America/New_York 2026 3 20 1774038546 1774041631
NewYork 40.7128 -74.006 America/New_York 2026 6 21 1782075491 1782079935
NewYork 40.7128 -74.006 America/New_York 2026 9 23 1790194371 1790197440
NewYork 40.7128 -74.006 America/New_York 2026 12 21 1797880454 1797882669
Makkah 21.4225 39.8262 Asia/Riyadh 2026 3 20 1774011182 1774014617
Makkah 21.4225 39.8262 Asia/Riyadh 2026 6 21 1782045741 1782050490
Makkah 21.4225 39.8262 Asia/Riyadh 2026 9 23 1790167061 1790170492
Makkah 21.4225 39.8262 Asia/Riyadh 2026 12 21 1797855765 1797858469
Jakarta -6.2088 106.8456 Asia/Jakarta 2026 3 20 1773994229 1773998275
Jakarta -6.2088 106.8456 Asia/Jakarta 2026 6 21 1782029779 1782032926
Jakarta -6.2088 106.8456 Asia/Jakarta 2026 9 23 1790150134 1790154174
Jakarta -6.2088 106.8456 Asia/Jakarta 2026 12 21 1797841074 1797844752
Cairo 30.0444 31.2357 Africa/Cairo 2026 3 20 1774013390 1774016627
Cairo 30.0444 31.2357 Africa/Cairo 2026 6 21 1782048743 1782053407
Cairo 30.0444 31.2357 Africa/Cairo 2026 9 23 1790169259 1790172490
Cairo 30.0444 31.2357 Africa/Cairo 2026 12 21 1797856858 1797859353
Istanbul 41.0082 28.9784 Europe/Istanbul 2026 3 20 1774013813 1774016890
Istanbul 41.0082 28.9784 Europe/Istanbul 2026 6 21 1782050809 1782055251
Istanbul 41.0082 28.9784 Europe/Istanbul 2026 9 23 1790169666 1790172737
Istanbul 41.0082 28.9784 Europe/Istanbul 2026 12 21 1797855674 1797857880
"""
}

final class PrayerFixTests: XCTestCase {
    private static let audited = PrayerFixRow.parse(PrayerFixData.audited)
    private static let regression = PrayerFixRow.parse(PrayerFixData.regression)

    private func makePlace(_ latitude: Double, _ longitude: Double, _ zone: String) throws -> Place {
        Place(
            coordinate: Coordinate(latitude: latitude, longitude: longitude),
            timeZone: try XCTUnwrap(TimeZone(identifier: zone)),
            isFallback: false
        )
    }

    private func localNoon(_ place: Place, _ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try XCTUnwrap(place.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
    }

    private func londonPlace() throws -> Place {
        try makePlace(51.5074, -0.1278, "Europe/London")
    }

    private func tromsoPlace() throws -> Place {
        try makePlace(69.6492, 18.9553, "Europe/Oslo")
    }

    private func service(_ method: PrayerCalculationMethod, _ rule: AsrRule = .standard) -> PrayerTimesService {
        PrayerTimesService().applying(method: method, asrRule: rule)
    }

    func testTablesLoad() {
        XCTAssertEqual(Self.audited.count, 30)
        XCTAssertEqual(Self.regression.count, 20)
    }

    // MARK: - 1. Asr

    /// New York, London and Anchorage, both schools: Asr before rounding is within 30 seconds
    /// of the independent calculation, and the shown minute is the nearest one.
    func testAsrMatchesTheIndependentCalculationForBothSchools() throws {
        var checked = 0
        for row in Self.audited {
            let noon = try XCTUnwrap(row.noon)
            for rule in AsrRule.allCases {
                let configured = service(.muslimWorldLeague, rule)
                let exact = try XCTUnwrap(configured.unroundedAsr(for: row.place, on: noon), row.label)
                XCTAssertEqual(exact.timeIntervalSince1970, row.asr(rule), accuracy: 30, "\(row.label) \(rule.rawValue)")
                let day = try XCTUnwrap(configured.prayerDay(for: row.place, on: noon), row.label)
                XCTAssertEqual(day.asr.timeIntervalSince1970, row.asr(rule), accuracy: 32, "shown \(row.label) \(rule.rawValue)")
                XCTAssertEqual(day.asr.timeIntervalSince(exact), 0, accuracy: 32, "rounding \(row.label)")
                checked += 1
            }
        }
        XCTAssertEqual(checked, 60)
    }

    /// A method that adds its own minutes to Asr (Dubai adds three) keeps them.
    func testAsrKeepsTheMethodsOwnMinutes() throws {
        for row in Self.audited {
            let noon = try XCTUnwrap(row.noon)
            for rule in AsrRule.allCases {
                let exact = try XCTUnwrap(service(.dubai, rule).unroundedAsr(for: row.place, on: noon), row.label)
                XCTAssertEqual(exact.timeIntervalSince1970, row.asr(rule) + 180, accuracy: 30, "\(row.label) \(rule.rawValue)")
            }
        }
    }

    /// The Asr altitude uses the shadow rule: one object length for standard, two for Hanafi.
    func testAsrAltitudeFollowsTheShadowRule() {
        // At the equator on an equinox the noon shadow is nothing.
        XCTAssertEqual(SolarPosition.asrAltitude(latitude: 0, declination: 0, shadowFactor: 1), 45, accuracy: 0.0001)
        XCTAssertEqual(SolarPosition.asrAltitude(latitude: 0, declination: 0, shadowFactor: 2), 26.5651, accuracy: 0.0001)
        // Where the noon Sun stands at 45 degrees the noon shadow is one object length.
        XCTAssertEqual(SolarPosition.asrAltitude(latitude: 45, declination: 0, shadowFactor: 1), 26.5651, accuracy: 0.0001)
    }

    // MARK: - 7. Regression: five cities on the solstices and equinoxes

    /// For every method and both Asr rules, nothing but Asr differs from the library's own
    /// answer, and Asr moves by one minute at most.
    func testFiveCitiesAreUnchangedExceptForAsr() throws {
        var checked = 0
        for row in Self.regression {
            let noon = try XCTUnwrap(row.noon)
            for method in PrayerCalculationMethod.allCases {
                for rule in AsrRule.allCases {
                    let configured = service(method, rule)
                    let tag = "\(row.label) \(method.rawValue) \(rule.rawValue)"
                    let day = try XCTUnwrap(configured.prayerDay(for: row.place, on: noon), tag)
                    let library = try XCTUnwrap(configured.libraryPrayerDay(for: row.place, on: noon), tag)
                    XCTAssertEqual(day.fajr, library.fajr, "fajr \(tag)")
                    XCTAssertEqual(day.sunrise, library.sunrise, "sunrise \(tag)")
                    XCTAssertEqual(day.dhuhr, library.dhuhr, "dhuhr \(tag)")
                    XCTAssertEqual(day.maghrib, library.maghrib, "maghrib \(tag)")
                    XCTAssertEqual(day.isha, library.isha, "isha \(tag)")
                    XCTAssertEqual(day.tomorrowFajr, library.tomorrowFajr, "next fajr \(tag)")
                    XCTAssertEqual(day.asr.timeIntervalSince(library.asr), 0, accuracy: 60.5, "asr \(tag)")
                    checked += 1
                }
            }
        }
        XCTAssertEqual(checked, 20 * PrayerCalculationMethod.allCases.count * 2)
    }

    /// The corrected Asr in those cities is within 30 seconds of the independent calculation.
    func testFiveCitiesAsrMatchesTheIndependentCalculation() throws {
        for row in Self.regression {
            let noon = try XCTUnwrap(row.noon)
            for rule in AsrRule.allCases {
                let exact = try XCTUnwrap(service(.muslimWorldLeague, rule).unroundedAsr(for: row.place, on: noon), row.label)
                XCTAssertEqual(exact.timeIntervalSince1970, row.asr(rule), accuracy: 30, "\(row.label) \(rule.rawValue)")
            }
        }
    }

    /// The high latitude choice changes nothing in New York.
    func testHighLatitudeChoiceChangesNothingBelow48Degrees() throws {
        let newYork = try makePlace(40.7128, -74.0060, "America/New_York")
        let base = service(.muslimWorldLeague)
        for (month, day) in [(3, 20), (6, 21), (9, 23), (12, 21)] {
            let noon = try localNoon(newYork, 2026, month, day)
            let automatic = try XCTUnwrap(base.prayerDay(for: newYork, on: noon))
            for choice in [HighLatitudeSetting.middleOfNight, .angleOnly] {
                let other = base.applying(highLatitude: choice, polarFallback: .off).prayerDay(for: newYork, on: noon)
                XCTAssertEqual(other, automatic, "\(choice.rawValue) \(month)")
            }
        }
    }

    // MARK: - 5. High latitudes

    /// London, 20 April 2026, Muslim World League. The 18 degree Fajr (03:41) and the
    /// 17 degree Isha (22:11) exist, so Automatic shows them.
    func testLondonInAprilFollowsTheAngleInAutomatic() throws {
        let london = try londonPlace()
        let noon = try localNoon(london, 2026, 4, 20)
        let day = try XCTUnwrap(service(.muslimWorldLeague).prayerDay(for: london, on: noon))
        XCTAssertEqual(day.fajr.timeIntervalSince1970, 1_776_652_853, accuracy: 60)
        XCTAssertEqual(day.isha.timeIntervalSince1970, 1_776_719_445, accuracy: 60)
        XCTAssertEqual(london.calendar.component(.hour, from: day.fajr), 3)
        XCTAssertEqual(london.calendar.component(.minute, from: day.fajr), 41)
    }

    /// The same day with "One seventh of the night" chosen gives the capped times the app
    /// used to show for everyone above 48 degrees (04:31 and 21:29).
    func testLondonInAprilWithOneSeventhChosen() throws {
        let london = try londonPlace()
        let noon = try localNoon(london, 2026, 4, 20)
        let seventh = service(.muslimWorldLeague).applying(highLatitude: .seventhOfNight, polarFallback: .off)
        let day = try XCTUnwrap(seventh.prayerDay(for: london, on: noon))
        XCTAssertEqual(day.fajr.timeIntervalSince1970, 1_776_655_860, accuracy: 60)
        XCTAssertEqual(day.isha.timeIntervalSince1970, 1_776_716_940, accuracy: 60)
        // The other choices keep the angle on this day.
        let automatic = try XCTUnwrap(service(.muslimWorldLeague).prayerDay(for: london, on: noon))
        for choice in [HighLatitudeSetting.middleOfNight, .twilightAngle, .angleOnly] {
            let other = service(.muslimWorldLeague).applying(highLatitude: choice, polarFallback: .off)
            XCTAssertEqual(other.prayerDay(for: london, on: noon), automatic, choice.rawValue)
        }
    }

    /// London, 21 June: the sky never reaches 18 or 17 degrees. Automatic falls back to a
    /// seventh of the night; each other choice gives its own answer; "None" gives a reason.
    func testLondonAtMidsummerUsesTheChosenRule() throws {
        let london = try londonPlace()
        let noon = try localNoon(london, 2026, 6, 21)
        let base = service(.muslimWorldLeague)
        let automatic = try XCTUnwrap(base.prayerDay(for: london, on: noon))
        let seventh = try XCTUnwrap(base.applying(highLatitude: .seventhOfNight, polarFallback: .off).prayerDay(for: london, on: noon))
        let middle = try XCTUnwrap(base.applying(highLatitude: .middleOfNight, polarFallback: .off).prayerDay(for: london, on: noon))
        let portion = try XCTUnwrap(base.applying(highLatitude: .twilightAngle, polarFallback: .off).prayerDay(for: london, on: noon))

        XCTAssertEqual(automatic.fajr, seventh.fajr)
        XCTAssertEqual(automatic.isha, seventh.isha)
        XCTAssertEqual(automatic.sunrise.timeIntervalSince(automatic.fajr), automatic.isha.timeIntervalSince(automatic.maghrib), accuracy: 180)
        // Middle of the night is the earliest Fajr and the latest Isha; the portion sits between.
        XCTAssertLessThan(middle.fajr, portion.fajr)
        XCTAssertLessThan(portion.fajr, seventh.fajr)
        XCTAssertGreaterThan(middle.isha, portion.isha)
        XCTAssertGreaterThan(portion.isha, seventh.isha)
        // Sunrise, Dhuhr, Asr and Maghrib do not depend on the choice.
        for other in [seventh, middle, portion] {
            XCTAssertEqual(other.sunrise, automatic.sunrise)
            XCTAssertEqual(other.dhuhr, automatic.dhuhr)
            XCTAssertEqual(other.asr, automatic.asr)
            XCTAssertEqual(other.maghrib, automatic.maghrib)
        }

        let none = base.applying(highLatitude: .angleOnly, polarFallback: .off).prayerDayOutcome(for: london, on: noon)
        XCTAssertNil(none.day)
        XCTAssertEqual(none.reason, .twilightDoesNotEnd)
        XCTAssertNil(none.substituteLatitude)
    }

    /// The Moonsighting Committee method has its own rule; the choice does not touch it.
    func testMoonsightingMethodIgnoresTheChoice() throws {
        let london = try londonPlace()
        let noon = try localNoon(london, 2026, 6, 21)
        let base = service(.moonsightingCommittee)
        let library = try XCTUnwrap(base.libraryPrayerDay(for: london, on: noon))
        for choice in HighLatitudeSetting.allCases {
            let day = try XCTUnwrap(base.applying(highLatitude: choice, polarFallback: .off).prayerDay(for: london, on: noon), choice.rawValue)
            XCTAssertEqual(day.fajr, library.fajr, choice.rawValue)
            XCTAssertEqual(day.isha, library.isha, choice.rawValue)
        }
    }

    func testWhetherTheSunReachesATwilightAngle() throws {
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let june = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 6, day: 21)))
        let december = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21)))
        XCTAssertEqual(SolarPosition.declination(at: june), 23.44, accuracy: 0.02)
        XCTAssertEqual(SolarPosition.declination(at: december), -23.44, accuracy: 0.02)
        // London in June: the Sun gets about 15 degrees under the horizon, no further.
        XCTAssertFalse(SolarPosition.sunGoesBelow(-18, latitude: 51.5074, around: june))
        XCTAssertTrue(SolarPosition.sunGoesBelow(-12, latitude: 51.5074, around: june))
        XCTAssertTrue(SolarPosition.sunGoesBelow(-18, latitude: 51.5074, around: december))
        XCTAssertTrue(SolarPosition.sunGoesBelow(-18, latitude: 40.7128, around: june))
        // The south mirrors the north half a year later.
        XCTAssertFalse(SolarPosition.sunGoesBelow(-18, latitude: -51.5074, around: december))
    }

    // MARK: - 5c. Polar day and polar night

    func testPolarDayAndNightGiveAReasonNotBlankTimes() throws {
        let tromso = try tromsoPlace()
        let base = PrayerTimesService()

        let summer = base.prayerDayOutcome(for: tromso, on: try localNoon(tromso, 2026, 6, 21))
        XCTAssertNil(summer.day)
        XCTAssertEqual(summer.reason, .sunDoesNotSet)
        XCTAssertNil(summer.substituteLatitude)

        let winter = base.prayerDayOutcome(for: tromso, on: try localNoon(tromso, 2026, 12, 21))
        XCTAssertNil(winter.day)
        XCTAssertEqual(winter.reason, .sunDoesNotRise)

        // Without the fallback the old entry point still gives nothing.
        XCTAssertNil(base.prayerDay(for: tromso, on: try localNoon(tromso, 2026, 6, 21)))

        // A day with a sunrise and a sunset has times and no reason.
        let spring = base.prayerDayOutcome(for: tromso, on: try localNoon(tromso, 2026, 3, 20))
        XCTAssertNotNil(spring.day)
        XCTAssertNil(spring.reason)
        XCTAssertNil(spring.substituteLatitude)
    }

    func testPolarMessagesAreClear() {
        XCTAssertTrue(PrayerTimesUnavailable.sunDoesNotSet.message.hasPrefix("The sun does not set here today."))
        XCTAssertTrue(PrayerTimesUnavailable.sunDoesNotRise.message.hasPrefix("The sun does not rise here today."))
        for reason in [PrayerTimesUnavailable.sunDoesNotSet, .sunDoesNotRise, .twilightDoesNotEnd, .notCalculable] {
            XCTAssertTrue(reason.message.contains("local mosque"), reason.rawValue)
        }
    }

    /// The fallback is used only when chosen, is labelled, and equals the times at 48.5 degrees
    /// on the same longitude.
    func testNearestLatitudeFallbackIsExplicitAndLabelled() throws {
        let tromso = try tromsoPlace()
        let chosen = PrayerTimesService().applying(highLatitude: .automatic, polarFallback: .nearestLatitude)
        let stand = try makePlace(PolarFallback.latitude, 18.9553, "Europe/Oslo")
        for (month, day, reason) in [(6, 21, PrayerTimesUnavailable.sunDoesNotSet), (12, 21, PrayerTimesUnavailable.sunDoesNotRise)] {
            let noon = try localNoon(tromso, 2026, month, day)
            let outcome = chosen.prayerDayOutcome(for: tromso, on: noon)
            let times = try XCTUnwrap(outcome.day, "month \(month)")
            XCTAssertEqual(outcome.reason, reason)
            XCTAssertEqual(outcome.substituteLatitude, 48.5)
            XCTAssertEqual(times, PrayerTimesService().prayerDay(for: stand, on: noon))
            XCTAssertTrue(tromso.calendar.isDate(times.dhuhr, inSameDayAs: noon))
        }
        // On a normal day the fallback is not used.
        let spring = chosen.prayerDayOutcome(for: tromso, on: try localNoon(tromso, 2026, 3, 20))
        XCTAssertNil(spring.substituteLatitude)
        XCTAssertEqual(spring.day, PrayerTimesService().prayerDay(for: tromso, on: try localNoon(tromso, 2026, 3, 20)))
    }

    func testFallbackInTheSouthUsesTheSouthernLatitude() throws {
        let station = try makePlace(-70, 0, "UTC")
        let noon = try localNoon(station, 2026, 12, 21)
        XCTAssertEqual(PrayerTimesService().prayerDayOutcome(for: station, on: noon).reason, .sunDoesNotSet)
        let chosen = PrayerTimesService().applying(highLatitude: .automatic, polarFallback: .nearestLatitude)
        let outcome = chosen.prayerDayOutcome(for: station, on: noon)
        XCTAssertNotNil(outcome.day)
        XCTAssertEqual(outcome.substituteLatitude, -48.5)
    }

    // MARK: - 2. Isha after local midnight

    private struct LateIsha {
        let name: String
        let latitude: Double
        let longitude: Double
        let zone: String
        let method: PrayerCalculationMethod
    }

    /// 21 June 2026: Isha begins after midnight in each of these.
    private static let lateIsha: [LateIsha] = [
        LateIsha(name: "Reykjavik", latitude: 64.1466, longitude: -21.9426, zone: "Atlantic/Reykjavik", method: .northAmerica),
        LateIsha(name: "Anchorage", latitude: 61.2181, longitude: -149.9003, zone: "America/Anchorage", method: .northAmerica),
        LateIsha(name: "Zurich", latitude: 47.3769, longitude: 8.5417, zone: "Europe/Zurich", method: .muslimWorldLeague)
    ]

    func testIshaAfterMidnightStaysWithItsDay() throws {
        for item in Self.lateIsha {
            let place = try makePlace(item.latitude, item.longitude, item.zone)
            let calendar = place.calendar
            let configured = service(item.method)
            let noon = try localNoon(place, 2026, 6, 21)
            let nextNoon = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: noon))
            let evening = try XCTUnwrap(configured.prayerDay(for: place, on: noon), item.name)
            XCTAssertTrue(calendar.isDate(evening.isha, inSameDayAs: nextNoon), "\(item.name): Isha is not after midnight")
            XCTAssertLessThan(evening.isha, evening.tomorrowFajr, item.name)

            // Five minutes before that Isha, after midnight: the evening's day is still shown.
            let before = evening.isha.addingTimeInterval(-5 * 60)
            XCTAssertTrue(calendar.isDate(before, inSameDayAs: nextNoon), item.name)
            let shown = try XCTUnwrap(configured.prayerDay(for: place, on: before), item.name)
            XCTAssertEqual(shown, evening, item.name)
            XCTAssertEqual(shown.nextPrayer(after: before), UpcomingPrayer(prayer: .isha, time: evening.isha), item.name)
            XCTAssertEqual(shown.currentPrayer(at: before), .maghrib, item.name)
            XCTAssertEqual(
                PrayerArrivalMonitor.nextArrival(after: before, day: shown, tomorrow: nil),
                PrayerArrival(prayer: .isha, time: evening.isha),
                item.name
            )

            // One minute after it: the new day, with Isha as the current prayer and Fajr next.
            let after = evening.isha.addingTimeInterval(60)
            let later = try XCTUnwrap(configured.prayerDay(for: place, on: after), item.name)
            XCTAssertEqual(later.fajr, evening.tomorrowFajr, item.name)
            XCTAssertEqual(later.currentPrayer(at: after), .isha, item.name)
            XCTAssertEqual(later.nextPrayer(after: after), UpcomingPrayer(prayer: .fajr, time: evening.tomorrowFajr), item.name)
            XCTAssertEqual(later, configured.prayerDay(for: place, on: nextNoon), item.name)
        }
    }

    /// What the notification planner should read: the day still open comes first, then the
    /// calendar days, so the Isha five minutes away is planned.
    func testPrayerDaysForPlanningKeepTheLateIsha() throws {
        for item in Self.lateIsha {
            let place = try makePlace(item.latitude, item.longitude, item.zone)
            let configured = service(item.method)
            let noon = try localNoon(place, 2026, 6, 21)
            let evening = try XCTUnwrap(configured.prayerDay(for: place, on: noon), item.name)
            let now = evening.isha.addingTimeInterval(-5 * 60)

            let days = configured.prayerDays(for: place, from: now, count: 2)
            XCTAssertEqual(days.count, 3, item.name)
            XCTAssertEqual(days.first, evening, item.name)
            XCTAssertEqual(days.map { $0.fajr }, days.map { $0.fajr }.sorted(), item.name)
            XCTAssertEqual(Set(days.map { $0.fajr }).count, days.count, item.name)
            if days.count == 3 {
                XCTAssertEqual(days[1].fajr, evening.tomorrowFajr, item.name)
                XCTAssertEqual(days[2].fajr, days[1].tomorrowFajr, item.name)
            }

            var modes: [Prayer: AlertMode] = [:]
            for prayer in Prayer.allCases {
                modes[prayer] = .sound
            }
            let preferences = AlertPreferences(modes: modes, reminderMinutesBefore: 0)
            let plan = NotificationPlan.make(days: days, preferences: preferences, now: now, calendar: place.calendar)
            XCTAssertTrue(plan.contains { $0.fireDate == evening.isha }, "\(item.name): the late Isha is not planned")
            XCTAssertEqual(Set(plan.map { $0.id }).count, plan.count, item.name)

            // At noon no earlier day is open: exactly the days asked for.
            let fromNoon = configured.prayerDays(for: place, from: noon, count: 2)
            XCTAssertEqual(fromNoon.count, 2, item.name)
            XCTAssertEqual(fromNoon.first, evening, item.name)
            XCTAssertEqual(configured.daySchedules(for: place, from: noon, count: 2).map { $0.day }, fromNoon, item.name)
        }
        XCTAssertTrue(service(.northAmerica).prayerDays(for: Place.makkahFallback, from: Date(timeIntervalSince1970: 1_800_000_000), count: 0).isEmpty)
    }

    func testDayInEffectWithFixedTimes() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func at(_ hours: Double) -> Date { base.addingTimeInterval(hours * 3600) }
        // Yesterday's Isha is half an hour after midnight (hour 24.5); today's Fajr is at hour 26.5.
        let yesterday = PrayerDay(
            fajr: at(2.5), sunrise: at(3), dhuhr: at(13.5), asr: at(18),
            maghrib: at(24.1), isha: at(24.5), tomorrowFajr: at(26.5)
        )
        let today = PrayerDay(
            fajr: at(26.5), sunrise: at(27), dhuhr: at(37.5), asr: at(42),
            maghrib: at(48.1), isha: at(48.5), tomorrowFajr: at(50.5)
        )
        XCTAssertTrue(PrayerDay.previousDayIsOpen(at: at(24.2), calendarDay: today, previousDay: yesterday))
        XCTAssertEqual(PrayerDay.inEffect(at: at(24.2), calendarDay: today, previousDay: yesterday), yesterday)
        // At Isha itself and after it the new day is in effect.
        XCTAssertEqual(PrayerDay.inEffect(at: at(24.5), calendarDay: today, previousDay: yesterday), today)
        XCTAssertEqual(PrayerDay.inEffect(at: at(25), calendarDay: today, previousDay: yesterday), today)
        XCTAssertEqual(PrayerDay.inEffect(at: at(30), calendarDay: today, previousDay: yesterday), today)
        XCTAssertEqual(PrayerDay.inEffect(at: at(24.2), calendarDay: today, previousDay: nil), today)

        // An ordinary night: Isha was before midnight, so the new day is in effect from midnight.
        let ordinary = PrayerDay(
            fajr: at(5), sunrise: at(6.5), dhuhr: at(12), asr: at(15.5),
            maghrib: at(18), isha: at(19.5), tomorrowFajr: at(29)
        )
        let following = PrayerDay(
            fajr: at(29), sunrise: at(30.5), dhuhr: at(36), asr: at(39.5),
            maghrib: at(42), isha: at(43.5), tomorrowFajr: at(53)
        )
        XCTAssertFalse(PrayerDay.previousDayIsOpen(at: at(24.5), calendarDay: following, previousDay: ordinary))
        XCTAssertEqual(PrayerDay.inEffect(at: at(24.5), calendarDay: following, previousDay: ordinary), following)
    }

    // MARK: - 3. Umm al-Qura in Ramadan

    private func ishaGapMinutes(
        _ configured: PrayerTimesService,
        _ year: Int,
        _ month: Int,
        _ day: Int
    ) throws -> Double {
        let place = Place.makkahFallback
        let times = try XCTUnwrap(configured.prayerDay(for: place, on: try localNoon(place, year, month, day)))
        return times.isha.timeIntervalSince(times.maghrib) / 60
    }

    /// Ramadan 1447 runs from 18 February to 19 March 2026 in the Umm al-Qura calendar, and
    /// Ramadan 1448 from 8 February to 8 March 2027.
    func testUmmAlQuraIshaOnTheBoundaryDaysOfRamadan() throws {
        let configured = service(.ummAlQura)
        XCTAssertEqual(try ishaGapMinutes(configured, 2026, 2, 17), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2026, 2, 18), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2026, 3, 19), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2026, 3, 20), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2027, 2, 7), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2027, 2, 8), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2027, 3, 8), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2027, 3, 9), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(configured, 2026, 6, 21), 90, accuracy: 0.1)
        XCTAssertEqual(PrayerTimesService.ummAlQuraIshaMinutes, 90)
        XCTAssertEqual(PrayerTimesService.ummAlQuraRamadanIshaMinutes, 120)
    }

    /// Makkah, 18 February 2026: the audit expected Isha at 20:20, two hours after sunset.
    func testUmmAlQuraIshaInMakkahOnTheFirstOfRamadan() throws {
        let place = Place.makkahFallback
        let day = try XCTUnwrap(service(.ummAlQura).prayerDay(for: place, on: try localNoon(place, 2026, 2, 18)))
        XCTAssertEqual(day.isha.timeIntervalSince1970, 1_771_427_997 + 7200, accuracy: 60)
        XCTAssertEqual(place.calendar.component(.hour, from: day.isha), 20)
        XCTAssertEqual(place.calendar.component(.minute, from: day.isha), 20)
    }

    /// The user's Hijri adjustment moves the boundary with the app's Hijri date.
    func testUmmAlQuraIshaFollowsTheHijriAdjustment() throws {
        let early = service(.ummAlQura).applying(hijriAdjustment: 1)
        XCTAssertEqual(try ishaGapMinutes(early, 2026, 2, 16), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(early, 2026, 2, 17), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(early, 2026, 3, 18), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(early, 2026, 3, 19), 90, accuracy: 0.1)
        let late = service(.ummAlQura).applying(hijriAdjustment: -1)
        XCTAssertEqual(try ishaGapMinutes(late, 2026, 2, 18), 90, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(late, 2026, 2, 19), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(late, 2026, 3, 20), 120, accuracy: 0.1)
        XCTAssertEqual(try ishaGapMinutes(late, 2026, 3, 21), 90, accuracy: 0.1)
    }

    /// Only the Umm al-Qura method changes in Ramadan. Qatar also uses 90 minutes and keeps it.
    func testOtherMethodsDoNotChangeInRamadan() throws {
        XCTAssertEqual(try ishaGapMinutes(service(.qatar), 2026, 2, 18), 90, accuracy: 0.1)
        let place = Place.makkahFallback
        let noon = try localNoon(place, 2026, 2, 18)
        for method in PrayerCalculationMethod.allCases where method != .ummAlQura {
            let configured = service(method)
            let day = try XCTUnwrap(configured.prayerDay(for: place, on: noon), method.rawValue)
            let library = try XCTUnwrap(configured.libraryPrayerDay(for: place, on: noon), method.rawValue)
            XCTAssertEqual(day.isha, library.isha, method.rawValue)
        }
    }

    // MARK: - 4. Places across the date line

    private struct DateLineCase {
        let name: String
        let latitude: Double
        let longitude: Double
        let zone: String
        let month: Int
        /// Independent solar noon on the 21st of `month`, 2026, in the place's own day.
        let transit: Double
    }

    private static let dateLine: [DateLineCase] = [
        DateLineCase(name: "Apia", latitude: -13.8333, longitude: -171.7667, zone: "Pacific/Apia", month: 6, transit: 1_781_998_127),
        DateLineCase(name: "Apia", latitude: -13.8333, longitude: -171.7667, zone: "Pacific/Apia", month: 12, transit: 1_797_809_092),
        DateLineCase(name: "Nukualofa", latitude: -21.1394, longitude: -175.2018, zone: "Pacific/Tongatapu", month: 6, transit: 1_781_998_951),
        DateLineCase(name: "Nukualofa", latitude: -21.1394, longitude: -175.2018, zone: "Pacific/Tongatapu", month: 12, transit: 1_797_809_917),
        DateLineCase(name: "Kiritimati", latitude: 1.8721, longitude: -157.4278, zone: "Pacific/Kiritimati", month: 6, transit: 1_781_994_685),
        DateLineCase(name: "Kiritimati", latitude: 1.8721, longitude: -157.4278, zone: "Pacific/Kiritimati", month: 12, transit: 1_797_805_650)
    ]

    /// Samoa, Tonga and Kiritimati: the times are those of the calendar date in the place's own
    /// zone. Muslim World League adds one minute to Dhuhr.
    func testTimesAcrossTheDateLineFallOnTheLocalDate() throws {
        for item in Self.dateLine {
            let place = try makePlace(item.latitude, item.longitude, item.zone)
            let calendar = place.calendar
            let noon = try localNoon(place, 2026, item.month, 21)
            let tag = "\(item.name) \(item.month)"
            let day = try XCTUnwrap(service(.muslimWorldLeague).prayerDay(for: place, on: noon), tag)
            for time in [day.fajr, day.sunrise, day.dhuhr, day.asr, day.maghrib, day.isha] {
                XCTAssertTrue(calendar.isDate(time, inSameDayAs: noon), "\(tag): \(time) is on another local day")
            }
            XCTAssertEqual(day.dhuhr.timeIntervalSince1970, item.transit + 60, accuracy: 60, tag)
            let ordered = [day.fajr, day.sunrise, day.dhuhr, day.asr, day.maghrib, day.isha, day.tomorrowFajr]
            for (earlier, later) in zip(ordered, ordered.dropFirst()) {
                XCTAssertLessThan(earlier, later, tag)
            }
            let nextNoon = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: noon))
            XCTAssertTrue(calendar.isDate(day.tomorrowFajr, inSameDayAs: nextNoon), tag)

            // Any hour of that local date gives the same day.
            let early = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: item.month, day: 21, hour: 0, minute: 30)))
            let late = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: item.month, day: 21, hour: 23, minute: 30)))
            XCTAssertEqual(service(.muslimWorldLeague).prayerDay(for: place, on: early), day, tag)
            XCTAssertEqual(service(.muslimWorldLeague).prayerDay(for: place, on: late), day, tag)
        }
    }

    /// Fiji and Hawaii sit next to the date line on the ordinary side: nothing but Asr changes.
    func testPlacesNearTheDateLineThatWereRightStayRight() throws {
        let places = [
            try makePlace(-18.1416, 178.4419, "Pacific/Fiji"),
            try makePlace(21.3069, -157.8583, "Pacific/Honolulu")
        ]
        for place in places {
            for month in [6, 12] {
                let noon = try localNoon(place, 2026, month, 21)
                let configured = service(.muslimWorldLeague)
                let day = try XCTUnwrap(configured.prayerDay(for: place, on: noon))
                let library = try XCTUnwrap(configured.libraryPrayerDay(for: place, on: noon))
                XCTAssertEqual(day.fajr, library.fajr)
                XCTAssertEqual(day.dhuhr, library.dhuhr)
                XCTAssertEqual(day.maghrib, library.maghrib)
                XCTAssertEqual(day.isha, library.isha)
                XCTAssertEqual(day.asr.timeIntervalSince(library.asr), 0, accuracy: 60.5)
                XCTAssertTrue(place.calendar.isDate(day.dhuhr, inSameDayAs: noon))
            }
        }
    }

    // MARK: - Night times and the setting models

    func testNightTimesComeFromMaghribAndTheNextFajr() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func at(_ hours: Double) -> Date { base.addingTimeInterval(hours * 3600) }
        let day = PrayerDay(
            fajr: at(5), sunrise: at(6.5), dhuhr: at(12), asr: at(15.5),
            maghrib: at(18), isha: at(19.5), tomorrowFajr: at(30)
        )
        let schedule = DaySchedule.make(day: day)
        XCTAssertEqual(schedule.day, day)
        XCTAssertEqual(schedule.middleOfNight, at(24))
        XCTAssertEqual(schedule.lastThirdOfNight, at(26))
        XCTAssertEqual(schedule.discouraged.count, 3)
    }

    func testHighLatitudeSettingModel() throws {
        XCTAssertEqual(HighLatitudeSetting.allCases.map { $0.displayName }, [
            "Automatic",
            "Middle of the night",
            "One seventh of the night",
            "Angle based twilight portion",
            "None"
        ])
        XCTAssertEqual(HighLatitudeSetting.defaultSetting, .automatic)
        XCTAssertEqual(PolarFallback.defaultSetting, .off)
        XCTAssertEqual(PolarFallback.latitude, 48.5)
        XCTAssertEqual(PrayerTimesService().highLatitude, .automatic)
        XCTAssertEqual(PrayerTimesService().polarFallback, .off)
        for choice in HighLatitudeSetting.allCases {
            XCTAssertFalse(choice.summary.isEmpty)
            XCTAssertEqual(HighLatitudeSetting(rawValue: choice.rawValue), choice)
        }

        let suite = "PrayerFixTests.settings"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        XCTAssertEqual(HighLatitudeSetting.stored(in: defaults), .automatic)
        XCTAssertEqual(PolarFallback.stored(in: defaults), .off)
        defaults.set(HighLatitudeSetting.seventhOfNight.rawValue, forKey: HighLatitudeSetting.storageKey)
        defaults.set(PolarFallback.nearestLatitude.rawValue, forKey: PolarFallback.storageKey)
        XCTAssertEqual(HighLatitudeSetting.stored(in: defaults), .seventhOfNight)
        XCTAssertEqual(PolarFallback.stored(in: defaults), .nearestLatitude)
        defaults.set("something else", forKey: HighLatitudeSetting.storageKey)
        XCTAssertEqual(HighLatitudeSetting.stored(in: defaults), .automatic)
        defaults.removePersistentDomain(forName: suite)
    }

    /// The choices travel with the service through every "applying" step.
    func testChoicesSurviveApplyingOtherSettings() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Oslo"))
        let configured = PrayerTimesService()
            .applying(highLatitude: .twilightAngle, polarFallback: .nearestLatitude)
            .applying(hijriAdjustment: 1)
            .applying(method: .karachi, asrRule: .hanafi)
            .inTimeZone(zone)
        XCTAssertEqual(configured.highLatitude, .twilightAngle)
        XCTAssertEqual(configured.polarFallback, .nearestLatitude)
        XCTAssertEqual(configured.hijriAdjustment, 1)
        XCTAssertEqual(configured.timeZone, zone)
    }
}
