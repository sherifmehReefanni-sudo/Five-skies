import XCTest
@testable import FiveSkies

/// The Hadith library additions: counts, "Go to hadith number", "Continue where you left off" and the
/// share link. Made-up names and numbers only; no hadith text.
final class HadithLibraryTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "HadithLibraryTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try super.tearDownWithError()
    }

    private func info(total: Int?, available: Int?) -> HadithCollectionInfo {
        HadithCollectionInfo(
            name: "bukhari",
            hasBooks: "yes",
            hasChapters: "yes",
            totalHadith: total,
            totalAvailableHadith: available,
            collection: nil
        )
    }

    private func book(count: Int?, start: Int?, end: Int?) -> HadithBook {
        HadithBook(bookNumber: "1", book: nil, hadithStartNumber: start, hadithEndNumber: end, numberOfHadith: count)
    }

    // MARK: - Counts

    func testGroupedNumbers() {
        XCTAssertEqual(HadithLibraryText.grouped(0), "0")
        XCTAssertEqual(HadithLibraryText.grouped(7), "7")
        XCTAssertEqual(HadithLibraryText.grouped(999), "999")
        XCTAssertEqual(HadithLibraryText.grouped(1000), "1,000")
        XCTAssertEqual(HadithLibraryText.grouped(7277), "7,277")
        XCTAssertEqual(HadithLibraryText.grouped(1234567), "1,234,567")
        XCTAssertEqual(HadithLibraryText.grouped(-5), "0")
    }

    func testCountWords() {
        XCTAssertEqual(HadithLibraryText.hadithCount(1), "1 hadith")
        XCTAssertEqual(HadithLibraryText.hadithCount(7277), "7,277 hadith")
        XCTAssertEqual(HadithLibraryText.bookCount(1), "1 book")
        XCTAssertEqual(HadithLibraryText.bookCount(97), "97 books")
    }

    func testAvailableCountPrefersWhatCanBeServed() {
        XCTAssertEqual(HadithLibraryText.availableCount(info(total: 7291, available: 7277)), 7277)
        XCTAssertEqual(HadithLibraryText.availableCount(info(total: 7291, available: nil)), 7291)
        XCTAssertEqual(HadithLibraryText.availableCount(info(total: 7291, available: 0)), 7291)
        XCTAssertNil(HadithLibraryText.availableCount(info(total: nil, available: nil)))
        XCTAssertNil(HadithLibraryText.availableCount(info(total: 0, available: 0)))
        XCTAssertNil(HadithLibraryText.availableCount(nil))
    }

    func testCollectionLineShowsOnlyWhatTheAPIGave() {
        let full = info(total: 7291, available: 7277)
        XCTAssertEqual(HadithLibraryText.collectionLine(info: full, books: 97), "7,277 hadith in 97 books")
        XCTAssertEqual(HadithLibraryText.collectionLine(info: full, books: nil), "7,277 hadith")
        XCTAssertEqual(HadithLibraryText.collectionLine(info: full, books: 0), "7,277 hadith")
        XCTAssertEqual(HadithLibraryText.collectionLine(info: nil, books: 1), "1 book")
        XCTAssertNil(HadithLibraryText.collectionLine(info: nil, books: nil))
    }

    func testBookLine() {
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: 7, start: 1, end: 7)), "7 hadith, numbers 1 to 7")
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: 1, start: 5, end: 5)), "1 hadith, number 5")
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: 7, start: nil, end: nil)), "7 hadith")
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: 0, start: 0, end: 0)), "0 hadith")
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: 12, start: 9, end: 3)), "12 hadith", "an end before the start shows no range")
        XCTAssertEqual(HadithLibraryText.bookLine(book(count: nil, start: 1001, end: 1100)), "numbers 1,001 to 1,100")
        XCTAssertNil(HadithLibraryText.bookLine(book(count: nil, start: nil, end: nil)))
    }

    // MARK: - Go to hadith number

    func testGoToNumberKeepsTheTypedShape() {
        XCTAssertEqual(HadithLibraryText.goToNumber(" 25 "), "25")
        XCTAssertEqual(HadithLibraryText.goToNumber("2552a"), "2552a")
        XCTAssertEqual(HadithLibraryText.goToNumber("8 a"), "8 a")
        XCTAssertNil(HadithLibraryText.goToNumber(""))
        XCTAssertNil(HadithLibraryText.goToNumber("   "))
        XCTAssertNil(HadithLibraryText.goToNumber("12/3"))
        XCTAssertNil(HadithLibraryText.goToNumber("1:2"))
    }

    func testReferenceLine() {
        XCTAssertEqual(HadithLibraryText.reference(collectionTitle: "Sample Collection", number: "8 a"), "Sample Collection 8 a")
    }

    func testSavedByCollection() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let all = [
            HadithBookmark(collection: "bukhari", number: "1", collectionTitle: "One", savedAt: date),
            HadithBookmark(collection: "muslim", number: "8 a", collectionTitle: "Two", savedAt: date),
            HadithBookmark(collection: "bukhari", number: "3", collectionTitle: "One", savedAt: date),
        ]
        XCTAssertEqual(HadithLibraryText.saved(all, in: "bukhari").map(\.number), ["1", "3"])
        XCTAssertEqual(HadithLibraryText.saved(all, in: "muslim").map(\.number), ["8 a"])
        XCTAssertTrue(HadithLibraryText.saved(all, in: "hisn").isEmpty)
    }

    // MARK: - Continue where you left off

    func testResumeIsKeptPerCollection() {
        let store = HadithResumeStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        XCTAssertNil(store.resume(collection: "bukhari"))

        store.note(collection: "bukhari", number: "12", book: "2")
        store.note(collection: "muslim", number: "8 a", book: "1")
        store.note(collection: "bukhari", number: "15", book: "2")

        XCTAssertEqual(store.resume(collection: "bukhari")?.number, "15")
        XCTAssertEqual(store.resume(collection: "bukhari")?.bookNumber, "2")
        XCTAssertEqual(store.resume(collection: "muslim")?.number, "8 a")
        XCTAssertEqual(store.resume(collection: "muslim")?.openedAt, Date(timeIntervalSince1970: 1_800_000_000))

        let again = HadithResumeStore(defaults: defaults)
        XCTAssertEqual(again.resume(collection: "bukhari")?.number, "15", "a new store reads the same entry")

        store.clear(collection: "bukhari")
        XCTAssertNil(store.resume(collection: "bukhari"))
        XCTAssertEqual(store.resume(collection: "muslim")?.number, "8 a")
    }

    func testResumeIgnoresOtherCollectionsAndOddNumbers() {
        let store = HadithResumeStore(defaults: defaults)
        store.note(collection: "hisn", number: "1", book: "1")
        store.note(collection: "abudawud", number: "1", book: "1")
        store.note(collection: "bukhari", number: "1/2", book: "1")
        store.note(collection: "bukhari", number: "", book: nil)
        XCTAssertNil(store.resume(collection: "hisn"))
        XCTAssertNil(store.resume(collection: "abudawud"))
        XCTAssertNil(store.resume(collection: "bukhari"))
        XCTAssertNil(defaults.data(forKey: HadithResumeStore.key), "nothing was written")
    }

    func testResumeDropsABookNumberThatIsNotPlain() {
        let store = HadithResumeStore(defaults: defaults)
        store.note(collection: "bukhari", number: "7", book: "1/2")
        XCTAssertEqual(store.resume(collection: "bukhari")?.number, "7")
        XCTAssertNil(store.resume(collection: "bukhari")?.bookNumber)
    }

    func testResumeStoresTheReferenceOnly() throws {
        let store = HadithResumeStore(defaults: defaults)
        store.note(collection: "muslim", number: "8 a", book: "1")
        let data = try XCTUnwrap(defaults.data(forKey: HadithResumeStore.key))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        XCTAssertEqual(Set(object.keys), ["muslim"])
        let entry = try XCTUnwrap(object["muslim"])
        XCTAssertEqual(Set(entry.keys), ["collection", "number", "bookNumber", "openedAt"])
    }

    func testFakeProviderRemembersTheLastOpened() {
        let provider = FakeHadithProvider()
        XCTAssertNil(provider.lastOpened(collection: "bukhari"))
        provider.noteOpened(collection: "bukhari", number: "3", book: "1")
        provider.noteOpened(collection: "hisn", number: "2", book: "1")
        XCTAssertEqual(provider.lastOpened(collection: "bukhari")?.number, "3")
        XCTAssertNil(provider.lastOpened(collection: "hisn"))
        XCTAssertNil(provider.lastOpened(collection: "muslim"))
    }

    // MARK: - Share

    func testShareLinkIsTheHadithPage() {
        XCTAssertEqual(HadithShare.url(collection: "bukhari", number: "1", book: "1")?.absoluteString, "https://sunnah.com/bukhari:1")
        XCTAssertEqual(HadithShare.url(collection: "muslim", number: "8 a", book: "1")?.absoluteString, "https://sunnah.com/muslim:8a")
        XCTAssertEqual(
            HadithShare.url(collection: "bukhari", number: "1", book: nil),
            HadithLinks.pageURL(collection: "bukhari", number: "1", book: nil)
        )
    }

    func testShareLinkForACommaNumberIsItsBookPageOrNothing() {
        XCTAssertEqual(HadithShare.url(collection: "muslim", number: "8 a, b", book: "1")?.absoluteString, "https://sunnah.com/muslim/1")
        XCTAssertNil(HadithShare.url(collection: "muslim", number: "8 a, b", book: nil), "the front page alone is not shared")
    }

    func testShareLinkRefusesUnknownInput() {
        XCTAssertNil(HadithShare.url(collection: "abudawud", number: "1", book: "1"))
        XCTAssertNil(HadithShare.url(collection: "bukhari", number: "1/2", book: "1"))
        XCTAssertNil(HadithShare.url(collection: "bukhari", number: "", book: "1"))
    }

    func testBookOfAHadith() {
        let hadith = FakeHadithProvider.sample(collection: "bukhari", number: 12, book: "2")
        XCTAssertEqual(HadithShare.book(of: hadith)?.bookNumber, "2")
        let odd = Hadith(collection: "bukhari", bookNumber: "1/2", chapterId: nil, hadithNumber: "1", hadith: nil)
        XCTAssertNil(HadithShare.book(of: odd))
        let none = Hadith(collection: "bukhari", bookNumber: nil, chapterId: nil, hadithNumber: "1", hadith: nil)
        XCTAssertNil(HadithShare.book(of: none))
    }
}
