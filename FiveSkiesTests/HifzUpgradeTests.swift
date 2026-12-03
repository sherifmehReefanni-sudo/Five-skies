import SwiftUI
import XCTest
@testable import FiveSkies

/// Round D4 Memorize: the review schedule with 60 days and three answers, whole word hiding,
/// the daily session plan and length, the streak, progress counts, and what the store keeps.
/// Dates are fixed and injected. Test strings are built from code points; no Arabic in source.
final class HifzUpgradeTests: XCTestCase {
    // MARK: - Helpers

    private func newYork() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        return calendar
    }

    private func date(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0,
        in calendar: Calendar
    ) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func parts(_ date: Date, in calendar: Calendar) -> [Int] {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return [c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? -1, c.minute ?? -1]
    }

    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "HifzUpgradeTests.\(UUID().uuidString)"
        return (try XCTUnwrap(UserDefaults(suiteName: suite)), suite)
    }

    private static func scalar(_ value: UInt32) -> String {
        String(UnicodeScalar(value)!)
    }

    /// Letter, mark, letter: a three scalar word of the Arabic block.
    private static func word(_ first: UInt32, _ second: UInt32) -> String {
        scalar(first) + scalar(0x064E) + scalar(second)
    }

    /// Four words, the third followed by a pause mark standing as its own token.
    private static var sampleText: String {
        [word(0x0628, 0x0633), word(0x0645, 0x0644), word(0x0633, 0x0645), scalar(0x06D6), word(0x0644, 0x0628)]
            .joined(separator: " ")
    }

    // MARK: - Schedule

    func testIntervalsAddSixtyDays() {
        XCTAssertEqual(HifzSchedule.intervals, [1, 3, 7, 14, 30, 60])
        XCTAssertEqual((0...7).map { HifzSchedule.interval(forStage: $0) }, [1, 3, 7, 14, 30, 60, 60, 60])
        XCTAssertEqual(HifzSchedule.interval(forStage: -3), 1)
        XCTAssertEqual(HifzSchedule.lastStage, 5)
    }

    func testStageAfterEachAnswer() {
        XCTAssertEqual(HifzSchedule.stage(after: 0, grade: .knewIt), 1)
        XCTAssertEqual(HifzSchedule.stage(after: 4, grade: .knewIt), 5)
        XCTAssertEqual(HifzSchedule.stage(after: 5, grade: .knewIt), 5)
        XCTAssertEqual(HifzSchedule.stage(after: 3, grade: .almost), 3)
        XCTAssertEqual(HifzSchedule.stage(after: 5, grade: .notYet), 0)
        XCTAssertEqual(HifzSchedule.stage(after: -2, grade: .almost), 0)
        XCTAssertEqual(HifzSchedule.stage(after: 99, grade: .almost), 5)
    }

    func testKnowingItEachTimeGivesTheWholeLadder() throws {
        let calendar = try newYork()
        let marked = try date(2026, 1, 1, 9, 0, in: calendar)
        var stage = 0
        var next = MemorizeReview.day(HifzSchedule.interval(forStage: 0), after: marked, calendar: calendar)
        var previous = calendar.startOfDay(for: marked)
        var gaps: [Int] = []
        for _ in 0..<8 {
            gaps.append(calendar.dateComponents([.day], from: previous, to: next).day ?? -1)
            previous = next
            let answer = HifzSchedule.next(stage: stage, grade: .knewIt, from: next.addingTimeInterval(20 * 3_600), calendar: calendar)
            stage = answer.stage
            next = answer.date
        }
        XCTAssertEqual(gaps, [1, 3, 7, 14, 30, 60, 60, 60])
    }

    func testNotYetGoesBackToTomorrowAndAlmostKeepsTheGap() throws {
        let calendar = try newYork()
        let from = try date(2026, 6, 1, 15, 0, in: calendar)
        let reset = HifzSchedule.next(stage: 5, grade: .notYet, from: from, calendar: calendar)
        XCTAssertEqual(reset.stage, 0)
        XCTAssertEqual(parts(reset.date, in: calendar), [2026, 6, 2, 0, 0])

        let same = HifzSchedule.next(stage: 2, grade: .almost, from: from, calendar: calendar)
        XCTAssertEqual(same.stage, 2)
        XCTAssertEqual(parts(same.date, in: calendar), [2026, 6, 8, 0, 0])
    }

    func testScheduleCrossesAClockChangeByCalendarDay() throws {
        let calendar = try newYork()
        // Clocks go back on Nov 1, 2026 in New York.
        let from = try date(2026, 10, 31, 22, 0, in: calendar)
        let next = HifzSchedule.next(stage: 0, grade: .knewIt, from: from, calendar: calendar)
        XCTAssertEqual(parts(next.date, in: calendar), [2026, 11, 3, 0, 0])
    }

    func testExplanationListsEveryGap() {
        let line = HifzSchedule.explanation
        for days in HifzSchedule.intervals {
            XCTAssertTrue(line.contains(String(days)), "Missing \(days)")
        }
        XCTAssertFalse(line.contains("\u{2014}"))
    }

    // MARK: - Whole word hiding

    func testHiddenWordsByLevel() {
        XCTAssertEqual(HifzHideLevel.showAll.hiddenWords(wordCount: 5), [])
        XCTAssertEqual(HifzHideLevel.everySecond.hiddenWords(wordCount: 5), [1, 3])
        XCTAssertEqual(HifzHideLevel.everySecond.hiddenWords(wordCount: 6), [1, 3, 5])
        XCTAssertEqual(HifzHideLevel.firstWordOnly.hiddenWords(wordCount: 5), [1, 2, 3, 4])
        XCTAssertEqual(HifzHideLevel.hideAll.hiddenWords(wordCount: 5), [0, 1, 2, 3, 4])
    }

    func testHiddenWordsOnShortAyahs() {
        for level in HifzHideLevel.allCases {
            XCTAssertEqual(level.hiddenWords(wordCount: 0), [])
            XCTAssertEqual(level.hiddenWords(wordCount: -1), [])
        }
        XCTAssertEqual(HifzHideLevel.everySecond.hiddenWords(wordCount: 1), [])
        XCTAssertEqual(HifzHideLevel.firstWordOnly.hiddenWords(wordCount: 1), [])
        XCTAssertEqual(HifzHideLevel.hideAll.hiddenWords(wordCount: 1), [0])
    }

    func testLevelsGetHarderInOrder() {
        XCTAssertEqual(HifzHideLevel.allCases, [.showAll, .everySecond, .firstWordOnly, .hideAll])
        XCTAssertEqual(HifzHideLevel.showAll.harder, .everySecond)
        XCTAssertEqual(HifzHideLevel.everySecond.harder, .firstWordOnly)
        XCTAssertEqual(HifzHideLevel.firstWordOnly.harder, .hideAll)
        XCTAssertNil(HifzHideLevel.hideAll.harder)
        var previous = -1
        for level in HifzHideLevel.allCases {
            let hidden = level.hiddenWords(wordCount: 9).count
            XCTAssertGreaterThan(hidden, previous)
            previous = hidden
        }
    }

    func testWordOffsetsFollowTheSplitterAndKeepTheText() {
        let text = Self.sampleText
        let words = HifzWords(text: text)
        XCTAssertEqual(words.text, text)
        XCTAssertEqual(words.count, AyahWordSplitter.wordCount(in: text))
        XCTAssertEqual(words.count, 4)
        // Three scalars per word; the pause mark joins the third word.
        XCTAssertEqual(words.offsets, [0..<3, 4..<7, 8..<13, 14..<17])
        // No word range holds a space.
        let scalars = Array(text.unicodeScalars)
        let space: Unicode.Scalar = " "
        for offsets in words.offsets where offsets.count == 3 {
            XCTAssertFalse(scalars[offsets].contains(space))
        }
    }

    func testDrawingNeverChangesTheString() {
        let text = Self.sampleText
        let words = HifzWords(text: text)
        for level in HifzHideLevel.allCases {
            let drawn = HifzAyahText.attributed(
                words,
                hidden: level.hiddenWords(wordCount: words.count),
                flagged: [0, 2, 40],
                selected: 1
            )
            XCTAssertEqual(String(drawn.characters), text, "\(level)")
            XCTAssertEqual(Array(String(drawn.characters).unicodeScalars), Array(text.unicodeScalars))
        }
    }

    func testHiddenWordsAreCoveredWholeAndTheRestIsLeftAlone() {
        let text = Self.sampleText
        let words = HifzWords(text: text)
        let drawn = HifzAyahText.attributed(words, hidden: [1], flagged: [], selected: nil)
        var cleared = 0
        for run in drawn.runs {
            let ink: Color? = run.foregroundColor
            if ink == Color.clear {
                cleared += drawn[run.range].unicodeScalars.count
            }
        }
        XCTAssertEqual(cleared, 3, "Exactly the three scalars of word two are covered")

        let plain = HifzAyahText.attributed(words, hidden: [], flagged: [], selected: nil)
        XCTAssertEqual(plain, AttributedString(text))
    }

    // MARK: - Session plan

    func testNewAyahsSkipKnownOnes() {
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 7, known: [], limit: 3), [1, 2, 3])
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 7, known: [1, 2, 4], limit: 3), [3, 5, 6])
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 3, known: [1, 2, 3], limit: 3), [])
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 0, known: [], limit: 3), [])
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 7, known: [], limit: 0), [])
        XCTAssertEqual(HifzSessionPlan.newAyahs(ayahCount: 2, known: [], limit: 10), [1, 2])
    }

    func testChainsBuildOneTwoThenOneTwoThree() {
        XCTAssertEqual(
            HifzSessionPlan.steps(newAyahs: [1, 2, 3]),
            [.learn(1), .learn(2), .chain([1, 2]), .learn(3), .chain([1, 2, 3])]
        )
        XCTAssertEqual(HifzSessionPlan.steps(newAyahs: [5]), [.learn(5)])
        XCTAssertEqual(HifzSessionPlan.steps(newAyahs: []), [])
    }

    func testAnchorJoinsTodayToTheAyahBefore() {
        XCTAssertEqual(HifzSessionPlan.anchor(firstNew: 4, known: [1, 2, 3]), 3)
        XCTAssertNil(HifzSessionPlan.anchor(firstNew: 4, known: [1, 2]))
        XCTAssertNil(HifzSessionPlan.anchor(firstNew: 1, known: []))
        XCTAssertNil(HifzSessionPlan.anchor(firstNew: nil, known: [1]))
        XCTAssertEqual(
            HifzSessionPlan.steps(newAyahs: [4, 5], anchor: 3),
            [.learn(4), .chain([3, 4]), .learn(5), .chain([3, 4, 5])]
        )
    }

    func testChainsHoldOnlyNeighboursAndStayShort() {
        // Ayah 3 is already known, so 2 and 4 are not joined.
        XCTAssertEqual(
            HifzSessionPlan.steps(newAyahs: [1, 2, 4, 5]),
            [.learn(1), .learn(2), .chain([1, 2]), .learn(4), .learn(5), .chain([4, 5])]
        )
        let long = HifzSessionPlan.steps(newAyahs: Array(1...8))
        XCTAssertEqual(long.last, .chain([4, 5, 6, 7, 8]))
        for step in long {
            XCTAssertLessThanOrEqual(step.ayahs.count, HifzSessionPlan.longestChain)
        }
        XCTAssertEqual(HifzSessionPlan.learnedCount(before: 3, in: long), 2)
        XCTAssertEqual(HifzSessionPlan.learnedCount(before: 0, in: long), 0)
    }

    // MARK: - Session length

    func testLengthChoices() {
        XCTAssertEqual(HifzSessionLength.allCases.compactMap(\.minutes), [5, 10, 20])
        XCTAssertEqual(HifzSessionLength.allCases.compactMap(\.ayahs), [3, 5, 10])
        XCTAssertEqual(HifzSessionLength.stored(nil), .minutes10)
        XCTAssertEqual(HifzSessionLength.stored("nonsense"), .minutes10)
        XCTAssertEqual(HifzSessionLength.stored("ayahs5"), .ayahs5)
        XCTAssertEqual(HifzSessionLength.ayahs5.mostNewAyahs, 5)
        for length in HifzSessionLength.allCases {
            XCTAssertFalse(length.title.isEmpty)
            XCTAssertGreaterThanOrEqual(length.mostNewAyahs, 1)
        }
        XCTAssertEqual(HifzRepeat.choices, [3, 5, 7, 10])
        XCTAssertEqual(HifzRepeat.stored(7), 7)
        XCTAssertEqual(HifzRepeat.stored(4), 3)
    }

    func testLengthIsCheckedBetweenAyahs() throws {
        let calendar = try newYork()
        let start = try date(2026, 12, 3, 20, 0, in: calendar)
        let later = start.addingTimeInterval(4 * 60)
        let over = start.addingTimeInterval(5 * 60)

        // The first ayah always may start.
        XCTAssertTrue(HifzSessionLength.minutes5.allowsAnother(done: 0, startedAt: start, now: over.addingTimeInterval(3_600)))
        XCTAssertTrue(HifzSessionLength.minutes5.allowsAnother(done: 1, startedAt: start, now: later))
        XCTAssertFalse(HifzSessionLength.minutes5.allowsAnother(done: 1, startedAt: start, now: over))
        XCTAssertTrue(HifzSessionLength.minutes10.allowsAnother(done: 6, startedAt: start, now: over))

        XCTAssertTrue(HifzSessionLength.ayahs3.allowsAnother(done: 2, startedAt: start, now: over.addingTimeInterval(86_400)))
        XCTAssertFalse(HifzSessionLength.ayahs3.allowsAnother(done: 3, startedAt: start, now: start))
    }

    // MARK: - Streak

    func testDayKeysFollowTheCalendar() throws {
        let calendar = try newYork()
        XCTAssertEqual(HifzDay.key(for: try date(2026, 12, 3, 23, 59, in: calendar), calendar: calendar), 20_261_203)
        XCTAssertEqual(HifzDay.key(for: try date(2026, 12, 4, 0, 1, in: calendar), calendar: calendar), 20_261_204)
    }

    func testStreakCountsDaysInARow() throws {
        let calendar = try newYork()
        let today = try date(2026, 12, 3, 8, 0, in: calendar)
        XCTAssertEqual(HifzStreak.current(days: [], today: today, calendar: calendar), 0)
        XCTAssertEqual(HifzStreak.current(days: [20_261_203], today: today, calendar: calendar), 1)
        XCTAssertEqual(HifzStreak.current(days: [20_261_201, 20_261_202, 20_261_203], today: today, calendar: calendar), 3)
        // Today not done yet: yesterday's run still stands.
        XCTAssertEqual(HifzStreak.current(days: [20_261_201, 20_261_202], today: today, calendar: calendar), 2)
        // A whole day missed ends it.
        XCTAssertEqual(HifzStreak.current(days: [20_261_130, 20_261_201], today: today, calendar: calendar), 0)
        // Across a month end, with a gap further back.
        XCTAssertEqual(
            HifzStreak.current(days: [20_261_128, 20_261_130, 20_261_201, 20_261_202, 20_261_203], today: today, calendar: calendar),
            4
        )
    }

    // MARK: - Progress counts

    func testSurahAndJuzCounts() {
        let known = [AyahRef(sura: 1, aya: 1), AyahRef(sura: 1, aya: 2), AyahRef(sura: 2, aya: 1), AyahRef(sura: 3, aya: 2)]
        let counts = [1: 2, 2: 3, 3: 4]
        let bySura = HifzProgressMath.knownBySura(known)
        XCTAssertEqual(bySura, [1: 2, 2: 1, 3: 1])
        XCTAssertEqual(HifzProgressMath.surahsCompleted(knownBySura: bySura, ayahCounts: counts), 1)
        XCTAssertEqual(HifzProgressMath.surahsCompleted(knownBySura: [9: 4], ayahCounts: counts), 0)

        // Nine ayahs in three juz starting at 0, 4 and 6.
        let starts = [0, 4, 6]
        XCTAssertEqual(HifzProgressMath.juzSizes(startIndexes: starts, totalAyahs: 9), [4, 2, 3])
        XCTAssertEqual(HifzProgressMath.juzPosition(of: 0, startIndexes: starts), 0)
        XCTAssertEqual(HifzProgressMath.juzPosition(of: 3, startIndexes: starts), 0)
        XCTAssertEqual(HifzProgressMath.juzPosition(of: 4, startIndexes: starts), 1)
        XCTAssertEqual(HifzProgressMath.juzPosition(of: 8, startIndexes: starts), 2)
        XCTAssertNil(HifzProgressMath.juzPosition(of: -1, startIndexes: starts))
        XCTAssertNil(HifzProgressMath.juzPosition(of: 2, startIndexes: []))
        XCTAssertEqual(HifzProgressMath.juzKnown(knownIndexes: [0, 1, 2, 6], startIndexes: starts), [3, 0, 1])

        let summary = HifzProgressMath.summary(
            known: known,
            ayahCounts: counts,
            knownIndexes: [0, 1, 2, 6],
            juzStartIndexes: starts,
            streak: 2
        )
        XCTAssertEqual(summary.ayahsKnown, 4)
        XCTAssertEqual(summary.ayahsTotal, 9)
        XCTAssertEqual(summary.surahsCompleted, 1)
        XCTAssertEqual(summary.surahsStarted, 3)
        XCTAssertEqual(summary.juzStarted, 2)
        XCTAssertEqual(summary.juzCompleted, 0)
        XCTAssertEqual(summary.streak, 2)
        XCTAssertEqual(summary.fraction, 4.0 / 9.0, accuracy: 0.0001)
    }

    func testFractionsStayBetweenZeroAndOne() {
        XCTAssertEqual(HifzProgressMath.fraction(known: 0, total: 0), 0)
        XCTAssertEqual(HifzProgressMath.fraction(known: 5, total: 0), 0)
        XCTAssertEqual(HifzProgressMath.fraction(known: 9, total: 7), 1)
        XCTAssertEqual(HifzProgressMath.fraction(known: -2, total: 7), 0)
        XCTAssertEqual(HifzProgressMath.fraction(known: 7, total: 7), 1)
        var full = HifzProgressSummary()
        full.juzKnown = [4, 1]
        full.juzSizes = [4, 2]
        XCTAssertEqual(full.juzCompleted, 1)
    }

    // MARK: - Words on screen

    func testScreenWords() {
        XCTAssertEqual(HifzText.newLine(suraName: nil, ayahs: []), "Choose a surah below to begin")
        XCTAssertEqual(HifzText.newLine(suraName: "Name", ayahs: [3]), "Name, ayah 3")
        XCTAssertEqual(HifzText.newLine(suraName: "Name", ayahs: [3, 4]), "Name, from ayah 3")
        XCTAssertTrue(HifzText.newLine(suraName: "Name", ayahs: []).hasPrefix("Name is complete"))
        XCTAssertEqual(HifzText.chainTitle([1, 2, 3]), "Join ayahs 1 to 3")
        XCTAssertEqual(HifzText.hiddenLabel(hidden: 2, of: 5), "Ayah text, 2 of 5 words hidden")
        XCTAssertEqual(HifzText.hiddenLabel(hidden: 5, of: 5), "Ayah text hidden")
        XCTAssertEqual(HifzGrade.allCases.map(\.title), ["Not yet", "Almost", "Knew it"])
        XCTAssertTrue(LearnReviewText.empty.contains("60"))
    }

    // MARK: - Store: answers

    @MainActor
    func testGradingAnAyahNotKnownYet() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let calendar = try newYork()
        let now = try date(2026, 12, 3, 20, 0, in: calendar)
        let store = MemorizeProgressStore(defaults: defaults, now: now, calendar: calendar)
        let first = AyahRef(sura: 112, aya: 1)
        let second = AyahRef(sura: 112, aya: 2)
        let third = AyahRef(sura: 112, aya: 3)

        store.recordGrade(first, grade: .knewIt, at: now, calendar: calendar)
        store.recordGrade(second, grade: .almost, at: now, calendar: calendar)
        store.recordGrade(third, grade: .notYet, at: now, calendar: calendar)

        XCTAssertEqual(store.status(for: first), .known)
        XCTAssertEqual(store.schedule(for: first)?.reviewStage, 0)
        XCTAssertEqual(parts(try XCTUnwrap(store.schedule(for: first)?.nextReview), in: calendar), [2026, 12, 4, 0, 0])
        XCTAssertEqual(store.status(for: second), .learning)
        XCTAssertEqual(store.status(for: third), .learning)
        XCTAssertEqual(store.knownRefs, [first])
        XCTAssertEqual(store.knownAyahs(inSura: 112), [1])
        XCTAssertEqual(store.knownAyahs(inSura: 113), [])
    }

    @MainActor
    func testGradingAKnownAyahWalksToSixtyDays() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let calendar = try newYork()
        let ref = AyahRef(sura: 1, aya: 1)
        var now = try date(2026, 1, 1, in: calendar)
        let store = MemorizeProgressStore(defaults: defaults, now: now, calendar: calendar)
        store.markKnown(ref, at: now, calendar: calendar)

        var stages: [Int] = []
        for _ in 0..<7 {
            now = try XCTUnwrap(store.schedule(for: ref)?.nextReview).addingTimeInterval(9 * 3_600)
            XCTAssertEqual(store.dueForReview(now: now, calendar: calendar), [ref])
            store.recordGrade(ref, grade: .knewIt, at: now, calendar: calendar)
            stages.append(store.schedule(for: ref)?.reviewStage ?? -1)
            XCTAssertEqual(store.dueForReview(now: now, calendar: calendar), [])
        }
        XCTAssertEqual(stages, [1, 2, 3, 4, 5, 5, 5])
        let last = try XCTUnwrap(store.schedule(for: ref)?.nextReview)
        XCTAssertEqual(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: last).day, 60)
    }

    @MainActor
    func testAnswersBeforeTheDueDayChangeNothingExceptNotYet() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let calendar = try newYork()
        let ref = AyahRef(sura: 2, aya: 255)
        let marked = try date(2026, 4, 1, in: calendar)
        let store = MemorizeProgressStore(defaults: defaults, now: marked, calendar: calendar)
        store.markKnown(ref, at: marked, calendar: calendar)
        store.recordGrade(ref, grade: .knewIt, at: try date(2026, 4, 2, in: calendar), calendar: calendar)
        let schedule = try XCTUnwrap(store.schedule(for: ref))
        XCTAssertEqual(schedule.reviewStage, 1)

        // Practised again the same evening: not due, so the review does not move.
        let evening = try date(2026, 4, 2, 21, 0, in: calendar)
        store.recordGrade(ref, grade: .knewIt, at: evening, calendar: calendar)
        store.recordGrade(ref, grade: .almost, at: evening, calendar: calendar)
        XCTAssertEqual(store.schedule(for: ref), schedule)

        store.recordGrade(ref, grade: .notYet, at: evening, calendar: calendar)
        let reset = try XCTUnwrap(store.schedule(for: ref))
        XCTAssertEqual(store.status(for: ref), .known, "Not yet keeps the ayah known")
        XCTAssertEqual(reset.reviewStage, 0)
        XCTAssertEqual(reset.knownSince, marked)
        XCTAssertEqual(parts(try XCTUnwrap(reset.nextReview), in: calendar), [2026, 4, 3, 0, 0])
    }

    @MainActor
    func testAlmostOnADueAyahKeepsItsGap() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let calendar = try newYork()
        let ref = AyahRef(sura: 36, aya: 1)
        let marked = try date(2026, 4, 1, in: calendar)
        let store = MemorizeProgressStore(defaults: defaults, now: marked, calendar: calendar)
        store.markKnown(ref, at: marked, calendar: calendar)
        store.recordGrade(ref, grade: .knewIt, at: try date(2026, 4, 2, in: calendar), calendar: calendar)
        store.recordGrade(ref, grade: .almost, at: try date(2026, 4, 5, in: calendar), calendar: calendar)
        let schedule = try XCTUnwrap(store.schedule(for: ref))
        XCTAssertEqual(schedule.reviewStage, 1)
        XCTAssertEqual(parts(try XCTUnwrap(schedule.nextReview), in: calendar), [2026, 4, 8, 0, 0])
    }

    // MARK: - Store: mistake notes

    @MainActor
    func testFlagsAreStoredAsIndexesAndSurviveAReload() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let ref = AyahRef(sura: 2, aya: 255)
        let store = MemorizeProgressStore(defaults: defaults)
        XCTAssertEqual(store.flagged(for: ref), [])

        store.toggleFlag(ref, word: 4)
        store.toggleFlag(ref, word: 1)
        store.toggleFlag(ref, word: -1)
        XCTAssertEqual(store.flagged(for: ref), [1, 4])
        XCTAssertEqual(store.status(for: ref), .learning, "A flagged ayah with no mark becomes learning")

        let data = try XCTUnwrap(defaults.data(forKey: MemorizeProgressStore.storageKey))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let entry = try XCTUnwrap(json.first)
        XCTAssertEqual(Set(entry.keys), ["sura", "aya", "status", "flagged"])
        XCTAssertEqual(entry["flagged"] as? [Int], [1, 4])

        let reloaded = MemorizeProgressStore(defaults: defaults)
        XCTAssertEqual(reloaded.flagged(for: ref), [1, 4])

        reloaded.toggleFlag(ref, word: 1)
        reloaded.toggleFlag(ref, word: 4)
        XCTAssertEqual(reloaded.flagged(for: ref), [])
        XCTAssertEqual(MemorizeProgressStore(defaults: defaults).flagged(for: ref), [])
    }

    @MainActor
    func testFlagsOutliveKnownAndItsUndo() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let ref = AyahRef(sura: 67, aya: 1)
        let plain = AyahRef(sura: 67, aya: 2)
        let store = MemorizeProgressStore(defaults: defaults)
        store.toggleFlag(ref, word: 2)
        store.markKnown(ref)
        store.markKnown(plain)
        XCTAssertEqual(store.flagged(for: ref), [2])
        XCTAssertEqual(store.status(for: ref), .known)

        // Undo from the reader: the mark goes, the note stays.
        store.clear(ref)
        store.clear(plain)
        XCTAssertEqual(store.status(for: ref), .learning)
        XCTAssertNil(store.schedule(for: ref))
        XCTAssertEqual(store.flagged(for: ref), [2])
        XCTAssertNil(store.status(for: plain))

        let reloaded = MemorizeProgressStore(defaults: defaults)
        XCTAssertEqual(reloaded.flagged(for: ref), [2])
        XCTAssertEqual(reloaded.status(for: ref), .learning)
        XCTAssertNil(reloaded.status(for: plain))
    }

    @MainActor
    func testEarlierDataLoadsUntouched() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // Round E3 format: no flags, a five step stage.
        let json = #"[{"sura":1,"aya":1,"status":"learning"},{"sura":2,"aya":255,"status":"known","reviewStage":4,"knownSince":700000000,"nextReview":800000000}]"#
        defaults.set(Data(json.utf8), forKey: MemorizeProgressStore.storageKey)
        let store = MemorizeProgressStore(defaults: defaults)
        let known = AyahRef(sura: 2, aya: 255)
        XCTAssertEqual(store.status(for: AyahRef(sura: 1, aya: 1)), .learning)
        XCTAssertEqual(store.status(for: known), .known)
        XCTAssertEqual(store.schedule(for: known)?.reviewStage, 4)
        XCTAssertEqual(store.schedule(for: known)?.knownSince, Date(timeIntervalSinceReferenceDate: 700_000_000))
        XCTAssertEqual(store.schedule(for: known)?.nextReview, Date(timeIntervalSinceReferenceDate: 800_000_000))
        XCTAssertTrue(store.flaggedWords.isEmpty)
        XCTAssertTrue(store.activeDays.isEmpty)

        // The old top stage moves on to the new 60 day step.
        let calendar = try newYork()
        let now = Date(timeIntervalSinceReferenceDate: 800_100_000)
        store.recordGrade(known, grade: .knewIt, at: now, calendar: calendar)
        XCTAssertEqual(store.schedule(for: known)?.reviewStage, 5)
        let next = try XCTUnwrap(store.schedule(for: known)?.nextReview)
        XCTAssertEqual(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: next).day, 60)
    }

    // MARK: - Store: days with practice

    @MainActor
    func testPracticeDaysFeedTheStreakAndPersist() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let calendar = try newYork()
        let store = MemorizeProgressStore(defaults: defaults)
        let ref = AyahRef(sura: 114, aya: 1)
        XCTAssertEqual(store.streak(now: try date(2026, 12, 3, in: calendar), calendar: calendar), 0)

        store.recordGrade(ref, grade: .almost, at: try date(2026, 12, 1, 22, 0, in: calendar), calendar: calendar)
        store.recordActivity(at: try date(2026, 12, 2, 6, 0, in: calendar), calendar: calendar)
        store.recordActivity(at: try date(2026, 12, 2, 23, 0, in: calendar), calendar: calendar)
        store.recordGrade(ref, grade: .knewIt, at: try date(2026, 12, 3, 7, 0, in: calendar), calendar: calendar)

        XCTAssertEqual(store.activeDays, [20_261_201, 20_261_202, 20_261_203])
        XCTAssertEqual(store.streak(now: try date(2026, 12, 3, 9, 0, in: calendar), calendar: calendar), 3)
        XCTAssertEqual(store.streak(now: try date(2026, 12, 4, 9, 0, in: calendar), calendar: calendar), 3)
        XCTAssertEqual(store.streak(now: try date(2026, 12, 5, 9, 0, in: calendar), calendar: calendar), 0)

        XCTAssertEqual(defaults.array(forKey: MemorizeProgressStore.activeDaysKey) as? [Int], [20_261_201, 20_261_202, 20_261_203])
        let reloaded = MemorizeProgressStore(defaults: defaults)
        XCTAssertEqual(reloaded.activeDays, store.activeDays)
        // Marks never touch the days, and the days never touch the marks.
        XCTAssertEqual(reloaded.status(for: ref), .known)
    }
}
