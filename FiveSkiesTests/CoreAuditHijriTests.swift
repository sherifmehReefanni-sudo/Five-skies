import XCTest
@testable import FiveSkies

/// Core audit, round D4: the Hijri date against published Umm al-Qura dates for 1446 to 1448.
final class CoreAuditHijriTests: XCTestCase {
    private struct MonthStart {
        let hijriYear: Int
        let hijriMonth: Int
        let year: Int
        let month: Int
        let day: Int
    }

    private func riyadh() throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0, in zone: TimeZone) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func assertStarts(_ starts: [MonthStart], file: StaticString = #filePath, line: UInt = #line) throws {
        let zone = try riyadh()
        let math = HijriCalendarMath(timeZone: zone, locale: Locale(identifier: "en_US_POSIX"))
        for start in starts {
            let label = "\(start.hijriYear)-\(start.hijriMonth)"
            let first = try date(start.year, start.month, start.day, in: zone)
            let parts = math.hijriComponents(for: first)
            XCTAssertEqual(parts.year, start.hijriYear, "year of \(label)", file: file, line: line)
            XCTAssertEqual(parts.month, start.hijriMonth, "month of \(label)", file: file, line: line)
            XCTAssertEqual(parts.day, 1, "day of \(label)", file: file, line: line)

            let before = first.addingTimeInterval(-24 * 3600)
            let previous = math.hijriComponents(for: before)
            let expectedPrevious = start.hijriMonth == 1 ? 12 : start.hijriMonth - 1
            XCTAssertEqual(previous.month, expectedPrevious, "month before \(label)", file: file, line: line)
            XCTAssertTrue(previous.day == 29 || previous.day == 30, "last day before \(label)", file: file, line: line)
        }
    }

    /// Checked against R.H. van Gent's table of principal days in the Umm al-Qura calendar
    /// (Utrecht University): 1 Muharram, 1 Ramadan, 1 Shawwal, and 10 Dhu al-Hijjah worked
    /// back to the first of that month.
    func testPrincipalDaysMatchThePublishedUmmAlQuraCalendar() throws {
        try assertStarts([
            MonthStart(hijriYear: 1446, hijriMonth: 1, year: 2024, month: 7, day: 7),
            MonthStart(hijriYear: 1446, hijriMonth: 9, year: 2025, month: 3, day: 1),
            MonthStart(hijriYear: 1446, hijriMonth: 10, year: 2025, month: 3, day: 30),
            MonthStart(hijriYear: 1446, hijriMonth: 12, year: 2025, month: 5, day: 28),
            MonthStart(hijriYear: 1447, hijriMonth: 1, year: 2025, month: 6, day: 26),
            MonthStart(hijriYear: 1447, hijriMonth: 9, year: 2026, month: 2, day: 18),
            MonthStart(hijriYear: 1447, hijriMonth: 10, year: 2026, month: 3, day: 20),
            MonthStart(hijriYear: 1447, hijriMonth: 12, year: 2026, month: 5, day: 18),
            MonthStart(hijriYear: 1448, hijriMonth: 1, year: 2026, month: 6, day: 16),
            MonthStart(hijriYear: 1448, hijriMonth: 9, year: 2027, month: 2, day: 8),
            MonthStart(hijriYear: 1448, hijriMonth: 10, year: 2027, month: 3, day: 9),
            MonthStart(hijriYear: 1448, hijriMonth: 12, year: 2027, month: 5, day: 7)
        ])
    }

    /// The other month starts. UNVERIFIED against a primary source: these come from the
    /// open source "hijridate" Umm al-Qura table, which agrees with the published table on
    /// every principal day above.
    func testOtherMonthStartsFor1446To1448() throws {
        try assertStarts([
            MonthStart(hijriYear: 1446, hijriMonth: 2, year: 2024, month: 8, day: 5),
            MonthStart(hijriYear: 1446, hijriMonth: 3, year: 2024, month: 9, day: 4),
            MonthStart(hijriYear: 1446, hijriMonth: 4, year: 2024, month: 10, day: 4),
            MonthStart(hijriYear: 1446, hijriMonth: 5, year: 2024, month: 11, day: 3),
            MonthStart(hijriYear: 1446, hijriMonth: 6, year: 2024, month: 12, day: 2),
            MonthStart(hijriYear: 1446, hijriMonth: 7, year: 2025, month: 1, day: 1),
            MonthStart(hijriYear: 1446, hijriMonth: 8, year: 2025, month: 1, day: 31),
            MonthStart(hijriYear: 1446, hijriMonth: 11, year: 2025, month: 4, day: 29),
            MonthStart(hijriYear: 1447, hijriMonth: 2, year: 2025, month: 7, day: 26),
            MonthStart(hijriYear: 1447, hijriMonth: 3, year: 2025, month: 8, day: 24),
            MonthStart(hijriYear: 1447, hijriMonth: 4, year: 2025, month: 9, day: 23),
            MonthStart(hijriYear: 1447, hijriMonth: 5, year: 2025, month: 10, day: 23),
            MonthStart(hijriYear: 1447, hijriMonth: 6, year: 2025, month: 11, day: 22),
            MonthStart(hijriYear: 1447, hijriMonth: 7, year: 2025, month: 12, day: 21),
            MonthStart(hijriYear: 1447, hijriMonth: 8, year: 2026, month: 1, day: 20),
            MonthStart(hijriYear: 1447, hijriMonth: 11, year: 2026, month: 4, day: 18),
            MonthStart(hijriYear: 1448, hijriMonth: 2, year: 2026, month: 7, day: 15),
            MonthStart(hijriYear: 1448, hijriMonth: 3, year: 2026, month: 8, day: 14),
            MonthStart(hijriYear: 1448, hijriMonth: 4, year: 2026, month: 9, day: 12),
            MonthStart(hijriYear: 1448, hijriMonth: 5, year: 2026, month: 10, day: 12),
            MonthStart(hijriYear: 1448, hijriMonth: 6, year: 2026, month: 11, day: 11),
            MonthStart(hijriYear: 1448, hijriMonth: 7, year: 2026, month: 12, day: 10),
            MonthStart(hijriYear: 1448, hijriMonth: 8, year: 2027, month: 1, day: 9),
            MonthStart(hijriYear: 1448, hijriMonth: 11, year: 2027, month: 4, day: 8),
            MonthStart(hijriYear: 1449, hijriMonth: 1, year: 2027, month: 6, day: 6)
        ])
    }

    /// Pins the app's rule: the Hijri day changes at local midnight, not at sunset.
    func testHijriDayChangesAtLocalMidnightNotAtSunset() throws {
        let zone = try riyadh()
        let math = HijriCalendarMath(timeZone: zone, locale: Locale(identifier: "en_US_POSIX"))
        // The evening before 1 Ramadan 1447, well after sunset in Makkah.
        let evening = math.hijriComponents(for: try date(2026, 2, 17, hour: 21, in: zone))
        XCTAssertEqual(evening.month, 8)
        XCTAssertEqual(evening.day, 29)
        let lateNight = math.hijriComponents(for: try date(2026, 2, 17, hour: 23, minute: 59, in: zone))
        XCTAssertEqual(lateNight.month, 8)
        let afterMidnight = math.hijriComponents(for: try date(2026, 2, 18, hour: 0, minute: 1, in: zone))
        XCTAssertEqual(afterMidnight.month, 9)
        XCTAssertEqual(afterMidnight.day, 1)

        let ramadan = RamadanCalendar(timeZone: zone)
        XCTAssertFalse(ramadan.isRamadan(try date(2026, 2, 17, hour: 21, in: zone)))
        XCTAssertEqual(ramadan.dayOfRamadan(on: try date(2026, 2, 18, hour: 0, minute: 1, in: zone)), 1)
        // The last evening of Ramadan 1447 still counts as Ramadan until midnight.
        XCTAssertEqual(ramadan.dayOfRamadan(on: try date(2026, 3, 19, hour: 23, in: zone)), 30)
        XCTAssertNil(ramadan.dayOfRamadan(on: try date(2026, 3, 20, hour: 0, minute: 1, in: zone)))
    }

    /// The Hijri day follows the Gregorian day of the zone it is asked in.
    func testTheSameMomentCanBeTwoHijriDaysAcrossTheDateLine() throws {
        let honolulu = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        let kiritimati = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
        // 00:30 on Feb 18 in Honolulu is 00:30 on Feb 19 in Kiritimati.
        let moment = try date(2026, 2, 18, hour: 0, minute: 30, in: honolulu)
        XCTAssertEqual(RamadanCalendar(timeZone: honolulu).dayOfRamadan(on: moment), 1)
        XCTAssertEqual(RamadanCalendar(timeZone: kiritimati).dayOfRamadan(on: moment), 2)
    }

    func testAdjustmentMovesTheDayByWholeDays() throws {
        let zone = try riyadh()
        let dayBefore = try date(2026, 2, 17, in: zone)
        let first = try date(2026, 2, 18, in: zone)
        XCTAssertEqual(DayCardRules(timeZone: zone, hijriAdjustment: 0).hijriDay(for: first), HijriDay(year: 1447, month: 9, day: 1))
        XCTAssertEqual(DayCardRules(timeZone: zone, hijriAdjustment: 1).hijriDay(for: dayBefore), HijriDay(year: 1447, month: 9, day: 1))
        XCTAssertEqual(DayCardRules(timeZone: zone, hijriAdjustment: -1).hijriDay(for: first), HijriDay(year: 1447, month: 8, day: 29))
        XCTAssertEqual(DayCardRules(timeZone: zone, hijriAdjustment: -2).hijriDay(for: first), HijriDay(year: 1447, month: 8, day: 28))
        // Out of range values are clamped to two days.
        XCTAssertEqual(DayCardRules(timeZone: zone, hijriAdjustment: 9).hijriAdjustment, 2)
    }

    func testDayCardsOnTheMainDaysOf1447() throws {
        let zone = try riyadh()
        let rules = DayCardRules(timeZone: zone)
        let fitr = rules.allCards(for: try date(2026, 3, 20, in: zone)).map { $0.kind }
        XCTAssertTrue(fitr.contains(.eidAlFitr))
        XCTAssertFalse(fitr.contains(.ramadan))
        let arafah = rules.allCards(for: try date(2026, 5, 26, in: zone)).map { $0.kind }
        XCTAssertTrue(arafah.contains(.dayOfArafah))
        let adha = rules.allCards(for: try date(2026, 5, 27, in: zone)).map { $0.kind }
        XCTAssertTrue(adha.contains(.eidAlAdha))
        let lastFast = rules.allCards(for: try date(2026, 3, 19, in: zone)).map { $0.kind }
        XCTAssertTrue(lastFast.contains(.ramadan))
    }

    func testNextRamadanFromToday() throws {
        let zone = try riyadh()
        let calendar = RamadanCalendar(timeZone: zone)
        let upcoming = try XCTUnwrap(calendar.nextRamadan(after: try date(2026, 12, 3, in: zone)))
        XCTAssertEqual(upcoming.hijriYear, 1448)
        XCTAssertEqual(upcoming.daysAway, 67)
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = zone
        let parts = gregorian.dateComponents([.year, .month, .day], from: upcoming.start)
        XCTAssertEqual(parts.year, 2027)
        XCTAssertEqual(parts.month, 2)
        XCTAssertEqual(parts.day, 8)
    }
}
