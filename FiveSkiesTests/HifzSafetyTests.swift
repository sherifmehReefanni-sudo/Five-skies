import SwiftUI
import XCTest
@testable import FiveSkies

/// Memorize: hidden words over the real bundled text, and nothing saved is ever lost (review of
/// Dec 23: H1, S1 to S4, S6, S7). The Arabic comes from the bundled Quran file only.
@MainActor
final class HifzSafetyTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "HifzSafetyTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) throws -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, in calendar: Calendar) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    private func store() -> MemorizeProgressStore {
        MemorizeProgressStore(defaults: defaults)
    }

    // MARK: - The Quran text rule, over every ayah

    func testEveryAyahKeepsItsTextAtEveryLevel() throws {
        let data = try QuranBundle.load()
        XCTAssertEqual(data.ayahCount, 6_236)
        for ayah in data.ayahsBySura.joined() {
            let stored = ayah.displayText
            let words = HifzWords(text: stored)
            XCTAssertTrue(words.text.unicodeScalars.elementsEqual(stored.unicodeScalars))
            for level in HifzHideLevel.allCases {
                let drawn = HifzAyahText.attributed(
                    words,
                    hidden: level.hiddenWords(wordCount: words.count),
                    flagged: [0],
                    selected: nil
                )
                XCTAssertTrue(
                    drawn.unicodeScalars.elementsEqual(stored.unicodeScalars),
                    "\(ayah.sura):\(ayah.number) changed at \(level)"
                )
            }
        }
    }

    func testWordsNeverCutALetterFromItsMarks() throws {
        for ayah in try QuranBundle.load().ayahsBySura.joined() {
            let words = HifzWords(text: ayah.displayText)
            let scalars = Array(ayah.displayText.unicodeScalars)
            XCTAssertGreaterThan(words.count, 0, "\(ayah.sura):\(ayah.number)")
            var end = 0
            for word in words.offsets {
                XCTAssertGreaterThanOrEqual(word.lowerBound, end)
                end = word.upperBound
                // A word starts after a space (or at the start) and stops before one (or at the end).
                XCTAssertTrue(word.lowerBound == 0 || scalars[word.lowerBound - 1] == " ")
                XCTAssertTrue(word.upperBound == scalars.count || scalars[word.upperBound] == " ")
            }
        }
    }

    /// H1: at any level but "All", some of every ayah is covered.
    func testNoAyahIsShownWholeWhileReciting() throws {
        for ayah in try QuranBundle.load().ayahsBySura.joined() {
            let count = HifzWords(text: ayah.displayText).count
            for level in HifzHideLevel.allCases where level != .showAll {
                XCTAssertFalse(level.hiddenWords(wordCount: count).isEmpty, "\(ayah.sura):\(ayah.number) at \(level)")
            }
        }
    }

    // MARK: - S1: restore

    /// Three hundred known ayahs come back from a backup; one more mark makes 301, not 1.
    func testAMarkAfterARestoreIsAddedToTheRestoredList() throws {
        let live = store()
        live.markKnown(AyahRef(sura: 1, aya: 1))

        let otherSuite = suiteName + ".other"
        let otherDefaults = try XCTUnwrap(UserDefaults(suiteName: otherSuite))
        defer { otherDefaults.removePersistentDomain(forName: otherSuite) }
        let other = MemorizeProgressStore(defaults: otherDefaults)
        for aya in 1...280 {
            other.markKnown(AyahRef(sura: 2, aya: aya))
        }
        for aya in 1...20 {
            other.markKnown(AyahRef(sura: 3, aya: aya))
        }
        other.toggleFlag(AyahRef(sura: 2, aya: 5), word: 1)
        other.recordActivity()

        // What Restore does: the saved values change under the store that is already loaded.
        defaults.set(otherDefaults.data(forKey: MemorizeProgressStore.storageKey), forKey: MemorizeProgressStore.storageKey)
        defaults.set(otherDefaults.array(forKey: MemorizeProgressStore.activeDaysKey), forKey: MemorizeProgressStore.activeDaysKey)
        let reloaded = expectation(description: "store read the restored values")
        let watch = live.$statuses.dropFirst().sink { _ in reloaded.fulfill() }
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        wait(for: [reloaded], timeout: 5)
        watch.cancel()

        live.markKnown(AyahRef(sura: 112, aya: 1))
        XCTAssertEqual(live.knownRefs.count, 301)
        XCTAssertEqual(live.flagged(for: AyahRef(sura: 2, aya: 5)), [1])
        XCTAssertEqual(live.activeDays, other.activeDays)
        XCTAssertEqual(store().knownRefs.count, 301)
    }

    func testReloadReadsEveryStoreAgain() throws {
        let bookmarks = QuranBookmarksStore(defaults: defaults)
        let lastRead = QuranLastReadStore(defaults: defaults)
        let restored = AyahRef(sura: 18, aya: 10)
        defaults.set(try JSONEncoder().encode([restored]), forKey: QuranBookmarksStore.storageKey)
        defaults.set(try JSONEncoder().encode(restored), forKey: QuranLastReadStore.storageKey)
        bookmarks.reload()
        lastRead.reload()
        XCTAssertEqual(bookmarks.bookmarks, [restored])
        XCTAssertEqual(lastRead.position, restored)
        bookmarks.add(AyahRef(sura: 1, aya: 1))
        XCTAssertEqual(QuranBookmarksStore(defaults: defaults).bookmarks, [AyahRef(sura: 1, aya: 1), restored])
    }

    func testARestoredTranslationNotOnThisPhoneKeepsTheOneInUse() {
        defaults.set(85, forKey: TranslationStore.selectedIDKey)
        let translations = TranslationStore(client: nil, engine: nil, defaults: defaults, autostart: false)
        defaults.set(20, forKey: TranslationStore.selectedIDKey)
        translations.reloadChoices()
        XCTAssertEqual(translations.selectedID, 85)
        XCTAssertEqual(defaults.object(forKey: TranslationStore.selectedIDKey) as? Int, 85)
    }

    // MARK: - S2: entries this build cannot read

    func testOneUnreadableEntryDoesNotCostTheOthers() {
        let saved = Data(#"[{"sura":1,"aya":1,"status":"known"},{"sura":1,"aya":2,"status":"reviewing"},{"sura":1,"aya":3,"status":"learning"}]"#.utf8)
        defaults.set(saved, forKey: MemorizeProgressStore.storageKey)
        let loaded = store()
        XCTAssertEqual(loaded.status(for: AyahRef(sura: 1, aya: 1)), .known)
        XCTAssertNil(loaded.status(for: AyahRef(sura: 1, aya: 2)))
        XCTAssertEqual(loaded.status(for: AyahRef(sura: 1, aya: 3)), .learning)

        loaded.markKnown(AyahRef(sura: 1, aya: 4))
        XCTAssertEqual(store().statuses.count, 3)
        XCTAssertEqual(defaults.data(forKey: MemorizeProgressStore.unreadableKey), saved, "The list as it was is kept aside")
    }

    func testDataThatIsNotAListIsKeptAside() {
        let saved = Data(#"{"later":"format"}"#.utf8)
        defaults.set(saved, forKey: MemorizeProgressStore.storageKey)
        let loaded = store()
        XCTAssertTrue(loaded.statuses.isEmpty)
        loaded.markKnown(AyahRef(sura: 1, aya: 1))
        XCTAssertEqual(defaults.data(forKey: MemorizeProgressStore.unreadableKey), saved)
    }

    func testAnOrdinaryListLeavesNoCopy() {
        let first = store()
        first.markKnown(AyahRef(sura: 1, aya: 1))
        first.clear(AyahRef(sura: 1, aya: 1))
        XCTAssertTrue(store().statuses.isEmpty)
        XCTAssertNil(defaults.data(forKey: MemorizeProgressStore.unreadableKey))
    }

    // MARK: - S3 and S7: the streak

    func testStreakSurvivesAnotherPhoneCalendar() throws {
        let gregorian = try calendar("America/New_York")
        let progress = store()
        progress.recordActivity(at: try date(2026, 12, 1, 20, in: gregorian), calendar: gregorian)
        progress.recordActivity(at: try date(2026, 12, 2, 20, in: gregorian), calendar: gregorian)
        let third = try date(2026, 12, 3, 20, in: gregorian)
        let others = try [Calendar.Identifier.buddhist, .islamicUmmAlQura].map { try calendar("America/New_York", $0) }
        for other in others {
            XCTAssertEqual(HifzDay.key(for: third, calendar: other), 20_261_203)
            XCTAssertEqual(progress.streak(now: third, calendar: other), 2)
        }
        for other in others {
            progress.recordActivity(at: third, calendar: other)
            XCTAssertEqual(progress.streak(now: third, calendar: other), 3)
        }
        XCTAssertEqual(progress.activeDays.count, 3)
    }

    func testAStreakCanPassEightHundredDays() throws {
        let zone = try calendar("America/New_York")
        let today = try date(2026, 12, 3, 12, in: zone)
        let days = (0..<1_000).map { DayStamp(date: today, calendar: zone).adding(days: -$0).value }
        defaults.set(days, forKey: MemorizeProgressStore.activeDaysKey)
        let progress = store()
        let tomorrow = today.addingTimeInterval(86_400)
        progress.recordActivity(at: tomorrow, calendar: zone)
        XCTAssertEqual(progress.streak(now: tomorrow, calendar: zone), 1_001)
    }

    // MARK: - S4: travel

    func testTravellingWestDoesNotBringAReviewEarly() throws {
        let newYork = try calendar("America/New_York")
        let losAngeles = try calendar("America/Los_Angeles")
        let progress = store()
        let ref = AyahRef(sura: 112, aya: 1)
        progress.markKnown(ref, at: try date(2026, 12, 3, 9, in: newYork), calendar: newYork)
        // The same evening in Los Angeles: not due, so "Knew it" moves nothing.
        let evening = try date(2026, 12, 3, 21, in: losAngeles)
        XCTAssertEqual(progress.dueForReview(now: evening, calendar: losAngeles), [])
        progress.recordGrade(ref, grade: .knewIt, at: evening, calendar: losAngeles)
        XCTAssertEqual(progress.schedule(for: ref)?.reviewStage, 0)
        XCTAssertEqual(progress.dueForReview(now: try date(2026, 12, 4, 7, in: losAngeles), calendar: losAngeles), [ref])
        // At home and a few hours east, the day is the same as before.
        XCTAssertEqual(progress.dueForReview(now: try date(2026, 12, 4, 0, in: newYork), calendar: newYork), [ref])
        let london = try calendar("Europe/London")
        XCTAssertEqual(progress.dueForReview(now: try date(2026, 12, 3, 23, in: london), calendar: london), [])
        XCTAssertEqual(progress.dueForReview(now: try date(2026, 12, 4, 7, in: london), calendar: london), [ref])
    }

    // MARK: - S7: undo

    func testUndoAsksOnlyOnceReviewsHaveMovedOn() throws {
        let zone = try calendar("America/New_York")
        let progress = store()
        let ref = AyahRef(sura: 1, aya: 1)
        XCTAssertFalse(progress.hasReviewProgress(ref))
        let marked = try date(2026, 12, 3, 9, in: zone)
        progress.markKnown(ref, at: marked, calendar: zone)
        XCTAssertFalse(progress.hasReviewProgress(ref))
        progress.recordGrade(ref, grade: .knewIt, at: marked.addingTimeInterval(86_400), calendar: zone)
        XCTAssertTrue(progress.hasReviewProgress(ref))
        progress.clear(ref)
        XCTAssertFalse(progress.hasReviewProgress(ref))
    }

    // MARK: - S6: borrowed play modes

    private func player() -> ListenPlayer {
        ListenPlayer(engine: SimulatedEngine(autoAdvances: false), defaults: defaults)
    }

    func testModesComeBackAfterTheAppWasClosedInASession() {
        var own = PlayModes()
        own.surahEnd = .playNext
        let first = player()
        first.modes = own

        // A session borrows the player, twice, and the app is closed.
        for repeats in [3, 5] {
            HifzBorrowedModes.keep(first.modes, defaults: defaults)
            var borrowed = first.modes
            borrowed.ayahRepeat = repeats
            borrowed.reciteAfterMe = true
            borrowed.surahEnd = .stop
            first.modes = borrowed
        }

        let relaunched = player()
        XCTAssertEqual(relaunched.modes.ayahRepeat, 5, "The player itself only knows the borrowed modes")
        HifzBorrowedModes.giveBack(to: relaunched, defaults: defaults)
        XCTAssertEqual(relaunched.modes, own)
        XCTAssertEqual(player().modes, own)
    }

    func testGivingBackTwiceChangesNothing() {
        let live = player()
        HifzBorrowedModes.keep(live.modes, defaults: defaults)
        HifzBorrowedModes.giveBack(to: live, defaults: defaults)
        var later = live.modes
        later.ayahRepeat = 7
        live.modes = later
        HifzBorrowedModes.giveBack(to: live, defaults: defaults)
        XCTAssertEqual(live.modes, later)
    }
}
