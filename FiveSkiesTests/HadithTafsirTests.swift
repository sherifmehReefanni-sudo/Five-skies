import XCTest
@testable import FiveSkies

/// A made-up book for "Hadith about this surah": pages of placeholder hadith and a count of the calls.
/// No real titles and no hadith text.
final class HadithTafsirStubProvider: HadithProviding, @unchecked Sendable {
    private let lock = NSLock()
    private let pages: [[Hadith]]
    private var asked: [Int] = []
    var failure: HadithError?

    init(pages: [[Hadith]]) {
        self.pages = pages
    }

    var pagesAsked: [Int] {
        lock.withLock { asked }
    }

    static func hadith(_ number: Int, chapterId: String?, title: String = "Chapter A") -> Hadith {
        Hadith(
            collection: "bukhari",
            bookNumber: "65",
            chapterId: chapterId,
            hadithNumber: String(number),
            hadith: [
                HadithText(lang: "en", chapterNumber: nil, chapterTitle: title, urn: number, body: "<p>Placeholder body.</p>", grades: nil),
            ]
        )
    }

    func collection(_ name: String) async throws -> HadithCollectionInfo {
        throw HadithError.notAvailable
    }

    func books(collection: String, page: Int) async throws -> HadithPage<HadithBook> {
        throw HadithError.notAvailable
    }

    func chapters(collection: String, book: String, page: Int) async throws -> HadithPage<HadithChapter> {
        throw HadithError.notAvailable
    }

    func hadiths(collection: String, book: String, page: Int) async throws -> HadithPage<Hadith> {
        lock.withLock { asked.append(page) }
        if let failure { throw failure }
        guard collection == "bukhari", book == "65", page >= 1, page <= pages.count else {
            return HadithPage(data: [], total: 0, limit: 100, previous: nil, next: nil)
        }
        let next: Int? = page < pages.count ? page + 1 : nil
        return HadithPage(data: pages[page - 1], total: nil, limit: 100, previous: nil, next: next)
    }

    func hadith(collection: String, number: String) async throws -> Hadith {
        throw HadithError.notAvailable
    }

    func savedHadith() -> [HadithBookmark] { [] }
    func isSaved(collection: String, number: String) -> Bool { false }
    func setSaved(_ saved: Bool, hadith: Hadith, collection: String, number: String, collectionTitle: String) {}
    func lastOpened(collection: String) -> HadithResume? { nil }
    func noteOpened(collection: String, number: String, book: String?) {}
}

final class HadithTafsirTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "HadithTafsirTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try super.tearDownWithError()
    }

    private func make(_ number: Int, _ chapterId: String?, title: String = "Chapter A") -> Hadith {
        HadithTafsirStubProvider.hadith(number, chapterId: chapterId, title: title)
    }

    /// Three pages: surah 1 and 2 on page 1, surah 2 and 5 on page 2, surah 110 and 114 on page 3.
    private func threePages() -> [[Hadith]] {
        [
            [make(1, "1.01"), make(2, "1.02", title: "Chapter B"), make(3, "2.01", title: "Chapter C")],
            [make(4, "2.01", title: "Chapter C"), make(5, "2.07", title: "Chapter D"), make(6, "5.01", title: "Chapter E")],
            [make(7, "110.01", title: "Chapter F"), make(8, "114.01", title: "Chapter G")],
        ]
    }

    // MARK: - Chapter id parsing

    func testSurahFromPublishedForm() {
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "1.01"), 1)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "2.07"), 2)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "65.10"), 65)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "114.00"), 114)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: " 18.03 "), 18)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "002.07"), 2)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "2.7"), 2)
        XCTAssertEqual(HadithTafsirSource.surah(fromChapterId: "2.071"), 2)
    }

    func testSurahFromOddFormsIsNil() {
        let odd: [String?] = [
            nil, "", " ", "2", "2.", ".07", ".", "0.01", "115.01", "1000.01", "-2.07", "+2.07",
            "2.07.1", "2,07", "2.0a", "a.07", "2 .07", "2. 07", "2.07a", "two.07", "2.12345", "1e1.01",
        ]
        for value in odd {
            XCTAssertNil(HadithTafsirSource.surah(fromChapterId: value), "\(value ?? "nil") should not map to a surah")
        }
    }

    func testSurahOfHadithAndFilter() {
        let page = [make(1, "1.01"), make(2, "2.01"), make(3, nil), make(4, "2.02"), make(5, "odd")]
        XCTAssertEqual(HadithTafsirSource.surah(of: page[0]), 1)
        XCTAssertNil(HadithTafsirSource.surah(of: page[2]))
        XCTAssertEqual(HadithTafsirSource.hadiths(page, inSurah: 2).compactMap(\.hadithNumber), ["2", "4"])
        XCTAssertTrue(HadithTafsirSource.hadiths(page, inSurah: 3).isEmpty)
    }

    func testIsPast() {
        let page = [make(1, "1.01"), make(2, "2.01"), make(3, nil)]
        XCTAssertTrue(HadithTafsirSource.isPast(surah: 1, page: page))
        XCTAssertFalse(HadithTafsirSource.isPast(surah: 2, page: page))
        XCTAssertFalse(HadithTafsirSource.isPast(surah: 3, page: page))
        XCTAssertFalse(HadithTafsirSource.isPast(surah: 1, page: []))
        XCTAssertFalse(HadithTafsirSource.isPast(surah: 1, page: [make(9, nil)]))
    }

    // MARK: - Grouping

    func testGroupingUnderChapters() {
        let found = HadithTafsirSource.hadiths(threePages().flatMap { $0 }, inSurah: 2)
        let sections = HadithSections.make(hadiths: found, chapters: [])
        XCTAssertEqual(sections.count, 2)
        XCTAssertEqual(sections[0].chapterId, "2.01")
        XCTAssertEqual(sections[0].title, "Chapter C")
        XCTAssertEqual(sections[0].hadiths.compactMap(\.hadithNumber), ["3", "4"])
        XCTAssertEqual(sections[1].chapterId, "2.07")
        XCTAssertEqual(sections[1].title, "Chapter D")
        XCTAssertEqual(sections[1].hadiths.compactMap(\.hadithNumber), ["5"])
        XCTAssertTrue(HadithSections.make(hadiths: [], chapters: []).isEmpty)
    }

    // MARK: - Index

    func testIndexRecordsNumbersAndIdsOnly() throws {
        var index = HadithTafsirIndex(fetchedAt: Date(timeIntervalSince1970: 1_000))
        let pages = threePages()
        index.record(page: 1, hadiths: pages[0] + [make(99, nil)], isLast: false)
        XCTAssertFalse(index.isComplete)
        XCTAssertEqual(index.pages.count, 1)
        XCTAssertEqual(index.pages[0].entries.map(\.number), ["1", "2", "3"])
        XCTAssertEqual(index.pages[0].entries.map(\.chapterId), ["1.01", "1.02", "2.01"])

        index.record(page: 3, hadiths: pages[2], isLast: true)
        XCTAssertFalse(index.isComplete, "page 2 has not been seen")
        index.record(page: 2, hadiths: pages[1], isLast: false)
        XCTAssertTrue(index.isComplete)
        XCTAssertEqual(index.lastPage, 3)

        XCTAssertEqual(index.pages(forSurah: 1), [1])
        XCTAssertEqual(index.pages(forSurah: 2), [1, 2])
        XCTAssertEqual(index.pages(forSurah: 114), [3])
        XCTAssertEqual(index.pages(forSurah: 3), [])
        XCTAssertEqual(index.numbers(forSurah: 2), ["3", "4", "5"])

        // Seeing a page again replaces it.
        index.record(page: 1, hadiths: [make(1, "1.01")], isLast: false)
        XCTAssertEqual(index.pages.count, 3)
        XCTAssertEqual(index.pages(forSurah: 2), [2])

        // What is stored holds no body and no title.
        let stored = String(decoding: try JSONEncoder().encode(index), as: UTF8.self)
        XCTAssertFalse(stored.contains("Placeholder"))
        XCTAssertFalse(stored.contains("Chapter"))
    }

    func testIndexStaleness() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let index = HadithTafsirIndex(fetchedAt: start)
        XCTAssertFalse(index.isStale(now: start))
        XCTAssertFalse(index.isStale(now: start.addingTimeInterval(HadithTafsirIndex.maxAge - 1)))
        XCTAssertTrue(index.isStale(now: start.addingTimeInterval(HadithTafsirIndex.maxAge)))
        XCTAssertTrue(index.isStale(now: start.addingTimeInterval(HadithTafsirIndex.maxAge + 60)))
        XCTAssertTrue(index.isStale(now: start.addingTimeInterval(-60)), "a map dated in the future is not trusted")
        XCTAssertEqual(HadithTafsirIndex.maxAge, 7 * 24 * 60 * 60)
    }

    func testIndexStoreDropsAStaleMap() {
        let clock = HadithTestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let store = HadithTafsirIndexStore(defaults: defaults, now: { clock.now })
        XCTAssertNil(store.load())

        var index = store.loadOrStart()
        XCTAssertEqual(index.fetchedAt, clock.now)
        index.record(page: 1, hadiths: threePages()[0], isLast: true)
        store.save(index)
        XCTAssertEqual(store.load(), index)

        clock.now = clock.now.addingTimeInterval(HadithTafsirIndex.maxAge - 1)
        XCTAssertEqual(store.load(), index)
        clock.now = clock.now.addingTimeInterval(2)
        XCTAssertNil(store.load())
        XCTAssertNil(defaults.data(forKey: HadithTafsirIndexStore.key), "the stale map is removed")
    }

    // MARK: - Loader

    func testLoaderStopsOncePastTheSurah() async throws {
        let provider = HadithTafsirStubProvider(pages: threePages())
        let loader = HadithTafsirLoader(provider: provider, indexStore: nil)

        let first = try await loader.hadiths(forSurah: 1)
        XCTAssertEqual(first.compactMap(\.hadithNumber), ["1", "2"])
        XCTAssertEqual(provider.pagesAsked, [1], "page 1 already reaches surah 2")
    }

    func testLoaderReadsOnWhileTheSurahMayContinue() async throws {
        let provider = HadithTafsirStubProvider(pages: threePages())
        let loader = HadithTafsirLoader(provider: provider, indexStore: nil)

        let second = try await loader.hadiths(forSurah: 2)
        XCTAssertEqual(second.compactMap(\.hadithNumber), ["3", "4", "5"])
        XCTAssertEqual(provider.pagesAsked, [1, 2])
    }

    func testLoaderEmptySurahAndLastSurah() async throws {
        let provider = HadithTafsirStubProvider(pages: threePages())
        let loader = HadithTafsirLoader(provider: provider, indexStore: nil)

        let none = try await loader.hadiths(forSurah: 3)
        XCTAssertTrue(none.isEmpty)
        XCTAssertEqual(provider.pagesAsked, [1, 2], "page 2 reaches surah 5")

        let last = try await loader.hadiths(forSurah: 114)
        XCTAssertEqual(last.compactMap(\.hadithNumber), ["8"])
        XCTAssertEqual(provider.pagesAsked, [1, 2, 1, 2, 3])
    }

    func testLoaderOutOfRangeAsksNothing() async throws {
        let provider = HadithTafsirStubProvider(pages: threePages())
        let loader = HadithTafsirLoader(provider: provider, indexStore: nil)
        let zero = try await loader.hadiths(forSurah: 0)
        let high = try await loader.hadiths(forSurah: 115)
        XCTAssertTrue(zero.isEmpty)
        XCTAssertTrue(high.isEmpty)
        XCTAssertTrue(provider.pagesAsked.isEmpty)
    }

    func testLoaderUsesAFullMapToAskOnlyForNeededPages() async throws {
        let clock = HadithTestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let store = HadithTafsirIndexStore(defaults: defaults, now: { clock.now })
        let provider = HadithTafsirStubProvider(pages: threePages())
        let loader = HadithTafsirLoader(provider: provider, indexStore: store)

        _ = try await loader.hadiths(forSurah: 114)
        XCTAssertEqual(provider.pagesAsked, [1, 2, 3])
        XCTAssertEqual(store.load()?.isComplete, true)

        let last = try await loader.hadiths(forSurah: 114)
        XCTAssertEqual(last.compactMap(\.hadithNumber), ["8"])
        XCTAssertEqual(provider.pagesAsked, [1, 2, 3, 3], "only page 3 is asked for again")

        let none = try await loader.hadiths(forSurah: 3)
        XCTAssertTrue(none.isEmpty)
        XCTAssertEqual(provider.pagesAsked, [1, 2, 3, 3], "a surah with nothing asks for no page")

        let second = try await loader.hadiths(forSurah: 2)
        XCTAssertEqual(second.compactMap(\.hadithNumber), ["3", "4", "5"])
        XCTAssertEqual(provider.pagesAsked, [1, 2, 3, 3, 1, 2])

        // After seven days the map is built again from page 1.
        clock.now = clock.now.addingTimeInterval(HadithTafsirIndex.maxAge + 1)
        _ = try await loader.hadiths(forSurah: 1)
        XCTAssertEqual(provider.pagesAsked, [1, 2, 3, 3, 1, 2, 1])
        XCTAssertEqual(store.load()?.isComplete, false)
    }

    func testLoaderPassesErrorsOn() async {
        let provider = HadithTafsirStubProvider(pages: threePages())
        provider.failure = .offline
        let loader = HadithTafsirLoader(provider: provider, indexStore: nil)
        do {
            _ = try await loader.hadiths(forSurah: 2)
            XCTFail("An offline answer should throw")
        } catch {
            XCTAssertEqual(HadithError.from(error), .offline)
        }
    }

    // MARK: - Made-up data for UI tests

    func testFakeProviderServesTheTafsirBook() async throws {
        let fake = FakeHadithProvider()
        let loader = HadithTafsirLoader(provider: fake, indexStore: nil)
        let first = try await loader.hadiths(forSurah: 1)
        XCTAssertEqual(first.compactMap(\.hadithNumber), ["1", "2"])
        let second = try await loader.hadiths(forSurah: 2)
        XCTAssertEqual(HadithSections.make(hadiths: second, chapters: []).count, 2)
        let third = try await loader.hadiths(forSurah: 3)
        XCTAssertTrue(third.isEmpty)
        let last = try await loader.hadiths(forSurah: 114)
        XCTAssertEqual(last.compactMap(\.hadithNumber), ["6"])
    }

    func testCopy() {
        XCTAssertEqual(HadithTafsirCopy.entryTitle, "Hadith about this surah")
        XCTAssertEqual(HadithTafsirCopy.entryCaption, "From Sahih al-Bukhari, Book of Tafsir")
        XCTAssertEqual(HadithTafsirCopy.homeTitle, "Tafsir by surah")
        XCTAssertEqual(HadithTafsirCopy.bookURL?.absoluteString, "https://sunnah.com/bukhari/65")
        XCTAssertEqual(try HadithPaths.hadiths(HadithTafsirSource.collection, book: HadithTafsirSource.book, page: 5),
                       "/sunnah/v1/collections/bukhari/books/65/hadiths?limit=100&page=5")
    }
}
