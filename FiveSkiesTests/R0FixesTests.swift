import Combine
import SwiftUI
import XCTest
@testable import FiveSkies

/// Regression tests for the round 0 review: one per fault found. Made-up placeholder strings only;
/// the Arabic comes from the bundled Quran file.
@MainActor
final class R0FixesTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "R0FixesTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    // MARK: - Hadith rows and markup

    private func hadith(_ number: Int, chapter: String) -> Hadith {
        Hadith(
            collection: "sample",
            bookNumber: "1",
            chapterId: chapter,
            hadithNumber: String(number),
            hadith: [HadithText(lang: "en", chapterNumber: nil, chapterTitle: "Sample \(chapter)", urn: nil, body: "Sample", grades: nil)]
        )
    }

    /// Every chapter's rows sit in one lazy stack, so no id may come twice.
    func testRowIdsAreUniqueOverTheWholeList() {
        let first = (1...3).map { hadith($0, chapter: "1") }
        let second = (4...6).map { hadith($0, chapter: "2") }
        let rows = HadithSections.make(hadiths: first + second, chapters: []).flatMap(\.rows)
        XCTAssertEqual(rows.map(\.id), (0..<6).map { "row-\($0)" })
        XCTAssertEqual(rows.map(\.index), Array(0..<6))
        XCTAssertEqual(rows.compactMap(\.hadith.hadithNumber), ["1", "2", "3", "4", "5", "6"])

        // "Load more" adds rows and changes the id of none already shown.
        let more = HadithSections.make(hadiths: first + second + [hadith(7, chapter: "2")], chapters: []).flatMap(\.rows)
        XCTAssertEqual(more.prefix(6).map(\.id), rows.map(\.id))
        XCTAssertEqual(Set(more.map(\.id)).count, 7)
    }

    /// Swift calls each pair equal, yet the characters differ. Each must get its own back.
    func testTextsThatOnlyCountAsEqualAreKeptApart() {
        let pairs = [("\u{212B}", "\u{00C5}"), ("a\u{0323}\u{0307}", "a\u{0307}\u{0323}")]
        for (one, two) in pairs {
            XCTAssertEqual(one, two)
            for text in [one, two, one, two] {
                let shown = HadithMarkup.paragraphs("<p>\(text)</p>").map(\.plainText).joined()
                XCTAssertTrue(shown.unicodeScalars.elementsEqual(text.unicodeScalars))
            }
        }
    }

    // MARK: - Tips

    private struct TipFake: TipProduct {
        let id: String
        let buy: () async -> TipPurchaseOutcome
        var displayName: String { "Name" }
        var displayPrice: String { "Price" }
        func purchase() async throws -> TipPurchaseOutcome { await buy() }
    }

    /// Hands the test the listener's own callback, so a transaction can arrive at any moment.
    private final class TipLoaderFake: TipProductLoading, @unchecked Sendable {
        let listening: XCTestExpectation
        var products: [TipFake] = []
        private(set) var arrive: (@Sendable (UInt64) async -> Void)?

        init(listening: XCTestExpectation) {
            self.listening = listening
        }

        func loadProducts(ids: [String]) async throws -> [TipProduct] { products }

        func listenForTransactions(onFinished: @escaping @Sendable (UInt64) async -> Void) async {
            arrive = onFinished
            listening.fulfill()
        }
    }

    private func listeningTips() async -> (store: TipStore, loader: TipLoaderFake) {
        let loader = TipLoaderFake(listening: expectation(description: "listening"))
        let store = TipStore(loader: loader)
        store.startListening()
        await fulfillment(of: [loader.listening], timeout: 5)
        return (store, loader)
    }

    func testAThankYouNotSeenWaitsForAVisitThatCanShowIt() async {
        let (store, loader) = await listeningTips()
        await loader.arrive?(1)
        // Offline: the screen says tips are not available, and does not show the thank you.
        await store.loadProducts()
        XCTAssertEqual(store.loadState, .unavailable)
        store.screenClosed()
        XCTAssertEqual(store.purchaseState, .thankYou)

        loader.products = [TipFake(id: TipProductID.small) { .userCancelled }]
        await store.loadProducts()
        XCTAssertEqual(store.loadState, .loaded)
        XCTAssertEqual(store.purchaseState, .thankYou)
        store.screenClosed()
        XCTAssertEqual(store.purchaseState, .idle, "seen this time")
    }

    /// Tip 1 is approved while the sheet of another purchase is up, and that purchase ends in `outcome`.
    private func storeAfterOverlap(_ outcome: TipPurchaseOutcome) async -> TipStore {
        let (store, loader) = await listeningTips()
        let arrive = loader.arrive
        loader.products = [TipFake(id: TipProductID.small) {
            await arrive?(1)
            return outcome
        }]
        await store.loadProducts()
        await store.purchase(TipProductID.small)
        return store
    }

    func testATipApprovedDuringAnotherPurchaseIsStillThanked() async {
        let cancelled = await storeAfterOverlap(.userCancelled)
        XCTAssertEqual(cancelled.purchaseState, .thankYou)
        cancelled.reset()
        XCTAssertEqual(cancelled.purchaseState, .idle)

        // A message about the other purchase comes first, then the thank you.
        for (outcome, state) in [(TipPurchaseOutcome.pending, TipStore.PurchaseState.pending), (.failed, .failed)] {
            let store = await storeAfterOverlap(outcome)
            XCTAssertEqual(store.purchaseState, state)
            store.reset()
            XCTAssertEqual(store.purchaseState, .thankYou)
            store.reset()
            XCTAssertEqual(store.purchaseState, .idle)
        }

        // Both went through: one thank you is enough.
        let both = await storeAfterOverlap(.success(transaction: 2))
        XCTAssertEqual(both.purchaseState, .thankYou)
        both.reset()
        XCTAssertEqual(both.purchaseState, .idle)
    }

    func testOneTransactionIsThankedOnce() async {
        let (store, loader) = await listeningTips()
        loader.products = [TipFake(id: TipProductID.small) { .success(transaction: 5) }]
        await store.loadProducts()
        await store.purchase(TipProductID.small)
        store.reset()
        await loader.arrive?(5)
        XCTAssertEqual(store.purchaseState, .idle, "already thanked")
        await loader.arrive?(6)
        XCTAssertEqual(store.purchaseState, .thankYou)
    }

    // MARK: - Give

    func testTheReliefFundLinkOpensItsDonationPage() throws {
        let bundle = Bundle(for: AppSettings.self)
        let url = try XCTUnwrap(bundle.url(forResource: GiveList.fileName, withExtension: GiveList.fileExtension))
        let list = try XCTUnwrap(GiveList.decode(try Data(contentsOf: url)))
        let fund = try XCTUnwrap(list.charities.first { $0.id == "pcrf" })
        XCTAssertEqual(fund.url?.absoluteString, "https://www.pcrf.net/donate")
        XCTAssertTrue(fund.urlChecked)
    }

    // MARK: - A story's saved place

    private func stories() -> StoriesStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
        return StoriesStore(fetcher: nil, directory: folder, defaults: defaults, arguments: [])
    }

    func testAPlaceInAReshapedGuideIsNotUsed() {
        let store = stories()
        let guide = StoryCollectionKind.howto.rawValue
        store.noteReached(section: 4, sectionCount: 6, collection: guide, story: "a")
        XCTAssertEqual(store.progress(collection: guide, story: "a", sectionCount: 6).furthestSection, 4)
        XCTAssertNil(store.progress(collection: guide, story: "a", sectionCount: 13).furthestSection)

        // The new shape starts a new place, even an earlier one, and it is kept across launches.
        store.noteReached(section: 1, sectionCount: 13, collection: guide, story: "a")
        store.noteReached(section: 0, sectionCount: 13, collection: guide, story: "a")
        XCTAssertEqual(stories().progress(collection: guide, story: "a", sectionCount: 13).furthestSection, 1)
    }

    func testAPlaceSavedBeforeTheCountIsUsedForStoriesOnly() {
        let guide = StoryCollectionKind.howto.rawValue
        let story = StoryCollectionKind.prophets.rawValue
        defaults.set(
            [
                StoriesRules.storyKey(collection: guide, story: "a"): 4,
                StoriesRules.storyKey(collection: story, story: "a"): 4,
            ],
            forKey: StoriesStore.furthestKey
        )
        let store = stories()
        XCTAssertNil(store.progress(collection: guide, story: "a", sectionCount: 13).furthestSection)
        XCTAssertEqual(store.progress(collection: story, story: "a", sectionCount: 6).furthestSection, 4)
        store.noteReached(section: 0, sectionCount: 6, collection: story, story: "a")
        XCTAssertEqual(store.progress(collection: story, story: "a", sectionCount: 6).furthestSection, 4, "never moves backwards")
    }

    // MARK: - The daily reading reminder after a restore

    private final class ReminderFake: DailyReminderScheduling {
        var applied: [DailyReminderRequest?] = []
        var asked = 0

        func apply(_ request: DailyReminderRequest?) {
            applied.append(request)
        }

        func requestPermission(_ completion: @escaping (Bool) -> Void) {
            asked += 1
            completion(true)
        }
    }

    /// What Restore does: the saved values change under the store, then it is told.
    private func restore(_ isOn: Bool, minute: Int, into store: DailyReminderStore) async {
        defaults.set(isOn, forKey: DailyReminderPlan.isOnKey)
        defaults.set(minute, forKey: DailyReminderPlan.minuteKey)
        let reloaded = expectation(description: "read again")
        let watching = store.$settings.dropFirst().sink { _ in reloaded.fulfill() }
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        await fulfillment(of: [reloaded], timeout: 5)
        watching.cancel()
    }

    func testARestoredReminderIsScheduledAndStaysOnWhenTheTimeChanges() async {
        let scheduler = ReminderFake()
        let store = DailyReminderStore(defaults: defaults, scheduler: scheduler)
        XCTAssertFalse(store.settings.isOn)

        defaults.set(true, forKey: AppSettings.Keys.privateReminders)
        await restore(true, minute: 21 * 60, into: store)
        XCTAssertEqual(store.settings, DailyReminderSettings(isOn: true, minuteOfDay: 21 * 60))
        XCTAssertEqual(scheduler.applied.first??.hour, 21)
        XCTAssertEqual(scheduler.applied.first??.title, NotificationPlan.privateTitle, "the restored wording")
        XCTAssertEqual(scheduler.asked, 1, "a new phone may not allow alerts yet")

        store.setTime(minuteOfDay: 22 * 60, isPrivate: true)
        XCTAssertEqual(DailyReminderPlan.savedSettings(in: defaults), DailyReminderSettings(isOn: true, minuteOfDay: 22 * 60))
        XCTAssertEqual(scheduler.applied.last??.hour, 22)
    }

    func testARestoredReminderThatIsOffIsRemoved() async {
        let scheduler = ReminderFake()
        defaults.set(true, forKey: DailyReminderPlan.isOnKey)
        let store = DailyReminderStore(defaults: defaults, scheduler: scheduler)
        await restore(false, minute: 21 * 60, into: store)
        XCTAssertFalse(store.settings.isOn)
        XCTAssertEqual(scheduler.applied, [nil])
        XCTAssertEqual(scheduler.asked, 0)
    }

    // MARK: - Meaning search

    /// The same words on another translation are another search.
    func testAMeaningResultBelongsToOneIndex() {
        let old = TranslationSearchIndex(verses: ["1:1": "A lamp glows"])
        let new = TranslationSearchIndex(verses: ["1:1": "A lantern glows"])
        let result = MeaningSearchResult(query: "lamp", indexID: old.id, hits: old.search("lamp"))
        XCTAssertTrue(result.answers(query: "lamp", indexID: old.id))
        XCTAssertFalse(result.answers(query: "lamp", indexID: new.id))
        XCTAssertFalse(result.answers(query: "lamps", indexID: old.id))
    }

    // MARK: - Practice days saved in another calendar

    func testDaysSavedInAnotherCalendarKeepTheStreak() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = zone
        let today = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 20)))
        let expected: Set<Int> = [20_261_202, 20_261_203, 20_261_204]

        for identifier in [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura, .persian, .hebrew] {
            var phone = Calendar(identifier: identifier)
            phone.timeZone = zone
            // The way an early build made its keys.
            let saved = try (0..<3).map { daysAgo -> Int in
                let day = try XCTUnwrap(gregorian.date(byAdding: .day, value: -daysAgo, to: today))
                let parts = phone.dateComponents([.year, .month, .day], from: day)
                return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
            }
            XCTAssertNotEqual(Set(saved), expected)
            defaults.set(saved, forKey: MemorizeProgressStore.activeDaysKey)

            let store = MemorizeProgressStore(defaults: defaults, calendar: phone)
            XCTAssertEqual(store.activeDays, expected, "\(identifier)")
            XCTAssertEqual(store.streak(now: today, calendar: phone), 3)
            XCTAssertEqual(defaults.array(forKey: MemorizeProgressStore.activeDaysKey) as? [Int], expected.sorted(), "saved once")
        }
    }

    func testGregorianDaysAndOddNumbersAreLeftAlone() {
        for calendar in [Calendar(identifier: .gregorian), Calendar(identifier: .buddhist)] {
            for key in [20_261_203, 20_270_101, 0, -5, 20_240_229] {
                XCTAssertEqual(HifzDay.gregorian(key, calendar: calendar), key)
            }
        }
    }

    // MARK: - The reader draws the stored text

    /// The reader's own drawing, over the bundled file: with no player, with the ayah marked, and
    /// with its first, middle and last word marked. Only the colours may differ.
    func testTheReaderDrawsEveryScalarAsStored() throws {
        let data = try QuranBundle.load()
        var checked = 0
        for sura in [1, 2, 9, 18, 36, 55, 73, 97, 108, 112, 114] {
            let ayahs = data.ayahs(inSura: sura)
            let followAlong = SurahFollowAlong(chapter: sura, ayahs: ayahs, timings: nil)
            for ayah in ayahs {
                let place = "\(ayah.sura):\(ayah.number)"
                let shown = try XCTUnwrap(ReaderAyahText.shown(for: ayah, in: followAlong), place)
                assertStored(ReaderAyahText.attributedText(ayah: ayah, shown: nil, highlight: nil), ayah)
                assertStored(ReaderAyahText.attributedText(ayah: ayah, shown: shown, highlight: nil), ayah)
                assertStored(ReaderAyahText.attributedText(ayah: ayah, shown: shown, highlight: .wholeAyah(ayah: ayah.number)), ayah)
                for word in Set([1, (shown.wordCount + 1) / 2, shown.wordCount]) {
                    let range = try XCTUnwrap(shown.range(ofWord: word), place)
                    let drawn = ReaderAyahText.attributedText(
                        ayah: ayah,
                        shown: shown,
                        highlight: .word(ayah: ayah.number, range: range)
                    )
                    assertStored(drawn, ayah)
                    let marked = drawn.runs.filter { $0.swiftUI.foregroundColor != nil }
                    XCTAssertEqual(marked.count, 1, place)
                    if let run = marked.first {
                        XCTAssertTrue(
                            drawn[run.range].unicodeScalars.elementsEqual(shown.text[range].unicodeScalars),
                            "\(place) word \(word)"
                        )
                    }
                }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 700)
    }

    /// What is drawn, with the basmala header in front where there is one, is the stored string.
    private func assertStored(_ drawn: AttributedString, _ ayah: Ayah) {
        var whole: [Unicode.Scalar] = []
        if let basmala = ayah.basmala {
            whole = Array(basmala.unicodeScalars) + [" "]
        }
        whole += Array(drawn.unicodeScalars)
        XCTAssertTrue(whole.elementsEqual(ayah.text.unicodeScalars), "\(ayah.sura):\(ayah.number) changed")
    }

    /// Words lined up for one surah are never drawn in another.
    func testAnotherSurahsWordsAreNotUsed() throws {
        let data = try QuranBundle.load()
        let old = SurahFollowAlong(chapter: 2, ayahs: data.ayahs(inSura: 2), timings: nil)
        for ayah in data.ayahs(inSura: 3) {
            XCTAssertNil(ReaderAyahText.shown(for: ayah, in: old))
        }
        let ayah = try XCTUnwrap(data.ayahs(inSura: 2).first)
        XCTAssertNotNil(ReaderAyahText.shown(for: ayah, in: old))
        XCTAssertNil(ReaderAyahText.shown(for: ayah, in: nil))
    }
}
