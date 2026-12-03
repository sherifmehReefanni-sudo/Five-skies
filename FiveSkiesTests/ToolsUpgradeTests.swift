import XCTest
@testable import FiveSkies

/// Pure logic added with the tools upgrade: Qibla extras, tasbih custom target and history,
/// the make-up count, tracker export, Hijri notable days, zakat display helpers and small formatters.
final class ToolsUpgradeTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suiteName = "ToolsUpgradeTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func utc() throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: "UTC"))
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try utc()
        return try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    // MARK: - Qibla

    func testHeadingQuality() {
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: nil), .good)
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: 5), .good)
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: QiblaGuidance.lowAccuracyThreshold), .good)
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: QiblaGuidance.lowAccuracyThreshold + 1), .low)
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: -1), .low)
        XCTAssertEqual(QiblaGuidance.headingQuality(accuracy: .nan), .low)
    }

    func testDegreesToTurnAndDetail() {
        XCTAssertEqual(QiblaGuidance.degreesToTurn(heading: 20, bearing: 58), 38)
        XCTAssertEqual(QiblaGuidance.degreesToTurn(heading: 350, bearing: 10), 20)
        XCTAssertEqual(QiblaGuidance.degreesToTurn(heading: 10, bearing: 350), 20)
        XCTAssertNil(QiblaGuidance.degreesToTurn(heading: nil, bearing: 58))
        XCTAssertNil(QiblaGuidance.degreesToTurn(heading: 20, bearing: nil))

        XCTAssertEqual(QiblaGuidance.turnDetail(heading: 20, bearing: 58), "38° to go")
        XCTAssertNil(QiblaGuidance.turnDetail(heading: 57, bearing: 58), "nothing to add once aligned")
        XCTAssertNil(QiblaGuidance.turnDetail(heading: nil, bearing: 58))
        XCTAssertEqual(QiblaGuidance.spokenTurnDetail(heading: 20, bearing: 58), "38 degrees to go")
        XCTAssertNil(QiblaGuidance.spokenTurnDetail(heading: 58, bearing: 58))
    }

    func testTickStepChangesEveryFiveDegreesInsideTheRange() {
        XCTAssertNil(QiblaGuidance.tickStep(heading: 0, bearing: 90), "too far away for ticks")
        XCTAssertNil(QiblaGuidance.tickStep(heading: nil, bearing: 90))
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 60, bearing: 90), 6)
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 62, bearing: 90), 5)
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 64, bearing: 90), 5)
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 88, bearing: 90), 0)
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 92, bearing: 90), 0)
        XCTAssertEqual(QiblaGuidance.tickStep(heading: 100, bearing: 90), -2)
    }

    func testSpokenBearing() {
        XCTAssertEqual(QiblaGuidance.spokenBearing(58.4), "58 degrees from north, north east")
        XCTAssertEqual(QiblaGuidance.spokenBearing(1), "1 degree from north, north")
    }

    func testDistanceToMakkah() {
        // The same point is no distance away.
        XCTAssertEqual(
            QiblaGuidance.distanceMetres(fromLatitude: 21.4225, longitude: 39.8262, toLatitude: 21.4225, longitude: 39.8262),
            0,
            accuracy: 0.001
        )
        // New York to Makkah is a little over ten thousand kilometres on a sphere.
        let metres = QiblaGuidance.distanceMetres(
            fromLatitude: 40.7128,
            longitude: -74.0060,
            toLatitude: Coordinate.makkah.latitude,
            longitude: Coordinate.makkah.longitude
        )
        XCTAssertEqual(metres / 1000, 10_300, accuracy: 150)
        // It agrees with the distance maths the places screens use.
        let places = PlaceDistance.metres(from: Coordinate(latitude: 40.7128, longitude: -74.0060), to: .makkah)
        XCTAssertEqual(metres, places, accuracy: 1)
    }

    func testRoundedKilometres() {
        XCTAssertEqual(QiblaGuidance.roundedKilometres(0), 0)
        XCTAssertEqual(QiblaGuidance.roundedKilometres(-5), 0)
        XCTAssertEqual(QiblaGuidance.roundedKilometres(.infinity), 0)
        XCTAssertEqual(QiblaGuidance.roundedKilometres(42_400), 42)
        XCTAssertEqual(QiblaGuidance.roundedKilometres(10_304_000), 10_300)
        XCTAssertEqual(QiblaGuidance.roundedKilometres(10_306_000), 10_310)
    }

    // MARK: - Tasbih

    func testCustomTargetParsing() {
        XCTAssertEqual(TasbihCounter.parseCustomTarget("7"), 7)
        XCTAssertEqual(TasbihCounter.parseCustomTarget(" 1000 "), 1000)
        XCTAssertEqual(TasbihCounter.parseCustomTarget("10000"), 10_000)
        XCTAssertNil(TasbihCounter.parseCustomTarget("10001"))
        XCTAssertNil(TasbihCounter.parseCustomTarget("0"))
        XCTAssertNil(TasbihCounter.parseCustomTarget("-3"))
        XCTAssertNil(TasbihCounter.parseCustomTarget(""))
        XCTAssertNil(TasbihCounter.parseCustomTarget("abc"))
        XCTAssertNil(TasbihCounter.parseCustomTarget("1.5"))
        XCTAssertNil(TasbihCounter.parseCustomTarget("1234567"))
    }

    func testCounterWithCustomTarget() {
        var counter = TasbihCounter(count: 0, target: 7, rounds: 0, customTarget: 7)
        XCTAssertEqual(counter.target, 7)
        XCTAssertTrue(counter.hasCustomTarget)
        for _ in 0..<7 {
            counter.increment()
        }
        XCTAssertEqual(counter.count, 7)
        XCTAssertEqual(counter.rounds, 1)
        XCTAssertEqual(counter.progress, 1, accuracy: 0.0001)
        counter.increment()
        XCTAssertEqual(counter.count, 1)

        // A stored target that is neither fixed nor the saved custom one falls back to the default.
        XCTAssertEqual(TasbihCounter(count: 3, target: 12, rounds: 0, customTarget: 7).target, TasbihCounter.defaultTarget)
        XCTAssertEqual(TasbihCounter(count: 3, target: 12, rounds: 0, customTarget: 0).target, TasbihCounter.defaultTarget)
        // The fixed targets still work alongside a saved custom one.
        let fixed = TasbihCounter(count: 40, target: 99, rounds: 2, customTarget: 7)
        XCTAssertEqual(fixed.target, 99)
        XCTAssertEqual(fixed.count, 40)
        XCTAssertFalse(fixed.hasCustomTarget)
        // The count never starts above the target.
        XCTAssertEqual(TasbihCounter(count: 50, target: 7, rounds: 0, customTarget: 7).count, 7)
    }

    func testSetCustomTarget() {
        var counter = TasbihCounter(count: 20, target: 33, rounds: 1)
        counter.setCustomTarget(10)
        XCTAssertEqual(counter.target, 10)
        XCTAssertEqual(counter.count, 0, "a count past the new target starts over")
        XCTAssertEqual(counter.rounds, 1)

        counter.setCustomTarget(0)
        XCTAssertEqual(counter.target, 10, "values outside the range are ignored")
        counter.setCustomTarget(20_000)
        XCTAssertEqual(counter.target, 10)

        var keeps = TasbihCounter(count: 5, target: 33, rounds: 0)
        keeps.setCustomTarget(50)
        XCTAssertEqual(keeps.count, 5)
    }

    func testResetCanBeUndoneFromASnapshot() {
        var counter = TasbihCounter(count: 12, target: 33, rounds: 3)
        let snapshot = counter
        counter.reset()
        XCTAssertEqual(counter, TasbihCounter(count: 0, target: 33, rounds: 0))
        counter = snapshot
        XCTAssertEqual(counter.count, 12)
        XCTAssertEqual(counter.rounds, 3)
    }

    func testTasbihHistoryRows() throws {
        let counter = GoalCounter(timeZone: try utc(), firstWeekday: 2)
        let today = try day(2026, 11, 26, hour: 21)
        let totals = DhikrTotals(byDay: [
            "2026-11-26": 99,
            "2026-11-24": 300,
            "2026-11-20": 33,
            "2026-11-23": 0,
            "2026-09-01": 500
        ])
        let rows = TasbihHistory.rows(totals: totals, today: today, days: 7, counter: counter)
        XCTAssertEqual(rows.map(\.key), ["2026-11-26", "2026-11-24", "2026-11-20"], "newest first, empty days left out")
        XCTAssertEqual(rows.map(\.total), [99, 300, 33])
        XCTAssertEqual(TasbihHistory.best(rows), 300)

        let short = TasbihHistory.rows(totals: totals, today: today, days: 3, counter: counter)
        XCTAssertEqual(short.map(\.key), ["2026-11-26", "2026-11-24"])
        XCTAssertEqual(TasbihHistory.rows(totals: DhikrTotals(), today: today, days: 60, counter: counter), [])
        XCTAssertEqual(TasbihHistory.best([]), 0)
        XCTAssertEqual(TasbihHistory.countText(1), "1 count")
        XCTAssertEqual(TasbihHistory.countText(250), "250 counts")
    }

    // MARK: - Tracker

    func testMakeUpStore() {
        let store = MakeUpStore(defaults: defaults)
        XCTAssertEqual(store.count, 0)
        XCTAssertEqual(store.adjust(by: 1), 1)
        XCTAssertEqual(store.adjust(by: 4), 5)
        XCTAssertEqual(store.adjust(by: -2), 3)
        XCTAssertEqual(MakeUpStore(defaults: defaults).count, 3, "the count is saved")
        XCTAssertEqual(store.adjust(by: -10), 0, "never below zero")
        XCTAssertEqual(store.set(1_000_000), MakeUpStore.range.upperBound)
        XCTAssertEqual(store.set(12), 12)
        XCTAssertTrue(BackupService.isIncluded(MakeUpStore.storageKey), "the count is part of the backup")

        XCTAssertEqual(MakeUpStore.parse(" 40 "), 40)
        XCTAssertEqual(MakeUpStore.parse("0"), 0)
        XCTAssertNil(MakeUpStore.parse(""))
        XCTAssertNil(MakeUpStore.parse("-1"))
        XCTAssertNil(MakeUpStore.parse("many"))
        XCTAssertNil(MakeUpStore.parse("1234567"))
    }

    func testTrackerExportLines() {
        let all = Set(Prayer.allCases)
        let full = TrackerDayStatus(key: "2026-11-24", prayed: all, isPaused: false, phase: .active)
        XCTAssertEqual(TrackerExport.line(for: full), "2026-11-24  5 of 5  Fajr, Dhuhr, Asr, Maghrib, Isha")

        let some = TrackerDayStatus(key: "2026-11-25", prayed: [.isha, .fajr], isPaused: false, phase: .active)
        XCTAssertEqual(TrackerExport.line(for: some), "2026-11-25  2 of 5  Fajr, Isha", "prayers are listed in day order")

        let paused = TrackerDayStatus(key: "2026-11-26", prayed: [], isPaused: true, phase: .active)
        XCTAssertEqual(TrackerExport.line(for: paused), "2026-11-26  0 of 5  paused")

        XCTAssertEqual(TrackerExport.daysText(1), "1 day")
        XCTAssertEqual(TrackerExport.daysText(0), "0 days")
    }

    func testTrackerExportText() throws {
        let calculator = StreakCalculator(timeZone: try utc())
        let today = try day(2026, 11, 26, hour: 21)
        let all = Set(Prayer.allCases)
        let history = TrackerHistory(
            days: ["2026-11-24": all, "2026-11-25": all, "2026-11-26": [.fajr]],
            pauses: [],
            calculator: calculator,
            locale: Locale(identifier: "en_US")
        )
        XCTAssertEqual(TrackerExport.exportDays(history: history, today: today).count, 3)

        let text = TrackerExport.text(history: history, today: today, makeUpCount: 4)
        let lines = text.components(separatedBy: "\n")
        XCTAssertEqual(lines.first, "Five Skies prayer record")
        XCTAssertTrue(lines.contains("Made on 2026-11-26"))
        XCTAssertTrue(lines.contains("Current streak: 2 days"))
        XCTAssertTrue(lines.contains("Best streak: 2 days"))
        XCTAssertTrue(lines.contains("Days with all five: 2"))
        XCTAssertTrue(lines.contains("Prayers marked: 11"))
        XCTAssertTrue(lines.contains("To make up: 4"))
        XCTAssertEqual(lines.last, "2026-11-26  1 of 5  Fajr")
        XCTAssertFalse(text.contains("2026-11-23"), "days before the first tracked day are left out")

        let withoutMakeUp = TrackerExport.text(history: history, today: today)
        XCTAssertFalse(withoutMakeUp.contains("To make up"))

        let empty = TrackerHistory(days: [:], pauses: [], calculator: calculator, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(TrackerExport.exportDays(history: empty, today: today), [])
        XCTAssertTrue(TrackerExport.text(history: empty, today: today).hasSuffix("Nothing marked yet."))
    }

    func testTrackerExportIsCappedAtAYear() throws {
        let calculator = StreakCalculator(timeZone: try utc())
        let today = try day(2026, 11, 26, hour: 21)
        let history = TrackerHistory(
            days: ["2020-01-01": [.fajr], "2026-11-26": [.fajr]],
            pauses: [],
            calculator: calculator,
            locale: Locale(identifier: "en_US")
        )
        XCTAssertEqual(TrackerExport.exportDays(history: history, today: today).count, TrackerExport.maxDays)
    }

    // MARK: - Hijri calendar

    func testNotableDaysComeOnlyFromHijriDateCards() throws {
        let rules = DayCardRules(timeZone: try utc(), hijriAdjustment: 0)
        var checked = 0
        var sawNotable = false
        var date = try day(2026, 1, 1)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try utc()
        for _ in 0..<400 {
            let cards = HijriNotableDays.cards(on: date, rules: rules)
            let every = rules.allCards(for: date)
            XCTAssertTrue(cards.allSatisfy { HijriNotableDays.kinds.contains($0.kind) })
            XCTAssertTrue(cards.allSatisfy { every.contains($0) }, "nothing is added to the app's own day cards")
            XCTAssertFalse(cards.contains { $0.kind == .friday || $0.kind == .monday || $0.kind == .thursday })
            if !cards.isEmpty {
                sawNotable = true
            }
            XCTAssertEqual(
                HijriNotableDays.isRamadan(date, rules: rules),
                rules.hijriDay(for: date)?.month == RamadanCalendar.ramadanMonth
            )
            checked += 1
            date = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: date))
        }
        XCTAssertEqual(checked, 400)
        XCTAssertTrue(sawNotable)
    }

    func testListedNotableDaysShowRamadanOnce() throws {
        let rules = DayCardRules(timeZone: try utc(), hijriAdjustment: 0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try utc()
        let start = try day(2026, 1, 1)
        let dates = (0..<400).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let rows = HijriNotableDays.listed(in: dates, rules: rules)

        let ramadanRows = rows.filter { $0.card.kind == .ramadan }
        XCTAssertFalse(ramadanRows.isEmpty)
        for row in ramadanRows {
            XCTAssertEqual(rules.hijriDay(for: row.date)?.day, 1)
            XCTAssertEqual(row.title, "Ramadan begins")
        }
        // 400 days hold at most two first days of Ramadan.
        XCTAssertLessThanOrEqual(ramadanRows.count, 2)
        XCTAssertFalse(rows.contains { $0.card.kind == .whiteDay }, "white days are marked on the grid, not listed")
        XCTAssertTrue(rows.contains { $0.card.kind == .eidAlFitr })
        XCTAssertTrue(rows.contains { $0.card.kind == .eidAlAdha })
        XCTAssertTrue(rows.contains { $0.card.kind == .dayOfArafah })
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count, "row ids are unique")
        for row in rows where row.card.kind != .ramadan {
            XCTAssertEqual(row.title, row.card.title)
        }
    }

    func testHijriAdjustmentText() {
        XCTAssertEqual(HijriNotableDays.adjustmentText(1), "+1 day")
        XCTAssertEqual(HijriNotableDays.adjustmentText(2), "+2 days")
        XCTAssertEqual(HijriNotableDays.adjustmentText(-1), "-1 day")
        XCTAssertEqual(HijriNotableDays.adjustmentText(-2), "-2 days")
    }

    // MARK: - Ramadan

    func testRamadanProgress() throws {
        XCTAssertEqual(RamadanProgress.fraction(day: 15), 0.5, accuracy: 0.0001)
        XCTAssertEqual(RamadanProgress.fraction(day: 30), 1, accuracy: 0.0001)
        XCTAssertEqual(RamadanProgress.fraction(day: 45), 1, accuracy: 0.0001)
        XCTAssertEqual(RamadanProgress.fraction(day: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(RamadanProgress.fraction(day: -3), 0, accuracy: 0.0001)

        let start = try day(2026, 2, 20, hour: 5)
        XCTAssertEqual(RamadanProgress.lengthText(from: start, to: start.addingTimeInterval(13 * 3600 + 5 * 60)), "13h 5m")
        XCTAssertEqual(RamadanProgress.lengthText(from: start, to: start.addingTimeInterval(45 * 60)), "45m")
        XCTAssertEqual(RamadanProgress.lengthText(from: start, to: start.addingTimeInterval(-60)), "0m")
    }

    // MARK: - Zakat

    func testZakatBreakdownHelpers() {
        let locale = Locale(identifier: "en_US")
        let inputs = ZakatInputs(cash: 1000, goldAndSilver: 500, investments: 250, owedToYou: 50, debts: 300)
        XCTAssertEqual(ZakatBreakdown.assets(inputs), 1800)
        XCTAssertEqual(ZakatBreakdown.assets(inputs) - inputs.debts, ZakatCalculator.netWealth(inputs))

        XCTAssertEqual(ZakatBreakdown.tidy("1234.5", locale: locale), "1,234.5")
        XCTAssertEqual(ZakatBreakdown.tidy("1,234.567", locale: locale), "1,234.57")
        XCTAssertEqual(ZakatBreakdown.tidy("", locale: locale), "")
        XCTAssertEqual(ZakatBreakdown.tidy("abc", locale: locale), "")
        XCTAssertEqual(ZakatBreakdown.tidy("0", locale: locale), "")
        // A tidied amount reads back as the same number.
        XCTAssertEqual(ZakatCalculator.parse(ZakatBreakdown.tidy("98765.4", locale: locale), locale: locale), Decimal(string: "98765.4"))

        XCTAssertEqual(ZakatBreakdown.currencySymbol(locale: locale), "$")
        XCTAssertEqual(ZakatBreakdown.minus(0, locale: locale), ZakatCalculator.formatted(0, locale: locale))
        XCTAssertEqual(ZakatBreakdown.minus(250, locale: locale), "-" + ZakatCalculator.formatted(250, locale: locale))
        XCTAssertEqual(ZakatBreakdown.signed(-40, locale: locale), "-" + ZakatCalculator.formatted(40, locale: locale))
        XCTAssertEqual(ZakatBreakdown.signed(40, locale: locale), ZakatCalculator.formatted(40, locale: locale))

        XCTAssertEqual(ZakatField.assets + ZakatField.liabilities, ZakatField.allCases, "every field is on the form once, in order")
    }

    // MARK: - Sources

    func testSourcesVersionText() {
        XCTAssertEqual(SourcesVersion.text(version: "1.2", build: "34"), "Version 1.2 (34)")
        XCTAssertEqual(SourcesVersion.text(version: "1.2", build: nil), "Version 1.2")
        XCTAssertEqual(SourcesVersion.text(version: "1.2", build: " "), "Version 1.2")
        XCTAssertNil(SourcesVersion.text(version: nil, build: "34"))
        XCTAssertNil(SourcesVersion.text(version: "", build: "34"))
    }
}
