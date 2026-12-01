import XCTest
@testable import FiveSkies

/// A relay that answers from canned results by exact relative path. Unknown paths act as offline.
final class HadithFakeRelay: RelayFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: Result<Data, RelayError>] = [:]
    private var log: [String] = []

    func serve(_ path: String, json: String) {
        lock.withLock { answers[path] = .success(Data(json.utf8)) }
    }

    func fail(_ path: String, with error: RelayError) {
        lock.withLock { answers[path] = .failure(error) }
    }

    var requested: [String] {
        lock.withLock { log }
    }

    func data(relativePath: String) async throws -> Data {
        let answer: Result<Data, RelayError>? = lock.withLock {
            log.append(relativePath)
            return answers[relativePath]
        }
        guard let answer else { throw RelayError.transport }
        return try answer.get()
    }
}

/// A clock the store reads, moved by hand.
final class HadithTestClock: @unchecked Sendable {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

/// Hadith browser logic. Made-up English placeholders only; the Arabic side is a Latin placeholder.
final class HadithTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("HadithTests-\(UUID().uuidString)", isDirectory: true)
        suiteName = "HadithTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        root = nil
        try super.tearDownWithError()
    }

    private func makeStore(clock: HadithTestClock, maxBytes: Int = HadithStore.defaultMaxBytes) -> HadithStore {
        HadithStore(
            cacheDirectory: root.appendingPathComponent("Cache", isDirectory: true),
            bookmarksDirectory: root.appendingPathComponent("Bookmarks", isDirectory: true),
            defaults: defaults,
            maxBytes: maxBytes,
            now: { clock.now }
        )
    }

    private func paragraphs(_ html: String) -> [String] {
        HadithMarkup.paragraphs(html).map(\.plainText)
    }

    // MARK: - Markup: allow list

    func testParagraphTagsMakeParagraphs() {
        XCTAssertEqual(paragraphs("<p>One two.</p><p>Three four.</p>"), ["One two.", "Three four."])
        XCTAssertEqual(paragraphs("<P>Upper case tag.</P>"), ["Upper case tag."])
        XCTAssertEqual(paragraphs("Before<p>After"), ["Before", "After"])
    }

    func testLineBreakStartsANewLine() {
        XCTAssertEqual(paragraphs("First line<br>Second line"), ["First line\nSecond line"])
        XCTAssertEqual(paragraphs("First <br/> Second"), ["First\nSecond"])
        XCTAssertEqual(paragraphs("<br>Leading break"), ["Leading break"])
        XCTAssertEqual(paragraphs("Trailing break<br>"), ["Trailing break"])
    }

    func testBoldAndStrongAreBold() {
        let result = HadithMarkup.paragraphs("Plain <b>strong words</b> plain.")
        XCTAssertEqual(result, [HadithParagraph(runs: [
            HadithRun("Plain "),
            HadithRun("strong words", bold: true),
            HadithRun(" plain."),
        ])])
        let strong = HadithMarkup.paragraphs("<strong>Heavy</strong>")
        XCTAssertEqual(strong.first?.runs, [HadithRun("Heavy", bold: true)])
    }

    func testItalicAndEmAreItalic() {
        XCTAssertEqual(HadithMarkup.paragraphs("<i>Slanted</i>").first?.runs, [HadithRun("Slanted", italic: true)])
        XCTAssertEqual(HadithMarkup.paragraphs("<em>Leaning</em>").first?.runs, [HadithRun("Leaning", italic: true)])
        XCTAssertEqual(
            HadithMarkup.paragraphs("<b><i>Both</i></b>").first?.runs,
            [HadithRun("Both", bold: true, italic: true)]
        )
    }

    func testLinksKeepWordsAndDropAddress() {
        let text = paragraphs(#"See <a href="https://example.com/page">the page</a> here."#)
        XCTAssertEqual(text, ["See the page here."])
        XCTAssertFalse(text.joined().contains("example"))
        XCTAssertEqual(paragraphs(#"<a href="x>y">Quoted</a>"#), ["Quoted"])
    }

    func testUnknownTagsKeepTheirTextInOrder() {
        XCTAssertEqual(paragraphs(#"<span class="x">Kept</span> <em>words</em> <u>in order</u>"#), ["Kept words in order"])
        XCTAssertEqual(paragraphs("Note<sup>1</sup> here"), ["Note1 here"])
        XCTAssertEqual(paragraphs("<table><tr><td>Cell one</td></tr></table>"), ["Cell one"])
    }

    func testScriptAndStyleContentIsDropped() {
        XCTAssertEqual(paragraphs(#"Before<script>alert("x")</script> after<style>.a { color: red }</style>"#), ["Before after"])
        XCTAssertEqual(paragraphs("Safe<SCRIPT type=\"t\">hidden</SCRIPT> text"), ["Safe text"])
        XCTAssertEqual(paragraphs("Open<script>never closed"), ["Open"])
    }

    func testCommentsAndDeclarationsAreDropped() {
        XCTAssertEqual(paragraphs("One <!-- hidden note --> two"), ["One two"])
        XCTAssertEqual(paragraphs("<!DOCTYPE html>Body text"), ["Body text"])
        XCTAssertEqual(paragraphs("Start<!-- never closed"), ["Start"])
    }

    func testLiteralAngleBracketsStayAsText() {
        XCTAssertEqual(paragraphs("1 < 2 and 3 > 2"), ["1 < 2 and 3 > 2"])
        XCTAssertEqual(paragraphs("<b unclosed"), ["<b unclosed"])
    }

    // MARK: - Markup: entities

    func testNamedEntitiesDecode() {
        XCTAssertEqual(paragraphs("&amp; &lt; &gt; &quot; &apos;"), ["& < > \" '"])
        XCTAssertEqual(paragraphs("a&nbsp;b"), ["a\u{00A0}b"])
        XCTAssertEqual(paragraphs("&lt;b&gt;not bold&lt;/b&gt;"), ["<b>not bold</b>"])
        XCTAssertEqual(HadithMarkup.paragraphs("&lt;b&gt;x").first?.runs, [HadithRun("<b>x")])
    }

    func testNumericEntitiesDecode() {
        XCTAssertEqual(paragraphs("&#65;&#x42;&#X43;"), ["ABC"])
        XCTAssertEqual(paragraphs("&#8217;"), ["\u{2019}"])
    }

    func testUnknownOrBrokenEntitiesStayAsWritten() {
        XCTAssertEqual(paragraphs("&foo; stays"), ["&foo; stays"])
        XCTAssertEqual(paragraphs("&amp without end"), ["&amp without end"])
        XCTAssertEqual(paragraphs("AT&T and Q&A"), ["AT&T and Q&A"])
        XCTAssertEqual(paragraphs("&#0; and &#xZZ;"), ["&#0; and &#xZZ;"])
        XCTAssertEqual(paragraphs("&AMP; is case sensitive"), ["&AMP; is case sensitive"])
    }

    // MARK: - Markup: whitespace

    func testWhitespaceCollapsesLikeHTML() {
        XCTAssertEqual(paragraphs("  Many \n\t spaces   here  "), ["Many spaces here"])
        XCTAssertEqual(paragraphs("<p>\n  Indented\n  lines\n</p>"), ["Indented lines"])
        XCTAssertEqual(paragraphs("a\u{00A0}\u{00A0}b"), ["a\u{00A0}\u{00A0}b"])
    }

    func testWordsAreNeverChanged() {
        let words = "Alpha, beta; gamma: delta. (Epsilon) \"zeta\" eta-theta iota's"
        XCTAssertEqual(paragraphs("<p>\(words)</p>"), [words])
    }

    func testEmptyParagraphsAreLeftOut() {
        XCTAssertEqual(paragraphs("<p></p><p> </p><br><br>"), [])
        XCTAssertEqual(paragraphs(""), [])
    }

    func testPlainTextAndAttributedHelpers() {
        XCTAssertEqual(HadithMarkup.plainText(#"Chapter <a href="/x">name</a>"#), "Chapter name")
        XCTAssertEqual(HadithMarkup.plainText("<p>One</p><p>Two</p>"), "One\n\nTwo")

        let attributed = HadithMarkup.attributed("<p>One <b>two</b></p><p>Three</p>")
        XCTAssertEqual(String(attributed.characters), "One two\n\nThree")
        let boldRuns = attributed.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        XCTAssertEqual(boldRuns.count, 1)
        if let run = boldRuns.first {
            XCTAssertEqual(String(attributed[run.range].characters), "two")
        }
    }

    func testAllowListTable() {
        XCTAssertEqual(HadithMarkup.rules["p"], .paragraph)
        XCTAssertEqual(HadithMarkup.rules["br"], .lineBreak)
        XCTAssertEqual(HadithMarkup.rules["a"], .link)
        XCTAssertEqual(HadithMarkup.rules["sup"], .superscript)
        XCTAssertEqual(HadithMarkup.rules["script"], .skipContent)
        XCTAssertNil(HadithMarkup.rules["span"])
        for tag in ["div", "li", "ul", "ol", "blockquote", "table", "tr", "td", "th", "h1", "h2", "h3", "h4", "h5", "h6"] {
            XCTAssertEqual(HadithMarkup.rules[tag], .paragraph, tag)
        }
    }

    // MARK: - F2 block tags and H14 sup

    func testBlockTagsNeverRunWordsTogether() {
        XCTAssertEqual(paragraphs("<div>First</div><div>Second</div>"), ["First", "Second"])
        XCTAssertEqual(paragraphs("<ul><li>One</li><li>Two</li></ul>"), ["One", "Two"])
        XCTAssertEqual(paragraphs("<h2>Heading</h2>Body words"), ["Heading", "Body words"])
        XCTAssertEqual(paragraphs("<table><tr><td>Left</td><td>Right</td></tr></table>"), ["Left", "Right"])
        XCTAssertEqual(paragraphs("<blockquote>Quoted words</blockquote>After"), ["Quoted words", "After"])
    }

    func testSupStaysInPlaceAsASuperscriptRun() {
        let runs = HadithMarkup.paragraphs("Word<sup>2</sup> more").first?.runs ?? []
        XCTAssertEqual(runs, [
            HadithRun("Word"),
            HadithRun("2", superscript: true),
            HadithRun(" more"),
        ])
        XCTAssertEqual(HadithMarkup.plainText("Word<sup>2</sup> more"), "Word2 more")
    }

    func testPreviewIsTheEnglishAsSentWithoutTags() {
        let hadith = try? JSONDecoder().decode(Hadith.self, from: Data(#"{"collection":"bukhari","hadithNumber":"1","hadith":[{"lang":"en","body":"<p>Sample first words.</p><p>Second part.</p>"}]}"#.utf8))
        XCTAssertEqual(hadith.flatMap { HadithBookView.preview($0) }, "Sample first words. Second part.")
        let empty = try? JSONDecoder().decode(Hadith.self, from: Data(#"{"collection":"bukhari","hadithNumber":"1","hadith":[]}"#.utf8))
        XCTAssertNil(empty.flatMap { HadithBookView.preview($0) })
    }

    // MARK: - JSON

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    func testDecodesCollection() throws {
        let json = """
        {"name": "bukhari", "hasBooks": "yes", "hasChapters": "yes", "totalHadith": 30, "totalAvailableHadith": 28,
         "collection": [{"lang": "en", "title": "Sample Collection", "shortIntro": "Sample intro."},
                        {"lang": "ar", "title": "Sample placeholder title", "shortIntro": null}]}
        """
        let info = try decode(HadithCollectionInfo.self, json)
        XCTAssertEqual(info.name, "bukhari")
        XCTAssertEqual(info.hasBooks, "yes")
        XCTAssertEqual(info.totalAvailableHadith, 28)
        XCTAssertEqual(info.englishTitle, "Sample Collection")
    }

    func testDecodesBookPage() throws {
        let json = """
        {"data": [{"bookNumber": "1", "book": [{"lang": "en", "name": "Sample Book"}, {"lang": "ar", "name": "Sample placeholder"}],
                   "hadithStartNumber": 1, "hadithEndNumber": 7, "numberOfHadith": 7}],
         "total": 3, "limit": 100, "previous": null, "next": 2}
        """
        let page = try decode(HadithPage<HadithBook>.self, json)
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items.first?.bookNumber, "1")
        XCTAssertEqual(page.items.first?.englishName, "Sample Book")
        XCTAssertEqual(page.next, 2)
        XCTAssertNil(page.previous)
    }

    func testDecodesChapterPage() throws {
        let json = """
        {"data": [{"bookNumber": "1", "chapterId": "1.00",
                   "chapter": [{"lang": "en", "chapterNumber": "1", "chapterTitle": "Sample Chapter", "intro": "<p>Sample intro.</p>", "ending": null},
                               {"lang": "ar", "chapterNumber": 1, "chapterTitle": "Sample placeholder", "intro": null, "ending": null}]}],
         "total": 1, "limit": 100, "previous": null, "next": null}
        """
        let page = try decode(HadithPage<HadithChapter>.self, json)
        let chapter = try XCTUnwrap(page.items.first)
        XCTAssertEqual(chapter.chapterId, "1.00")
        XCTAssertEqual(chapter.english?.chapterTitle, "Sample Chapter")
        XCTAssertEqual(chapter.english?.intro, "<p>Sample intro.</p>")
        XCTAssertEqual(chapter.chapter?.last?.chapterNumber?.value, "1")
        XCTAssertNil(chapter.english?.ending)
    }

    private let hadithJSON = """
    {"collection": "bukhari", "bookNumber": "1", "chapterId": "1.00", "hadithNumber": "1",
     "hadith": [{"lang": "en", "chapterNumber": "1", "chapterTitle": "Sample Chapter", "urn": 10,
                 "body": "<p>Sample hadith text for testing.</p>", "grades": [{"grade": "Sample Grade", "graded_by": null}]},
                {"lang": "ar", "chapterNumber": "1", "chapterTitle": "Sample placeholder", "urn": 20,
                 "body": "Sample placeholder body", "grades": [{"grade": "Sample placeholder grade", "graded_by": ""}]}]}
    """

    func testDecodesHadith() throws {
        let hadith = try decode(Hadith.self, hadithJSON)
        XCTAssertEqual(hadith.hadithNumber, "1")
        XCTAssertEqual(hadith.english?.urn, 10)
        XCTAssertEqual(hadith.english?.grades?.first?.grade, "Sample Grade")
        XCTAssertNil(hadith.english?.grades?.first?.gradedBy)
        XCTAssertEqual(hadith.arabic?.grades?.first?.gradedBy, "")
        XCTAssertEqual(hadith.arabic?.body, "Sample placeholder body")
    }

    func testMissingFieldsDecodeAsNothing() throws {
        let hadith = try decode(Hadith.self, #"{"hadithNumber": "5", "hadith": [{"lang": "en"}]}"#)
        XCTAssertNil(hadith.collection)
        XCTAssertNil(hadith.english?.body)
        XCTAssertNil(hadith.english?.grades)
        XCTAssertNil(hadith.arabic)
        XCTAssertEqual(HadithGradeText.englishLines(hadith.english?.grades), [])
    }

    func testSingleResponseReadsDirectOrWrapped() throws {
        let direct = try decode(HadithSingleResponse.self, hadithJSON)
        XCTAssertEqual(direct.hadith?.hadithNumber, "1")
        let wrapped = try decode(HadithSingleResponse.self, #"{"data": [\#(hadithJSON)], "total": 1}"#)
        XCTAssertEqual(wrapped.hadith?.hadithNumber, "1")
        let empty = try decode(HadithSingleResponse.self, "{}")
        XCTAssertNil(empty.hadith)
    }

    func testHadithRoundTripsForSaving() throws {
        let hadith = try decode(Hadith.self, hadithJSON)
        let again = try JSONDecoder().decode(Hadith.self, from: JSONEncoder().encode(hadith))
        XCTAssertEqual(again, hadith)
    }

    // MARK: - Grade lines

    func testGradeLineWithGrader() {
        let grades = [HadithGrade(grade: "Sample Grade", gradedBy: "Sample Grader")]
        XCTAssertEqual(HadithGradeText.englishLines(grades), ["Grade: Sample Grade (Sample Grader)"])
    }

    func testGradeLineWithoutGrader() {
        XCTAssertEqual(HadithGradeText.englishLines([HadithGrade(grade: "Sample Grade", gradedBy: nil)]), ["Grade: Sample Grade"])
        XCTAssertEqual(HadithGradeText.englishLines([HadithGrade(grade: "Sample Grade", gradedBy: "")]), ["Grade: Sample Grade"])
        XCTAssertEqual(HadithGradeText.englishLines([HadithGrade(grade: "Sample Grade", gradedBy: "  ")]), ["Grade: Sample Grade"])
    }

    func testNoGradeNoLine() {
        XCTAssertEqual(HadithGradeText.englishLines(nil), [])
        XCTAssertEqual(HadithGradeText.englishLines([]), [])
        XCTAssertEqual(HadithGradeText.englishLines([HadithGrade(grade: nil, gradedBy: "Sample Grader")]), [])
        XCTAssertEqual(HadithGradeText.englishLines([HadithGrade(grade: "", gradedBy: nil)]), [])
    }

    func testArabicGradeLineIsAsGiven() {
        XCTAssertEqual(HadithGradeText.arabicLines([HadithGrade(grade: "Sample placeholder", gradedBy: "")]), ["Sample placeholder"])
        XCTAssertEqual(HadithGradeText.arabicLines([HadithGrade(grade: "Sample placeholder", gradedBy: "Sample name")]), ["Sample placeholder (Sample name)"])
        XCTAssertEqual(HadithGradeText.arabicLines(nil), [])
    }

    // MARK: - Paths and links

    func testPageURL() {
        XCTAssertEqual(HadithLinks.pageURL(collection: "bukhari", number: "25")?.absoluteString, "https://sunnah.com/bukhari:25")
        XCTAssertEqual(HadithLinks.pageURL(collection: "muslim", number: "7a")?.absoluteString, "https://sunnah.com/muslim:7a")
        XCTAssertEqual(HadithLinks.pageURL(collection: "muslim", number: "8 a")?.absoluteString, "https://sunnah.com/muslim:8a")
        XCTAssertEqual(HadithLinks.pageURL(collection: "muslim", number: "8 a, b", book: "1")?.absoluteString, "https://sunnah.com/muslim/1")
        XCTAssertEqual(HadithLinks.pageURL(collection: "muslim", number: "8 a, b")?.absoluteString, "https://sunnah.com")
        XCTAssertNil(HadithLinks.pageURL(collection: "muslim", number: "7/a"))
        XCTAssertNil(HadithLinks.pageURL(collection: "unknown", number: "1"))
        XCTAssertEqual(HadithLinks.site?.absoluteString, "https://sunnah.com")
    }

    func testPaths() throws {
        XCTAssertEqual(try HadithPaths.collection("bukhari"), "/sunnah/v1/collections/bukhari")
        XCTAssertEqual(try HadithPaths.books("bukhari", page: 2), "/sunnah/v1/collections/bukhari/books?limit=100&page=2")
        XCTAssertEqual(try HadithPaths.chapters("muslim", book: "3", page: 1), "/sunnah/v1/collections/muslim/books/3/chapters?limit=100&page=1")
        XCTAssertEqual(try HadithPaths.hadiths("muslim", book: "Intro1", page: 1), "/sunnah/v1/collections/muslim/books/Intro1/hadiths?limit=100&page=1")
        XCTAssertEqual(try HadithPaths.hadith("hisn", number: "12a"), "/sunnah/v1/collections/hisn/hadiths/12a")
    }

    // MARK: - F1 numbers with a space or comma

    func testMuslimStyleNumbersAreSentBackExactlyPercentEncoded() throws {
        XCTAssertTrue(HadithPaths.isValidNumber("8 a"))
        XCTAssertTrue(HadithPaths.isValidNumber("12 a, b"))
        XCTAssertTrue(HadithPaths.isValidNumber("2552"))
        XCTAssertEqual(try HadithPaths.hadith("muslim", number: "8 a"), "/sunnah/v1/collections/muslim/hadiths/8%20a")
        XCTAssertEqual(try HadithPaths.hadith("muslim", number: "12 a, b"), "/sunnah/v1/collections/muslim/hadiths/12%20a%2C%20b")
        XCTAssertEqual(HadithPaths.spacedForm(of: "2552a"), "2552 a")
        XCTAssertNil(HadithPaths.spacedForm(of: "2552"))
        XCTAssertNil(HadithPaths.spacedForm(of: "8 a"))
        XCTAssertNil(HadithPaths.spacedForm(of: "a8"))
    }

    func testPathValidation() {
        for bad in ["", "1/2", "..", "1?x=2", "%41", "\u{00E9}", " 8", "8 ", ",8", "8+a", String(repeating: "1", count: 25)] {
            XCTAssertFalse(HadithPaths.isValidSegment(bad), bad)
            XCTAssertThrowsError(try HadithPaths.hadith("bukhari", number: bad)) { error in
                XCTAssertEqual(error as? HadithError, .invalidNumber)
            }
        }
        XCTAssertFalse(HadithPaths.isValidSegment("a b"), "book numbers stay letters and digits")
        XCTAssertFalse(HadithPaths.isValidSegment(String(repeating: "1", count: 17)))
        XCTAssertTrue(HadithPaths.isValidSegment(String(repeating: "9", count: 16)))
        XCTAssertThrowsError(try HadithPaths.collection("othercollection")) { error in
            XCTAssertEqual(error as? HadithError, .unknownCollection)
        }
        XCTAssertThrowsError(try HadithPaths.books("bukhari", page: 0))
    }

    func testCatalog() {
        XCTAssertEqual(HadithCatalog.shown, ["bukhari", "muslim"])
        XCTAssertEqual(HadithCatalog.allowed, ["bukhari", "muslim", "hisn", "nawawi40"])
    }

    // MARK: - Store

    func testCacheRoundTrip() {
        let clock = HadithTestClock(start)
        let store = makeStore(clock: clock)
        XCTAssertNil(store.cachedData(for: "/sunnah/v1/collections/bukhari"))
        store.save(Data("one".utf8), for: "/sunnah/v1/collections/bukhari")
        XCTAssertEqual(store.cachedData(for: "/sunnah/v1/collections/bukhari"), Data("one".utf8))
        XCTAssertNil(store.cachedData(for: "/sunnah/v1/collections/muslim"))
    }

    func testCacheExpiresAfterThirtyDays() {
        let clock = HadithTestClock(start)
        let store = makeStore(clock: clock)
        store.save(Data("one".utf8), for: "a")
        clock.now = start.addingTimeInterval(29 * 86_400)
        XCTAssertNotNil(store.cachedData(for: "a"))
        clock.now = start.addingTimeInterval(31 * 86_400)
        XCTAssertNil(store.cachedData(for: "a"))
        XCTAssertEqual(store.cacheSize(), 0, "The expired file is removed")
    }

    func testCacheCapEvictsOldestFirst() {
        let clock = HadithTestClock(start)
        let store = makeStore(clock: clock, maxBytes: 100)
        let blob = Data(repeating: 1, count: 40)
        store.save(blob, for: "first")
        clock.now = start.addingTimeInterval(10)
        store.save(blob, for: "second")
        clock.now = start.addingTimeInterval(20)
        store.save(blob, for: "third")
        XCTAssertNil(store.cachedData(for: "first"))
        XCTAssertNotNil(store.cachedData(for: "second"))
        XCTAssertNotNil(store.cachedData(for: "third"))
        XCTAssertLessThanOrEqual(store.cacheSize(), 100)
    }

    func testBookmarksSurviveEvictionAndExpiry() throws {
        let clock = HadithTestClock(start)
        let store = makeStore(clock: clock, maxBytes: 50)
        let hadith = try decode(Hadith.self, hadithJSON)
        XCTAssertTrue(store.addBookmark(hadith, collection: "bukhari", number: "1", collectionTitle: "Sample Collection"))
        store.save(Data(repeating: 2, count: 40), for: "x")
        clock.now = start.addingTimeInterval(10)
        store.save(Data(repeating: 3, count: 40), for: "y")
        clock.now = start.addingTimeInterval(400 * 86_400)
        store.prune()
        XCTAssertEqual(store.cacheSize(), 0)
        XCTAssertTrue(store.isBookmarked(collection: "bukhari", number: "1"))
        XCTAssertEqual(store.bookmarkedHadith(collection: "bukhari", number: "1"), hadith)
        XCTAssertEqual(store.bookmarks().first?.reference, "Sample Collection 1")
    }

    func testBookmarksNewestFirstAndRemove() throws {
        let clock = HadithTestClock(start)
        let store = makeStore(clock: clock)
        let hadith = try decode(Hadith.self, hadithJSON)
        store.addBookmark(hadith, collection: "bukhari", number: "1", collectionTitle: "One")
        clock.now = start.addingTimeInterval(60)
        store.addBookmark(hadith, collection: "muslim", number: "2", collectionTitle: "Two")
        XCTAssertEqual(store.bookmarks().map(\.id), ["muslim:2", "bukhari:1"])

        store.removeBookmark(collection: "muslim", number: "2")
        XCTAssertEqual(store.bookmarks().map(\.id), ["bukhari:1"])
        XCTAssertNil(store.bookmarkedHadith(collection: "muslim", number: "2"))
        XCTAssertFalse(store.isBookmarked(collection: "muslim", number: "2"))
    }

    // MARK: - Provider

    private func makeProvider(relay: HadithFakeRelay, clock: HadithTestClock? = nil) -> (RelayHadithProvider, HadithStore) {
        let store = makeStore(clock: clock ?? HadithTestClock(start))
        return (RelayHadithProvider(client: relay, store: store), store)
    }

    private func assertHadithError(_ expected: HadithError, relayError: RelayError, file: StaticString = #filePath, line: UInt = #line) async {
        let relay = HadithFakeRelay()
        relay.fail("/sunnah/v1/collections/bukhari/hadiths/9", with: relayError)
        let (provider, _) = makeProvider(relay: relay)
        do {
            _ = try await provider.hadith(collection: "bukhari", number: "9")
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? HadithError, expected, file: file, line: line)
        }
    }

    func testProviderMapsRelayErrors() async {
        await assertHadithError(.notAvailable, relayError: .client(status: 404, code: nil))
        await assertHadithError(.resting, relayError: .server(status: 503))
        await assertHadithError(.rateLimited, relayError: .rateLimited)
        await assertHadithError(.unavailable, relayError: .unauthorized)
        await assertHadithError(.unavailable, relayError: .server(status: 502))
        await assertHadithError(.offline, relayError: .transport)
    }

    func testRelayStatusesMapToMessages() {
        let notFound = RelayClient.error(status: 404, body: Data(#"{"error":"not_found"}"#.utf8))
        XCTAssertEqual(HadithError.message(for: notFound ?? .transport), "This hadith is not available from sunnah.com.")
        let limit = RelayClient.error(status: 503, body: Data(#"{"error":"daily_limit"}"#.utf8))
        XCTAssertEqual(HadithError.message(for: limit ?? .transport), "Hadith from sunnah.com is resting for today. Try again later.")
        let busy = RelayClient.error(status: 429, body: Data())
        XCTAssertEqual(HadithError.message(for: busy ?? .transport), "Too many requests. Try again in a minute.")
        for status in [401, 403, 502] {
            let error = RelayClient.error(status: status, body: Data())
            XCTAssertEqual(HadithError.message(for: error ?? .transport), "Hadith is not available right now. Try again later.")
        }
        XCTAssertEqual(HadithError.message(for: RelayError.transport), "No connection. Try again when you are online.")
    }

    func testProviderUsesDeviceCopyWithinThirtyDays() async throws {
        let relay = HadithFakeRelay()
        let path = "/sunnah/v1/collections/bukhari/hadiths/1"
        relay.serve(path, json: hadithJSON)
        let clock = HadithTestClock(start)
        let (provider, _) = makeProvider(relay: relay, clock: clock)

        let first = try await provider.hadith(collection: "bukhari", number: "1")
        let second = try await provider.hadith(collection: "bukhari", number: "1")
        XCTAssertEqual(first, second)
        XCTAssertEqual(relay.requested, [path])

        clock.now = start.addingTimeInterval(31 * 86_400)
        _ = try await provider.hadith(collection: "bukhari", number: "1")
        XCTAssertEqual(relay.requested, [path, path])
    }

    func testTypedNumberWithoutTheSpaceTriesTheAPISpellingOnce() async throws {
        let relay = HadithFakeRelay()
        let typed = "/sunnah/v1/collections/muslim/hadiths/2552a"
        let spaced = "/sunnah/v1/collections/muslim/hadiths/2552%20a"
        relay.fail(typed, with: .client(status: 404, code: nil))
        relay.serve(spaced, json: hadithJSON)
        let (provider, _) = makeProvider(relay: relay)
        _ = try await provider.hadith(collection: "muslim", number: "2552a")
        XCTAssertEqual(relay.requested, [typed, spaced])
    }

    func testPlainNumberThatIsMissingIsNotRetried() async throws {
        let relay = HadithFakeRelay()
        let path = "/sunnah/v1/collections/muslim/hadiths/99999"
        relay.fail(path, with: .client(status: 404, code: nil))
        let (provider, _) = makeProvider(relay: relay)
        do {
            _ = try await provider.hadith(collection: "muslim", number: "99999")
            XCTFail("expected not available")
        } catch {
            XCTAssertEqual(error as? HadithError, .notAvailable)
        }
        XCTAssertEqual(relay.requested, [path])
    }

    func testProviderFetchesOnlyTheRequestedPage() async throws {
        let relay = HadithFakeRelay()
        let path = "/sunnah/v1/collections/muslim/books/2/hadiths?limit=100&page=3"
        relay.serve(path, json: #"{"data": [\#(hadithJSON)], "total": 300, "limit": 100, "previous": 2, "next": 4}"#)
        let (provider, _) = makeProvider(relay: relay)
        let page = try await provider.hadiths(collection: "muslim", book: "2", page: 3)
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.next, 4)
        XCTAssertEqual(relay.requested, [path])
    }

    func testFailedAnswersAreNotCached() async throws {
        let relay = HadithFakeRelay()
        let path = "/sunnah/v1/collections/bukhari"
        relay.serve(path, json: "not json")
        let (provider, store) = makeProvider(relay: relay)
        do {
            _ = try await provider.collection("bukhari")
            XCTFail("Expected a decoding error")
        } catch {
            XCTAssertEqual(error as? HadithError, .decoding)
        }
        XCTAssertNil(store.cachedData(for: path))
    }

    func testSavedHadithOpensOffline() async throws {
        let relay = HadithFakeRelay()
        let (provider, _) = makeProvider(relay: relay)
        let hadith = try decode(Hadith.self, hadithJSON)
        provider.setSaved(true, hadith: hadith, collection: "bukhari", number: "1", collectionTitle: "Sample Collection")
        XCTAssertTrue(provider.isSaved(collection: "bukhari", number: "1"))

        let opened = try await provider.hadith(collection: "bukhari", number: "1")
        XCTAssertEqual(opened, hadith)
        XCTAssertEqual(relay.requested, [], "No network call for a saved hadith")

        provider.setSaved(false, hadith: hadith, collection: "bukhari", number: "1", collectionTitle: "Sample Collection")
        XCTAssertFalse(provider.isSaved(collection: "bukhari", number: "1"))
        XCTAssertEqual(provider.savedHadith(), [])
    }

    func testProviderRejectsBadNumbersWithoutCalling() async {
        let relay = HadithFakeRelay()
        let (provider, _) = makeProvider(relay: relay)
        do {
            _ = try await provider.hadith(collection: "bukhari", number: "../1")
            XCTFail("Expected invalid number")
        } catch {
            XCTAssertEqual(error as? HadithError, .invalidNumber)
        }
        XCTAssertEqual(relay.requested, [])
    }

    // MARK: - Sections

    private func sample(_ number: String, chapter: String?, title: String? = nil) -> Hadith {
        Hadith(
            collection: "bukhari",
            bookNumber: "1",
            chapterId: chapter,
            hadithNumber: number,
            hadith: [HadithText(lang: "en", chapterNumber: nil, chapterTitle: title, urn: nil, body: "Sample", grades: nil)]
        )
    }

    private func chapter(_ id: String, title: String, intro: String?) -> HadithChapter {
        HadithChapter(
            bookNumber: "1",
            chapterId: id,
            chapter: [HadithChapter.Text(lang: "en", chapterNumber: HadithLooseText(id), chapterTitle: title, intro: intro, ending: nil)]
        )
    }

    func testSectionsFollowHadithOrder() {
        let hadiths = [
            sample("1", chapter: "1"),
            sample("2", chapter: "1"),
            sample("3", chapter: "2", title: "Own Title Two"),
            sample("4", chapter: "1"),
            sample("5", chapter: "9", title: #"Own <a href="/x">Title</a> Nine"#),
        ]
        let chapters = [
            chapter("1", title: "Sample Chapter One", intro: "<p>Sample intro.</p>"),
            chapter("2", title: "Sample Chapter Two", intro: nil),
        ]
        let sections = HadithSections.make(hadiths: hadiths, chapters: chapters)
        XCTAssertEqual(sections.map(\.title), ["Sample Chapter One", "Sample Chapter Two", "Sample Chapter One", "Own Title Nine"])
        XCTAssertEqual(sections.map { $0.hadiths.compactMap(\.hadithNumber) }, [["1", "2"], ["3"], ["4"], ["5"]])
        XCTAssertEqual(sections.map(\.intro), ["<p>Sample intro.</p>", nil, nil, nil])
    }

    func testSectionsEmpty() {
        XCTAssertEqual(HadithSections.make(hadiths: [], chapters: []), [])
    }

    func testDetailChapterTitleIsPlain() {
        XCTAssertEqual(HadithDetailView.plainTitle(#"Sample <a href="/y">Title</a>"#), "Sample Title")
        XCTAssertNil(HadithDetailView.plainTitle(nil))
        XCTAssertNil(HadithDetailView.plainTitle("<p> </p>"))
    }

    // MARK: - Fake provider

    func testFakeProviderUsesPlaceholdersOnly() async throws {
        let fake = FakeHadithProvider()
        let info = try await fake.collection("bukhari")
        XCTAssertEqual(info.englishTitle, "Sample Collection One")
        let hadith = try await fake.hadith(collection: "muslim", number: "3")
        XCTAssertEqual(HadithMarkup.plainText(hadith.english?.body ?? ""), FakeHadithProvider.sampleEnglish)
        do {
            _ = try await fake.hadith(collection: "muslim", number: "999")
            XCTFail("Expected not available")
        } catch {
            XCTAssertEqual(error as? HadithError, .notAvailable)
        }
    }

    func testFactoryGivesFakeWithArgument() {
        XCTAssertEqual(HadithProviderFactory.fakeArgument, "-FSFakeHadith")
        XCTAssertNil(HadithProviderFactory.live(), "No relay inside the unit test host")
    }
}
