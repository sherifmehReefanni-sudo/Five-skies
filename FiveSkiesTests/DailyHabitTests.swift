import XCTest
@testable import FiveSkies

/// The daily reading habit: days, streaks with one rest day a week, the new plan kinds, gentle
/// pacing, the portion as surahs and ayahs, the pass-the-end trackers and the one reminder.
/// Every date is built in a named time zone, never the machine's own.
final class DailyHabitTests: XCTestCase {
    private var newYork: Calendar!
    private var tokyo: Calendar!
    private var losAngeles: Calendar!
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        newYork = try calendar("America/New_York")
        tokyo = try calendar("Asia/Tokyo")
        losAngeles = try calendar("America/Los_Angeles")
        suiteName = "DailyHabitTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        newYork = nil
        tokyo = nil
        losAngeles = nil
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var fixed = Calendar(identifier: .gregorian)
        fixed.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return fixed
    }

    /// A local time in the given calendar's time zone.
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9, _ minute: Int = 0, in zone: Calendar? = nil) -> Date {
        let used = zone ?? newYork ?? Calendar(identifier: .gregorian)
        guard let value = used.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) else {
            XCTFail("Bad date")
            return Date()
        }
        return value
    }

    private func june(_ day: Int) -> DayStamp {
        DayStamp(year: 2026, month: 6, day: day)
    }

    private func june(_ days: [Int]) -> Set<DayStamp> {
        Set(days.map { june($0) })
    }

    /// Three small suras on five pages. Every ayah is four plain test words.
    /// Sura 1: 4 ayahs. Sura 2: 10 ayahs. Sura 3: 3 ayahs.
    /// Pages start at 1:1, 2:1, 2:6, 3:1 and 3:3.
    private func makeData() -> QuranData {
        let counts = [4, 10, 3]
        var first = 0
        var suras: [Sura] = []
        var ayahs: [[Ayah]] = []
        for (offset, count) in counts.enumerated() {
            let number = offset + 1
            suras.append(
                Sura(
                    number: number,
                    arabicName: "",
                    transliteratedName: "Test \(number)",
                    englishName: "Test",
                    revelation: .meccan,
                    ayahCount: count,
                    firstAyahIndex: first
                )
            )
            ayahs.append((1...count).map { Ayah(sura: number, number: $0, text: "w w w w") })
            first += count
        }
        let pages = [
            AyahRef(sura: 1, aya: 1), AyahRef(sura: 2, aya: 1), AyahRef(sura: 2, aya: 6),
            AyahRef(sura: 3, aya: 1), AyahRef(sura: 3, aya: 3)
        ]
        return QuranData(suras: suras, ayahsBySura: ayahs, juzStarts: [pages[0]], pageStarts: pages, sajdas: [])
    }

    // MARK: - Days

    func testDayStampRoundTrips() {
        let day = DayStamp(year: 2026, month: 12, day: 3)
        XCTAssertEqual(day.value, 20_261_203)
        XCTAssertEqual(DayStamp(value: 20_261_203), day)
        XCTAssertEqual(DayStamp(ordinal: day.ordinal), day)
        XCTAssertEqual(DayStamp(year: 1970, month: 1, day: 1).ordinal, 0)
        XCTAssertEqual(day.adding(days: 29), DayStamp(year: 2027, month: 1, day: 1))
        XCTAssertEqual(DayStamp(year: 2028, month: 2, day: 28).adding(days: 1), DayStamp(year: 2028, month: 2, day: 29))
        XCTAssertEqual(DayStamp(year: 2027, month: 2, day: 28).adding(days: 1), DayStamp(year: 2027, month: 3, day: 1))
        XCTAssertNil(DayStamp(value: 20_270_230))
        XCTAssertNil(DayStamp(value: 20_271_301))
        XCTAssertNil(DayStamp(value: 0))
        XCTAssertNil(DayStamp(value: -5))
        XCTAssertLessThan(DayStamp(year: 2026, month: 12, day: 31), DayStamp(year: 2027, month: 1, day: 1))
    }

    func testDayStampMatchesTheCalendarForManyDays() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let start = try XCTUnwrap(utc.date(from: DateComponents(year: 2023, month: 12, day: 25, hour: 12)))
        for offset in stride(from: 0, to: 1600, by: 1) {
            let moment = try XCTUnwrap(utc.date(byAdding: .day, value: offset, to: start))
            let parts = utc.dateComponents([.year, .month, .day, .weekday], from: moment)
            let stamp = DayStamp(date: moment, calendar: utc)
            XCTAssertEqual(stamp.year, parts.year)
            XCTAssertEqual(stamp.month, parts.month)
            XCTAssertEqual(stamp.day, parts.day)
            XCTAssertEqual(stamp.weekday, parts.weekday, "weekday of \(stamp.value)")
            XCTAssertEqual(DayStamp(ordinal: stamp.ordinal), stamp)
        }
    }

    func testTheDayChangesAtLocalMidnight() {
        XCTAssertEqual(DayStamp(date: date(2026, 6, 1, 23, 59), calendar: newYork).value, 20_260_601)
        XCTAssertEqual(DayStamp(date: date(2026, 6, 2, 0, 0), calendar: newYork).value, 20_260_602)
        // The same instant is another day in another place.
        let lateInNewYork = date(2026, 6, 1, 23, 0)
        XCTAssertEqual(DayStamp(date: lateInNewYork, calendar: newYork).value, 20_260_601)
        XCTAssertEqual(DayStamp(date: lateInNewYork, calendar: tokyo).value, 20_260_602)
    }

    func testDaylightSavingDaysAreOneDayEach() {
        // In New York, Mar 8, 2026 has 23 hours and Nov 1, 2026 has 25.
        for hour in [0, 1, 3, 12, 23] {
            XCTAssertEqual(DayStamp(date: date(2026, 3, 8, hour, 30), calendar: newYork).value, 20_260_308)
        }
        XCTAssertEqual(DayStamp(date: date(2026, 3, 7, 23, 30), calendar: newYork).value, 20_260_307)
        XCTAssertEqual(DayStamp(date: date(2026, 3, 9, 0, 10), calendar: newYork).value, 20_260_309)

        let firstOneThirty = date(2026, 11, 1, 1, 30)
        // An hour later the clock shows 1:30 again; it is still Nov 1.
        XCTAssertEqual(DayStamp(date: firstOneThirty, calendar: newYork).value, 20_261_101)
        XCTAssertEqual(DayStamp(date: firstOneThirty.addingTimeInterval(3600), calendar: newYork).value, 20_261_101)
        XCTAssertEqual(DayStamp(date: date(2026, 11, 1, 23, 30), calendar: newYork).value, 20_261_101)
        XCTAssertEqual(DayStamp(date: date(2026, 11, 2, 0, 10), calendar: newYork).value, 20_261_102)

        // The ordinals of the days around both changes are still one apart.
        XCTAssertEqual(DayStamp(year: 2026, month: 3, day: 9).ordinal - DayStamp(year: 2026, month: 3, day: 7).ordinal, 2)
        XCTAssertEqual(DayStamp(year: 2026, month: 11, day: 2).ordinal - DayStamp(year: 2026, month: 10, day: 31).ordinal, 2)
    }

    // MARK: - Streaks

    func testStreakCountsDaysRead() {
        let empty = ReadingStreak.summary(days: [], today: june(3))
        XCTAssertEqual(empty, ReadingStreakSummary(current: 0, best: 0, readToday: false, isRestingNow: false))

        let three = june([1, 2, 3])
        XCTAssertEqual(ReadingStreak.summary(days: three, today: june(3)),
                       ReadingStreakSummary(current: 3, best: 3, readToday: true, isRestingNow: false))
        // The next morning, before reading, the streak is still there.
        XCTAssertEqual(ReadingStreak.summary(days: three, today: june(4)),
                       ReadingStreakSummary(current: 3, best: 3, readToday: false, isRestingNow: false))
    }

    func testOneRestDayDoesNotEndTheStreak() {
        let three = june([1, 2, 3])
        // Jun 4 had no reading. On Jun 5 it counts as the rest day.
        XCTAssertEqual(ReadingStreak.summary(days: three, today: june(5)),
                       ReadingStreakSummary(current: 3, best: 3, readToday: false, isRestingNow: true))
        // Two days in a row with no reading: a new streak starts, the best is kept.
        XCTAssertEqual(ReadingStreak.summary(days: three, today: june(6)),
                       ReadingStreakSummary(current: 0, best: 3, readToday: false, isRestingNow: false))

        // A rest day adds nothing to the count.
        let bridged = ReadingStreak.summary(days: june([1, 2, 4, 5]), today: june(5))
        XCTAssertEqual(bridged.current, 4)
        XCTAssertEqual(bridged.best, 4)
        XCTAssertFalse(bridged.isRestingNow)
        XCTAssertEqual(ReadingStreak.restDays(june([1, 2, 4, 5]), today: june(5)), [june(3).ordinal])
    }

    func testOnlyOneRestDayInSevenDays() {
        // Rest on Jun 3, then Jun 6 is open too, three days later: a new streak starts on Jun 7.
        let tooSoon = ReadingStreak.summary(days: june([1, 2, 4, 5, 7, 8]), today: june(8))
        XCTAssertEqual(tooSoon.current, 2)
        XCTAssertEqual(tooSoon.best, 4)

        // Rest on Jun 3 and again on Jun 10, seven days later: one streak.
        let spaced = june([1, 2, 4, 5, 6, 7, 8, 9, 11])
        let summary = ReadingStreak.summary(days: spaced, today: june(11))
        XCTAssertEqual(summary.current, 9)
        XCTAssertEqual(summary.best, 9)
        XCTAssertEqual(ReadingStreak.restDays(spaced, today: june(11)), [june(3).ordinal, june(10).ordinal])

        // Six days after the last rest is still too soon.
        let sixApart = ReadingStreak.summary(days: june([1, 2, 4, 5, 6, 7, 8, 10]), today: june(10))
        XCTAssertEqual(sixApart.current, 1)
        XCTAssertEqual(sixApart.best, 7)

        // A rest day waiting on yesterday follows the same rule.
        XCTAssertEqual(ReadingStreak.summary(days: june([1, 2, 4, 5]), today: june(7)).current, 0)
        XCTAssertEqual(ReadingStreak.summary(days: june([1, 3, 4, 5, 6, 7, 8]), today: june(10)).current, 7)
    }

    func testTwoOpenDaysInARowStartANewStreak() {
        let summary = ReadingStreak.summary(days: june([1, 2, 5]), today: june(5))
        XCTAssertEqual(summary.current, 1)
        XCTAssertEqual(summary.best, 2)
        XCTAssertTrue(ReadingStreak.restDays(june([1, 2, 5]), today: june(5)).isEmpty)
    }

    func testStreakSurvivesTravel() {
        // Read late on Jun 1 in New York, then land in Tokyo where it is already Jun 2.
        let read = date(2026, 6, 1, 23, 0)
        let days: Set<DayStamp> = [DayStamp(date: read, calendar: newYork)]
        let inTokyo = DayStamp(date: read.addingTimeInterval(3600), calendar: tokyo)
        XCTAssertEqual(inTokyo, june(2))
        let east = ReadingStreak.summary(days: days, today: inTokyo)
        XCTAssertEqual(east.current, 1)
        XCTAssertFalse(east.readToday)

        // Read on Jun 2 in Tokyo, then land in Los Angeles where it is still Jun 1.
        let morning = date(2026, 6, 2, 8, 0, in: tokyo)
        let tokyoDays: Set<DayStamp> = [june(1), DayStamp(date: morning, calendar: tokyo)]
        let inLosAngeles = DayStamp(date: morning, calendar: losAngeles)
        XCTAssertEqual(inLosAngeles, june(1))
        let west = ReadingStreak.summary(days: tokyoDays, today: inLosAngeles)
        XCTAssertEqual(west.current, 2)
        XCTAssertTrue(west.readToday)
        // A day ahead of today is shown as read, never as a rest day.
        let week = ReadingStreak.week(containing: inLosAngeles, firstWeekday: 1, days: tokyoDays)
        XCTAssertEqual(week.first { $0.day == june(2) }?.state, .read)
    }

    func testWeekStrip() {
        // Jun 1, 2026 is a Monday, so Jun 10 is a Wednesday.
        XCTAssertEqual(june(1).weekday, 2)
        let days = june([7, 8, 10])
        let sundayFirst = ReadingStreak.week(containing: june(10), firstWeekday: 1, days: days)
        XCTAssertEqual(sundayFirst.map { $0.day }, (7...13).map { june($0) })
        XCTAssertEqual(sundayFirst.map { $0.state }, [.read, .read, .rest, .read, .upcoming, .upcoming, .upcoming])
        XCTAssertEqual(ReadingStreak.readThisWeek(today: june(10), firstWeekday: 1, days: days), 3)

        let mondayFirst = ReadingStreak.week(containing: june(10), firstWeekday: 2, days: days)
        XCTAssertEqual(mondayFirst.map { $0.day }, (8...14).map { june($0) })
        XCTAssertEqual(ReadingStreak.readThisWeek(today: june(10), firstWeekday: 2, days: days), 2)

        // Before reading today, today is its own state and yesterday can be the rest day.
        let pending = ReadingStreak.week(containing: june(10), firstWeekday: 1, days: june([7, 8]))
        XCTAssertEqual(pending.map { $0.state }, [.read, .read, .rest, .today, .upcoming, .upcoming, .upcoming])
        // Two open days: plain open, with no rest day.
        let open = ReadingStreak.week(containing: june(11), firstWeekday: 1, days: june([7, 8]))
        XCTAssertEqual(open.map { $0.state }, [.read, .read, .open, .open, .today, .upcoming, .upcoming])
    }

    func testMonthGrid() {
        let days = june([1, 2, 4, 30])
        let grid = ReadingStreak.month(year: 2026, month: 6, firstWeekday: 1, days: days, today: june(30))
        XCTAssertEqual(grid.leadingBlanks, 1)
        XCTAssertEqual(grid.cells.count, 30)
        XCTAssertEqual(grid.readCount, 4)
        XCTAssertEqual(grid.restCount, 1)
        XCTAssertEqual(grid.cells[2].state, .rest)
        XCTAssertEqual(grid.cells[4].state, .open)
        XCTAssertEqual(ReadingStreak.month(year: 2026, month: 6, firstWeekday: 2, days: days, today: june(30)).leadingBlanks, 0)

        let leap = ReadingStreak.month(year: 2028, month: 2, firstWeekday: 1, days: [], today: june(30))
        XCTAssertEqual(leap.cells.count, 29)
        let december = ReadingStreak.month(year: 2026, month: 12, firstWeekday: 1, days: [], today: june(30))
        XCTAssertEqual(december.cells.count, 31)
        XCTAssertTrue(december.cells.allSatisfy { $0.state == .upcoming })
        XCTAssertEqual(ReadingStreak.month(year: 2027, month: 2, firstWeekday: 1, days: [], today: june(30)).cells.count, 28)
    }

    @MainActor
    func testHistoryViewHelpers() {
        XCTAssertTrue(ReadingHistoryCard.month(back: 0, from: june(10)) == (2026, 6))
        XCTAssertTrue(ReadingHistoryCard.month(back: 6, from: june(10)) == (2025, 12))
        XCTAssertTrue(ReadingHistoryCard.month(back: 17, from: june(10)) == (2025, 1))
        let grid = ReadingStreak.month(year: 2026, month: 6, firstWeekday: 1, days: june([1, 2, 4]), today: june(10))
        XCTAssertEqual(ReadingHistoryCard.monthSummary(grid), "3 days read, 1 rest day")
        let one = ReadingStreak.month(year: 2026, month: 6, firstWeekday: 1, days: june([1]), today: june(1))
        XCTAssertEqual(ReadingHistoryCard.monthSummary(one), "1 day read")
        XCTAssertEqual(ReadingStreakText.days(1), "1 day")
        XCTAssertEqual(ReadingStreakText.days(12), "12 days")
        XCTAssertEqual(ReadingStreakText.week(3), "3 of 7 days this week")
    }

    // MARK: - History store

    @MainActor
    func testHistoryStoreKeepsDays() {
        let store = ReadingHistoryStore(defaults: defaults)
        XCTAssertTrue(store.days.isEmpty)
        store.add(june(1))
        store.add(june(1))
        store.add(june(3))
        XCTAssertEqual(store.days, june([1, 3]))
        XCTAssertEqual(ReadingHistoryStore(defaults: defaults).days, june([1, 3]))
        XCTAssertTrue(ReadingHistoryStore.daysKey.hasPrefix(ReadingHistoryStore.keyPrefix))

        store.remove(june(1))
        XCTAssertEqual(ReadingHistoryStore(defaults: defaults).days, june([3]))

        // Days older than about three years are dropped when a new day is added.
        store.add(DayStamp(year: 2030, month: 1, day: 1))
        XCTAssertEqual(store.days, [DayStamp(year: 2030, month: 1, day: 1)])
    }

    @MainActor func testSampleDaysShowAStreakWithARestDay() {
        let today = june(20)
        let sample = Set(ReadingHistoryStore.sample(today: today))
        let summary = ReadingStreak.summary(days: sample, today: today)
        XCTAssertEqual(summary.current, 7)
        XCTAssertEqual(summary.best, 7)
        XCTAssertFalse(summary.readToday)
        XCTAssertEqual(ReadingStreak.restDays(sample, today: today), [june(16).ordinal])
    }

    // MARK: - Plan kinds

    func testNewKindsRoundTripInStorage() {
        let kinds: [ReadingPlanKind] = [.minutes(10), .minutes(30), .juzPerWeek(1), .endDate(20_270_301)]
        for kind in kinds {
            XCTAssertEqual(ReadingPlanKind(storageValue: kind.storageValue), kind)
        }
        XCTAssertEqual(ReadingPlanKind.minutes(10).storageValue, "minutes:10")
        XCTAssertEqual(ReadingPlanKind.juzPerWeek(1).storageValue, "juz:1")
        XCTAssertEqual(ReadingPlanKind.endDate(20_270_301).storageValue, "until:20270301")
        XCTAssertNil(ReadingPlanKind(storageValue: "until:20270230"))
        XCTAssertNil(ReadingPlanKind(storageValue: "minutes:0"))
        XCTAssertNil(ReadingPlanKind(storageValue: "juz:"))
        XCTAssertEqual(ReadingPlanKind.pace(pagesPerDay: 1).title, "A page a day")
        XCTAssertEqual(ReadingPlanKind.minutes(10).title, "10 minutes a day")
        XCTAssertEqual(ReadingPlanKind.juzPerWeek(1).title, "One juz a week")
        XCTAssertTrue(ReadingPlanKind.endDate(20_270_301).title.hasPrefix("Finish by "))
        XCTAssertTrue(ReadingPlanKind.days(30).hasEndDay)
        XCTAssertTrue(ReadingPlanKind.endDate(20_270_301).hasEndDay)
        XCTAssertFalse(ReadingPlanKind.minutes(10).hasEndDay)
        XCTAssertFalse(ReadingPlanKind.juzPerWeek(1).hasEndDay)
    }

    private func portion(next: Int, kind: ReadingPlanKind, start: Date, today: Date, speed: Int = ReadingPace.steady) -> ClosedRange<Int>? {
        ReadingPlanMath.todaysPortion(nextPage: next, kind: kind, startDate: start, today: today, calendar: newYork, wordsPerMinute: speed)
    }

    func testMinutesPlanFollowsTheReadersSpeed() {
        XCTAssertEqual(ReadingPace.pages(minutes: 10, wordsPerMinute: 40), 3)
        XCTAssertEqual(ReadingPace.pages(minutes: 10, wordsPerMinute: 25), 2)
        XCTAssertEqual(ReadingPace.pages(minutes: 10, wordsPerMinute: 60), 5)
        XCTAssertEqual(ReadingPace.pages(minutes: 5, wordsPerMinute: 25), 1)
        XCTAssertEqual(ReadingPace.pages(minutes: 1, wordsPerMinute: 5), 1)
        XCTAssertEqual(ReadingPace.minutes(words: 320, wordsPerMinute: 40), 8)
        XCTAssertEqual(ReadingPace.minutes(words: 3, wordsPerMinute: 40), 1)
        XCTAssertEqual(ReadingPace.title(25), "Slow")
        XCTAssertEqual(ReadingPace.title(40), "Steady")
        XCTAssertEqual(ReadingPace.title(60), "Quick")

        let start = date(2026, 6, 1)
        XCTAssertEqual(portion(next: 1, kind: .minutes(10), start: start, today: start), 1...3)
        XCTAssertEqual(portion(next: 1, kind: .minutes(10), start: start, today: start, speed: 60), 1...5)
        // Days that were skipped change nothing.
        XCTAssertEqual(portion(next: 4, kind: .minutes(10), start: start, today: date(2026, 9, 1)), 4...6)
        XCTAssertEqual(portion(next: 603, kind: .minutes(30), start: start, today: start), 603...604)
        XCTAssertNil(portion(next: 605, kind: .minutes(10), start: start, today: start))
    }

    func testJuzAWeekStaysInsideTheJuz() {
        let layout = ReadingPlanLayout.madina
        XCTAssertEqual(layout.juzStartPages.count, 30)
        XCTAssertEqual(layout.juz(forPage: 1), 1)
        XCTAssertEqual(layout.juz(forPage: 21), 1)
        XCTAssertEqual(layout.juz(forPage: 22), 2)
        XCTAssertEqual(layout.juz(forPage: 604), 30)
        XCTAssertEqual(layout.lastPage(ofJuz: 1), 21)
        XCTAssertEqual(layout.lastPage(ofJuz: 30), 604)

        let start = date(2026, 6, 1)
        // Juz 1 is pages 1 to 21: three pages a day fills seven days.
        XCTAssertEqual(portion(next: 1, kind: .juzPerWeek(1), start: start, today: start), 1...3)
        XCTAssertEqual(portion(next: 20, kind: .juzPerWeek(1), start: start, today: start), 20...21)
        XCTAssertEqual(portion(next: 22, kind: .juzPerWeek(1), start: start, today: start), 22...24)
        // Days that were skipped never make the portion bigger.
        XCTAssertEqual(portion(next: 1, kind: .juzPerWeek(1), start: start, today: date(2026, 6, 20)), 1...3)
        // Juz 30 is pages 582 to 604.
        XCTAssertEqual(portion(next: 600, kind: .juzPerWeek(1), start: start, today: start), 600...603)
        XCTAssertEqual(portion(next: 604, kind: .juzPerWeek(1), start: start, today: start), 604...604)

        // A whole juz is done in at most seven portions.
        for juz in 1...30 {
            var next = layout.firstPage(ofJuz: juz)
            var portions = 0
            while next <= layout.lastPage(ofJuz: juz), portions < 20 {
                guard let range = portion(next: next, kind: .juzPerWeek(1), start: start, today: start) else { break }
                XCTAssertLessThanOrEqual(range.upperBound, layout.lastPage(ofJuz: juz))
                next = range.upperBound + 1
                portions += 1
            }
            XCTAssertLessThanOrEqual(portions, 7, "juz \(juz)")
        }
    }

    func testLayoutMatchesTheBundledMetadata() throws {
        let data = try QuranBundle.load()
        XCTAssertEqual(data.pageStarts.count, ReadingPlanMath.pageCount)
        XCTAssertEqual(data.juzStarts.compactMap { data.page(for: $0) }, ReadingPlanLayout.madina.juzStartPages)
    }

    func testEndDatePlanCountsItsDays() {
        let start = date(2026, 6, 1, 21)
        let kind = ReadingPlanKind.endDate(20_260_630)
        XCTAssertEqual(ReadingPlanMath.totalDays(kind: kind, startDate: start, calendar: newYork), 30)
        XCTAssertEqual(ReadingPlanMath.totalDays(kind: .days(60), startDate: start, calendar: newYork), 60)
        XCTAssertNil(ReadingPlanMath.totalDays(kind: .minutes(10), startDate: start, calendar: newYork))
        // An end day in the past still gives one day, never zero or less.
        XCTAssertEqual(ReadingPlanMath.totalDays(kind: .endDate(20_260_101), startDate: start, calendar: newYork), 1)
        XCTAssertEqual(portion(next: 1, kind: kind, start: start, today: start), 1...21)
        XCTAssertEqual(portion(next: 1, kind: kind, start: start, today: date(2026, 6, 1, 23, 59)), 1...21)
        // Across the spring clock change the days are still counted one by one.
        let march = ReadingPlanKind.endDate(20_260_330)
        XCTAssertEqual(ReadingPlanMath.totalDays(kind: march, startDate: date(2026, 3, 1, 23, 30), calendar: newYork), 30)
    }

    // MARK: - Gentle pacing

    func testSkippedDaysNeverGrowThePortion() {
        var plan = ReadingPlan(kind: .days(30), startDate: date(2026, 6, 1), nextPage: 22, lastDoneDate: date(2026, 6, 1))
        XCTAssertEqual(plan.basePace(calendar: newYork), 21)
        XCTAssertEqual(plan.endDay(calendar: newYork), june(30))
        // Three days skipped. The plain spread would ask for 23 pages; the plan stays at 21.
        let today = date(2026, 6, 5)
        XCTAssertEqual(plan.spreadPortion(on: today, calendar: newYork), 22...44)
        XCTAssertEqual(plan.portion(on: today, calendar: newYork), 22...42)

        // Long after the end day the portion is still one normal day, not everything left.
        plan.nextPage = 400
        XCTAssertEqual(plan.portion(on: date(2026, 8, 15), calendar: newYork), 400...420)
        // Ahead of the plan the portion gets smaller, as before.
        plan.nextPage = 500
        XCTAssertEqual(plan.portion(on: date(2026, 6, 5), calendar: newYork), 500...504)
        // Plans with no end day are untouched.
        let pace = ReadingPlan(kind: .pace(pagesPerDay: 5), startDate: date(2026, 6, 1), nextPage: 61, lastDoneDate: nil)
        XCTAssertNil(pace.basePace(calendar: newYork))
        XCTAssertNil(pace.schedule(on: today, calendar: newYork))
        XCTAssertEqual(pace.portion(on: today, calendar: newYork), 61...65)
    }

    func testScheduleOffersCatchUpOrANewEndDay() {
        let plan = ReadingPlan(kind: .days(30), startDate: date(2026, 6, 1), nextPage: 22, lastDoneDate: date(2026, 6, 1))
        // On track the next morning: nothing to offer.
        let onTrack = plan.schedule(on: date(2026, 6, 2), calendar: newYork)
        XCTAssertEqual(onTrack?.runsPastEndDay, false)
        XCTAssertEqual(onTrack?.endDay, june(30))

        // 583 pages at 21 a day is 28 days: from Jun 5 that ends on Jul 2.
        let late = plan.schedule(on: date(2026, 6, 5), calendar: newYork)
        XCTAssertEqual(late?.projectedDay, DayStamp(year: 2026, month: 7, day: 2))
        XCTAssertEqual(late?.runsPastEndDay, true)
        XCTAssertEqual(late?.canCatchUp, true)
        XCTAssertEqual(late?.catchUpPages, 23)
        XCTAssertEqual(late?.basePages, 21)

        // After the end day there is nothing left to spread over, so only the move is offered.
        let after = plan.schedule(on: date(2026, 7, 10), calendar: newYork)
        XCTAssertEqual(after?.canCatchUp, false)
        XCTAssertEqual(after?.runsPastEndDay, true)

        var finished = plan
        finished.nextPage = 605
        XCTAssertNil(finished.schedule(on: date(2026, 6, 5), calendar: newYork))
    }

    @MainActor
    func testCatchUpKeepsTheEndDay() {
        let store = ReadingPlanStore(defaults: defaults)
        store.start(.days(30), today: date(2026, 6, 1))
        store.markTodayDone(today: date(2026, 6, 1), calendar: newYork)
        let today = date(2026, 6, 5)
        XCTAssertEqual(store.portion(today: today, calendar: newYork), 22...42)

        store.setCatchUp(true)
        XCTAssertEqual(store.portion(today: today, calendar: newYork), 22...44)
        XCTAssertEqual(store.plan?.schedule(on: today, calendar: newYork)?.runsPastEndDay, false)
        XCTAssertEqual(ReadingPlanStore(defaults: defaults).plan?.catchUp, true)
        // Once the end day has passed, catching up no longer asks for everything at once.
        XCTAssertEqual(store.portion(today: date(2026, 7, 10), calendar: newYork), 22...42)

        store.setCatchUp(false)
        XCTAssertEqual(store.portion(today: today, calendar: newYork), 22...42)
        XCTAssertNil(defaults.object(forKey: ReadingPlanStore.catchUpKey))

        // A plan with no end day has nothing to catch up to.
        store.change(to: .minutes(10), today: today)
        store.setCatchUp(true)
        XCTAssertEqual(store.plan?.catchUp, false)
    }

    @MainActor
    func testMoveEndDateKeepsThePace() {
        let store = ReadingPlanStore(defaults: defaults)
        store.start(.days(30), today: date(2026, 6, 1))
        store.markTodayDone(today: date(2026, 6, 1), calendar: newYork)
        let today = date(2026, 6, 5)

        XCTAssertTrue(store.moveEndDate(today: today, calendar: newYork))
        XCTAssertEqual(store.plan?.kind, .endDate(20_260_702))
        XCTAssertEqual(store.plan?.nextPage, 22)
        XCTAssertEqual(store.plan?.startPage, 22)
        XCTAssertEqual(store.portion(today: today, calendar: newYork), 22...42)
        XCTAssertEqual(store.plan?.schedule(on: today, calendar: newYork)?.runsPastEndDay, false)
        XCTAssertEqual(store.plan?.endDay(calendar: newYork), DayStamp(year: 2026, month: 7, day: 2))

        let reopened = ReadingPlanStore(defaults: defaults)
        XCTAssertEqual(reopened.plan, store.plan)

        // Nothing to move for a plan with no end day, or with no plan at all.
        store.change(to: .juzPerWeek(1), today: today)
        XCTAssertFalse(store.moveEndDate(today: today, calendar: newYork))
        store.remove()
        XCTAssertFalse(store.moveEndDate(today: today, calendar: newYork))
        XCTAssertNil(defaults.object(forKey: ReadingPlanStore.startPageKey))
    }

    @MainActor
    func testReadingSpeedIsKept() {
        let store = ReadingPlanStore(defaults: defaults)
        XCTAssertEqual(store.wordsPerMinute, ReadingPace.steady)
        store.setWordsPerMinute(ReadingPace.slow)
        XCTAssertEqual(store.wordsPerMinute, 25)
        store.start(.minutes(10), today: date(2026, 6, 1))
        XCTAssertEqual(store.plan?.wordsPerMinute, 25)
        XCTAssertEqual(store.portion(today: date(2026, 6, 1), calendar: newYork), 1...2)
        XCTAssertEqual(ReadingPlanStore(defaults: defaults).plan?.wordsPerMinute, 25)

        store.setWordsPerMinute(ReadingPace.steady)
        XCTAssertEqual(store.plan?.wordsPerMinute, 40)
        XCTAssertNil(defaults.object(forKey: ReadingPlanStore.wordsPerMinuteKey))
        XCTAssertEqual(store.portion(today: date(2026, 6, 1), calendar: newYork), 1...3)
        XCTAssertEqual(ReadingPlanView.nearestSpeed(38), 40)
        XCTAssertEqual(ReadingPlanView.nearestSpeed(10), 25)
        XCTAssertEqual(ReadingPlanView.nearestSpeed(200), 60)
    }

    // MARK: - The portion as surahs and ayahs

    func testPortionOnSmallData() throws {
        let data = makeData()
        let second = try XCTUnwrap(DailyPortion.make(pages: 2...2, data: data))
        XCTAssertEqual(second.start, AyahRef(sura: 2, aya: 1))
        XCTAssertEqual(second.end, AyahRef(sura: 2, aya: 5))
        XCTAssertEqual(second.startIndex, 4)
        XCTAssertEqual(second.endIndex, 8)
        XCTAssertEqual(second.words, 20)
        XCTAssertEqual(second.pieces, [DailyPortionPiece(sura: 2, name: "Test 2", firstAyah: 1, lastAyah: 5)])
        XCTAssertEqual(DailyPortionText.range(second.pieces), "Test 2 1 to 5")
        XCTAssertEqual(DailyPortionText.headline(second, wordsPerMinute: 40), "Today's reading: Test 2 1 to 5, about 1 minute")

        let across = try XCTUnwrap(DailyPortion.make(pages: 3...4, data: data))
        XCTAssertEqual(across.pieces.map { $0.sura }, [2, 3])
        XCTAssertEqual(DailyPortionText.range(across.pieces), "Test 2 6 to Test 3 2")
        XCTAssertEqual(DailyPortionText.lines(across.pieces), ["Test 2 6 to 10", "Test 3 1 to 2"])
        XCTAssertEqual(across.words, 28)

        let last = try XCTUnwrap(DailyPortion.make(pages: 5...5, data: data))
        XCTAssertEqual(DailyPortionText.range(last.pieces), "Test 3 3")
        XCTAssertEqual(last.endIndex, 16)

        let whole = try XCTUnwrap(DailyPortion.make(pages: 1...5, data: data))
        XCTAssertEqual(whole.pieces.count, 3)
        XCTAssertEqual(whole.words, 68)
        XCTAssertEqual(DailyPortionText.range(whole.pieces), "Test 1 1 to Test 3 3")

        XCTAssertNil(DailyPortion.make(pages: 5...6, data: data))
        XCTAssertNil(DailyPortion.make(pages: 0...1, data: data))
        XCTAssertEqual(DailyPortionText.minutes(1), "about 1 minute")
        XCTAssertEqual(DailyPortionText.minutes(8), "about 8 minutes")
        XCTAssertEqual(DailyPortion.wordCount("a  b c"), 3)
        XCTAssertEqual(DailyPortion.wordCount(""), 0)
    }

    func testPortionOnTheBundledPages() throws {
        let data = try QuranBundle.load()
        let first = try XCTUnwrap(DailyPortion.make(pages: 1...1, data: data))
        XCTAssertEqual(first.start, AyahRef(sura: 1, aya: 1))
        XCTAssertEqual(first.end, AyahRef(sura: 1, aya: 7))
        XCTAssertGreaterThan(first.words, 0)

        // Page 22 starts at sura 2, ayah 142.
        let page22 = try XCTUnwrap(DailyPortion.make(pages: 22...22, data: data))
        XCTAssertEqual(page22.start, AyahRef(sura: 2, aya: 142))
        XCTAssertEqual(page22.pieces.count, 1)

        let lastPage = try XCTUnwrap(DailyPortion.make(pages: 604...604, data: data))
        XCTAssertEqual(lastPage.pieces.map { $0.sura }, [112, 113, 114])
        XCTAssertEqual(lastPage.end, AyahRef(sura: 114, aya: 6))

        let everything = try XCTUnwrap(DailyPortion.make(pages: 1...604, data: data))
        XCTAssertEqual(everything.startIndex, 0)
        XCTAssertEqual(everything.endIndex, data.ayahCount - 1)
        XCTAssertEqual(everything.pieces.count, 114)
        // The average used when there is no text to count is close to the real one.
        let average = Double(everything.words) / Double(ReadingPlanMath.pageCount)
        XCTAssertEqual(average, Double(ReadingPace.averageWordsPerPage), accuracy: 2)
    }

    func testCardModel() throws {
        let data = makeData()
        let today = date(2026, 6, 1)
        let none = DailyPortionCardModel.make(plan: nil, data: data, today: today, calendar: newYork, resume: nil)
        XCTAssertEqual(none.state, .noPlan)
        XCTAssertNil(none.target)
        XCTAssertEqual(none.buttonTitle, "Choose a plan")

        var plan = ReadingPlan(kind: .pace(pagesPerDay: 1), startDate: today, nextPage: 2, lastDoneDate: nil)
        let fresh = DailyPortionCardModel.make(plan: plan, data: data, today: today, calendar: newYork, resume: nil)
        XCTAssertEqual(fresh.state, .today)
        XCTAssertEqual(fresh.title, "Today's reading")
        XCTAssertEqual(fresh.detail, "Test 2 1 to 5, about 1 minute")
        XCTAssertEqual(fresh.buttonTitle, "Start")
        XCTAssertEqual(fresh.target, AyahRef(sura: 2, aya: 1))
        XCTAssertEqual(fresh.spokenLabel, "Today's reading: Test 2 1 to 5, about 1 minute")

        // Part way through the portion the button continues from there.
        let midway = DailyPortionCardModel.make(plan: plan, data: data, today: today, calendar: newYork, resume: AyahRef(sura: 2, aya: 3))
        XCTAssertEqual(midway.buttonTitle, "Continue")
        XCTAssertEqual(midway.target, AyahRef(sura: 2, aya: 3))
        // A last read place outside the portion is not used.
        let elsewhere = DailyPortionCardModel.make(plan: plan, data: data, today: today, calendar: newYork, resume: AyahRef(sura: 3, aya: 2))
        XCTAssertEqual(elsewhere.buttonTitle, "Start")
        XCTAssertEqual(elsewhere.target, AyahRef(sura: 2, aya: 1))

        plan.nextPage = 3
        plan.lastDoneDate = today
        let done = DailyPortionCardModel.make(plan: plan, data: data, today: date(2026, 6, 1, 22), calendar: newYork, resume: nil)
        XCTAssertEqual(done.state, .doneToday)
        XCTAssertEqual(done.title, "Done for today")
        XCTAssertEqual(done.detail, "Next: Test 2 6 to 10, about 1 minute")
        XCTAssertEqual(done.target, AyahRef(sura: 2, aya: 6))
        // The next morning it is today's reading again.
        let morning = DailyPortionCardModel.make(plan: plan, data: data, today: date(2026, 6, 2, 6), calendar: newYork, resume: nil)
        XCTAssertEqual(morning.state, .today)

        plan.nextPage = 605
        let finished = DailyPortionCardModel.make(plan: plan, data: data, today: today, calendar: newYork, resume: nil)
        XCTAssertEqual(finished.state, .finished)
        XCTAssertNil(finished.target)
    }

    func testCardModeHidesInScreenshotsUnlessAsked() {
        XCTAssertTrue(DailyPortionCardMode(isFixedPhase: false, wantsSample: false).isVisible)
        XCTAssertFalse(DailyPortionCardMode(isFixedPhase: true, wantsSample: false).isVisible)
        XCTAssertTrue(DailyPortionCardMode(isFixedPhase: true, wantsSample: true).isVisible)
    }

    // MARK: - Passing the end

    func testPortionCountsAsReadOnlyAfterReadingThroughIt() throws {
        let data = makeData()
        let portion = try XCTUnwrap(DailyPortion.make(pages: 2...2, data: data))
        XCTAssertEqual(PortionPassTracker.leastTime(words: 20, wordsPerMinute: 40), 20)
        XCTAssertEqual(PortionPassTracker.leastTime(words: 1600, wordsPerMinute: 40), 600)
        let start = date(2026, 6, 1, 20)
        let day = DayStamp(date: start, calendar: newYork)

        var tracker = PortionPassTracker()
        XCTAssertFalse(tracker.note(index: 4, at: start, portion: portion, day: day, wordsPerMinute: 40))
        // Near the end too soon: scrolled, not read.
        XCTAssertFalse(tracker.note(index: 7, at: start.addingTimeInterval(10), portion: portion, day: day, wordsPerMinute: 40))
        XCTAssertTrue(tracker.note(index: 7, at: start.addingTimeInterval(25), portion: portion, day: day, wordsPerMinute: 40))
        // Only once.
        XCTAssertFalse(tracker.note(index: 8, at: start.addingTimeInterval(26), portion: portion, day: day, wordsPerMinute: 40))

        // Opening straight at the end does not count.
        var jumped = PortionPassTracker()
        XCTAssertFalse(jumped.note(index: 8, at: start, portion: portion, day: day, wordsPerMinute: 40))
        // A place before the portion is not a start.
        var early = PortionPassTracker()
        XCTAssertFalse(early.note(index: 0, at: start, portion: portion, day: day, wordsPerMinute: 40))
        XCTAssertFalse(early.note(index: 9, at: start.addingTimeInterval(500), portion: portion, day: day, wordsPerMinute: 40))
        // Reading on just past the end counts; a jump far away does not.
        var onward = PortionPassTracker()
        XCTAssertFalse(onward.note(index: 5, at: start, portion: portion, day: day, wordsPerMinute: 40))
        XCTAssertFalse(onward.note(index: 8 + PortionPassTracker.farPast + 1, at: start.addingTimeInterval(100), portion: portion, day: day, wordsPerMinute: 40))
        XCTAssertTrue(onward.note(index: 10, at: start.addingTimeInterval(120), portion: portion, day: day, wordsPerMinute: 40))

        // A start made yesterday does not carry into today.
        var overnight = PortionPassTracker()
        XCTAssertFalse(overnight.note(index: 4, at: start, portion: portion, day: day, wordsPerMinute: 40))
        let nextDay = day.adding(days: 1)
        XCTAssertFalse(overnight.note(index: 8, at: start.addingTimeInterval(40_000), portion: portion, day: nextDay, wordsPerMinute: 40))
    }

    func testSurahCountsAsFinishedOnlyAfterReadingThroughIt() {
        let start = date(2026, 6, 1, 20)
        var tracker = SurahFinishTracker()
        XCTAssertFalse(tracker.note(sura: 2, ayah: 1, ayahCount: 10, words: 40, at: start, wordsPerMinute: 40))
        XCTAssertFalse(tracker.note(sura: 2, ayah: 9, ayahCount: 10, words: 40, at: start.addingTimeInterval(5), wordsPerMinute: 40))
        XCTAssertTrue(tracker.note(sura: 2, ayah: 9, ayahCount: 10, words: 40, at: start.addingTimeInterval(30), wordsPerMinute: 40))
        // Only once while the reader stays in that surah.
        XCTAssertFalse(tracker.note(sura: 2, ayah: 10, ayahCount: 10, words: 40, at: start.addingTimeInterval(60), wordsPerMinute: 40))

        // Opened near the end: no start was seen, so nothing is claimed.
        var late = SurahFinishTracker()
        XCTAssertFalse(late.note(sura: 2, ayah: 8, ayahCount: 10, words: 40, at: start, wordsPerMinute: 40))
        XCTAssertFalse(late.note(sura: 2, ayah: 10, ayahCount: 10, words: 40, at: start.addingTimeInterval(300), wordsPerMinute: 40))

        // Moving to another surah starts over.
        var moved = SurahFinishTracker()
        XCTAssertFalse(moved.note(sura: 2, ayah: 1, ayahCount: 10, words: 40, at: start, wordsPerMinute: 40))
        XCTAssertFalse(moved.note(sura: 3, ayah: 3, ayahCount: 3, words: 12, at: start.addingTimeInterval(300), wordsPerMinute: 40))
    }

    // MARK: - The coordinator

    @MainActor
    private func makeReading(listens: Bool = true) -> DailyReading {
        DailyReading(
            plans: ReadingPlanStore(defaults: defaults),
            history: ReadingHistoryStore(defaults: defaults),
            listens: listens
        )
    }

    @MainActor
    func testMarkingDoneNotesTheDayOnce() {
        let reading = makeReading()
        let today = date(2026, 6, 1, 21)
        XCTAssertFalse(reading.markTodayDone(today: today, calendar: newYork))
        reading.plans.start(.pace(pagesPerDay: 5), today: today)
        XCTAssertTrue(reading.markTodayDone(today: today, calendar: newYork))
        XCTAssertFalse(reading.markTodayDone(today: date(2026, 6, 1, 23), calendar: newYork))
        XCTAssertEqual(reading.history.days, june([1]))
        XCTAssertEqual(reading.doneCount, 1)
        XCTAssertNil(reading.moment)

        // Half an hour later it is a new day.
        XCTAssertTrue(reading.markTodayDone(today: date(2026, 6, 2, 0, 5), calendar: newYork))
        XCTAssertEqual(reading.history.days, june([1, 2]))
        XCTAssertEqual(reading.plans.plan?.nextPage, 11)
    }

    @MainActor
    func testReadingPastTheEndMarksTheDay() {
        let reading = makeReading()
        reading.attach(makeData())
        let start = date(2026, 6, 1, 20)
        reading.plans.start(.pace(pagesPerDay: 1), today: start)

        reading.noteReading(AyahRef(sura: 1, aya: 1), at: start, calendar: newYork)
        XCTAssertEqual(reading.plans.plan?.nextPage, 1)
        reading.noteReading(AyahRef(sura: 1, aya: 3), at: start.addingTimeInterval(30), calendar: newYork)
        XCTAssertEqual(reading.plans.plan?.nextPage, 2)
        XCTAssertEqual(reading.history.days, june([1]))
        XCTAssertEqual(reading.doneCount, 1)
        // The small sura was read from its start to its end as well.
        XCTAssertEqual(reading.moment, .surahFinished(number: 1))
        XCTAssertEqual(reading.freshMoment(now: start.addingTimeInterval(60)), .surahFinished(number: 1))
        XCTAssertNil(reading.freshMoment(now: start.addingTimeInterval(13 * 60 * 60)))
        reading.clearMoment()
        XCTAssertNil(reading.moment)

        // Reading on the same evening does not mark tomorrow's portion.
        reading.noteReading(AyahRef(sura: 2, aya: 1), at: start.addingTimeInterval(100), calendar: newYork)
        reading.noteReading(AyahRef(sura: 2, aya: 5), at: start.addingTimeInterval(400), calendar: newYork)
        XCTAssertEqual(reading.plans.plan?.nextPage, 2)
        XCTAssertEqual(reading.history.days, june([1]))
    }

    @MainActor
    func testNothingIsMarkedWhenNotListening() {
        let reading = makeReading(listens: false)
        reading.attach(makeData())
        let start = date(2026, 6, 1, 20)
        reading.plans.start(.pace(pagesPerDay: 1), today: start)
        reading.noteReading(AyahRef(sura: 1, aya: 1), at: start, calendar: newYork)
        reading.noteReading(AyahRef(sura: 1, aya: 3), at: start.addingTimeInterval(30), calendar: newYork)
        XCTAssertEqual(reading.plans.plan?.nextPage, 1)
        XCTAssertNil(reading.moment)
    }

    @MainActor
    func testFinishingThePlanQueuesTheMoment() {
        let reading = makeReading()
        var day = date(2026, 6, 1)
        reading.plans.start(.pace(pagesPerDay: 20), today: day)
        var guardCount = 0
        while reading.plans.plan?.isFinished == false, guardCount < 100 {
            XCTAssertNil(reading.moment)
            reading.markTodayDone(today: day, calendar: newYork)
            day = newYork.date(byAdding: .day, value: 1, to: day) ?? day
            guardCount += 1
        }
        XCTAssertEqual(guardCount, 31)
        XCTAssertEqual(reading.moment, .planFinished)
        XCTAssertEqual(reading.history.days.count, 31)
        XCTAssertEqual(ReadingStreak.summary(days: reading.history.days, today: DayStamp(date: day, calendar: newYork)).current, 31)
        XCTAssertEqual(ReadingMomentText.title(.planFinished, suraName: nil), ReadingPlanText.finished)
        XCTAssertEqual(ReadingMomentText.title(.surahFinished(number: 36), suraName: "Test"), "You finished Test")
        XCTAssertEqual(ReadingMomentText.title(.surahFinished(number: 36), suraName: nil), "You finished Surah 36")
        XCTAssertEqual(ReadingMomentText.detail(.surahFinished(number: 36), ayahCount: 83), "Surah 36, 83 ayahs")
    }

    // MARK: - The reminder

    private final class FakeReminderScheduler: DailyReminderScheduling {
        var applied: [DailyReminderRequest?] = []
        var grants = true

        func apply(_ request: DailyReminderRequest?) {
            applied.append(request)
        }

        func requestPermission(_ completion: @escaping (Bool) -> Void) {
            completion(grants)
        }
    }

    func testReminderIsOneRepeatingRequest() {
        XCTAssertNil(DailyReminderPlan.request(settings: .off, isPrivate: false))
        XCTAssertEqual(DailyReminderPlan.slotsUsed(DailyReminderSettings.off), 0)

        let evening = DailyReminderSettings(isOn: true, minuteOfDay: 20 * 60 + 15)
        let request = DailyReminderPlan.request(settings: evening, isPrivate: false)
        XCTAssertEqual(request, DailyReminderRequest(
            id: "daily-reading",
            hour: 20,
            minute: 15,
            title: "Time for today's reading",
            body: DailyReminderPlan.body
        ))
        XCTAssertEqual(DailyReminderPlan.slotsUsed(evening), 1)
        XCTAssertLessThan(DailyReminderPlan.slotsUsed(evening), NotificationPlan.pendingLimit)
        // The prayer scheduler removes pending requests it owns; this one must not be among them.
        XCTAssertFalse(NotificationPlan.isOwned(DailyReminderPlan.identifier))

        let hidden = DailyReminderPlan.request(settings: evening, isPrivate: true)
        XCTAssertEqual(hidden?.title, NotificationPlan.privateTitle)
        XCTAssertEqual(hidden?.body, NotificationPlan.privateBody)

        XCTAssertEqual(DailyReminderSettings(isOn: true, minuteOfDay: 0).hour, 0)
        XCTAssertEqual(DailyReminderSettings(isOn: true, minuteOfDay: 1439).hour, 23)
        XCTAssertEqual(DailyReminderSettings(isOn: true, minuteOfDay: 1439).minute, 59)
    }

    @MainActor
    func testReminderStoreSchedulesThroughTheProtocol() {
        let scheduler = FakeReminderScheduler()
        let store = DailyReminderStore(defaults: defaults, scheduler: scheduler)
        XCTAssertEqual(store.settings, .off)
        XCTAssertEqual(DailyReminderPlan.slotsUsed(defaults: defaults), 0)

        store.setOn(true, isPrivate: false)
        XCTAssertEqual(scheduler.applied.first??.hour, 20)
        XCTAssertEqual(scheduler.applied.first??.id, DailyReminderPlan.identifier)
        XCTAssertEqual(DailyReminderPlan.slotsUsed(defaults: defaults), 1)

        store.setTime(minuteOfDay: 6 * 60 + 30, isPrivate: false)
        XCTAssertEqual(scheduler.applied.last??.hour, 6)
        XCTAssertEqual(scheduler.applied.last??.minute, 30)
        XCTAssertEqual(DailyReminderPlan.savedSettings(in: defaults), DailyReminderSettings(isOn: true, minuteOfDay: 390))
        XCTAssertEqual(DailyReminderStore(defaults: defaults, scheduler: scheduler).settings.minuteOfDay, 390)

        store.sync(isPrivate: true)
        XCTAssertEqual(scheduler.applied.last??.title, NotificationPlan.privateTitle)

        store.setOn(false, isPrivate: false)
        XCTAssertEqual(scheduler.applied.last, .some(nil))
        XCTAssertEqual(DailyReminderPlan.slotsUsed(defaults: defaults), 0)
        // The time is remembered for the next time it is turned on.
        XCTAssertEqual(store.settings.minuteOfDay, 390)
        XCTAssertTrue(DailyReminderPlan.isOnKey.hasPrefix(ReadingHistoryStore.keyPrefix))
        XCTAssertTrue(DailyReminderPlan.minuteKey.hasPrefix(ReadingHistoryStore.keyPrefix))
    }

    @MainActor
    func testReminderTimeHelpers() {
        let moment = date(2026, 6, 1, 6, 30)
        XCTAssertEqual(DailyReminderCard.minuteOfDay(moment, calendar: newYork), 390)
        let built = DailyReminderCard.date(minuteOfDay: 390, calendar: newYork)
        XCTAssertEqual(DailyReminderCard.minuteOfDay(built, calendar: newYork), 390)
    }

    // MARK: - Words

    func testWordsAreKindAndPlain() {
        let late = ReadingPlanSchedule(
            endDay: june(30),
            projectedDay: DayStamp(year: 2026, month: 7, day: 2),
            canCatchUp: true,
            catchUpPages: 23,
            basePages: 21
        )
        XCTAssertTrue(ReadingPlanScheduleText.catchUp(late).hasPrefix("Catch up: 23 pages a day until "))
        XCTAssertTrue(ReadingPlanScheduleText.moveEnd(late).hasPrefix("Move my end date to "))
        let lines = [
            ReadingPlanScheduleText.choose,
            ReadingPlanScheduleText.projected(late),
            ReadingPlanScheduleText.catchUp(late),
            ReadingPlanScheduleText.moveEnd(late),
            ReadingPlanScheduleText.catchingUp(late),
            ReadingStreakText.restNote,
            ReadingStreakText.restingNow,
            ReadingStreakText.accessibility(.open),
            ReadingStreakText.accessibility(.rest),
            ReadingStreakText.accessibility(.today),
            DailyPortionText.todayTitle,
            DailyPortionText.doneTitle,
            DailyPortionText.noPlanTitle,
            DailyPortionText.noPlanDetail,
            DailyReminderPlan.title,
            DailyReminderPlan.body,
            ReadingMomentText.detail(.planFinished, ayahCount: nil),
            ReadingMomentText.done,
            ReadingPlanKind.minutes(10).title,
            ReadingPlanKind.juzPerWeek(1).title,
            ReadingPlanKind.pace(pagesPerDay: 1).title
        ]
        let unkind = ["behind", "missed", "fail", "lost", "broke", "late", "should", "must", "reward", "sin"]
        let banned = ["delve", "leverage", "robust", "seamless", "crucial", "pivotal", "elevate", "unlock", "journey", "showcase"]
        for line in lines {
            let words = line.lowercased().split { !$0.isLetter }.map { String($0) }
            for word in unkind + banned {
                XCTAssertFalse(words.contains(word), "\"\(line)\" has \"\(word)\"")
            }
            XCTAssertFalse(line.contains("\u{2014}"), line)
        }
    }
}
