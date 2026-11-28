import XCTest
@testable import FiveSkies

/// A relay that answers from canned JSON by exact relative path. Unknown paths act as offline.
final class TafsirFakeRelay: RelayFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: Data] = [:]
    private var log: [String] = []

    func serve(_ path: String, json: String) {
        lock.withLock { answers[path] = Data(json.utf8) }
    }

    var requested: [String] {
        lock.withLock { log }
    }

    func data(relativePath: String) async throws -> Data {
        let answer: Data? = lock.withLock {
            log.append(relativePath)
            return answers[relativePath]
        }
        guard let answer else { throw RelayError.transport }
        return answer
    }
}

/// Round E3: the Tafsir sheet's pure logic. Synthetic data only, no religious text.
final class TafsirTests: XCTestCase {
    private func info(_ id: Int, _ name: String, language: String? = "english") -> TafsirInfo {
        TafsirInfo(id: id, name: name, authorName: "Author \(id)", languageName: language)
    }

    // MARK: - Default pick

    func testDefaultPrefersAbridgedIbnKathir() {
        let list = [
            info(1, "Other English Tafsir"),
            info(2, "Maarif ul Quran"),
            info(3, "Tafsir Ibn Kathir"),
            info(4, "Tafsir Ibn Kathir (abridged)"),
            info(5, "Tafsir Ibn Kathir Abridged", language: "arabic")
        ]
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.id, 4)
    }

    func testDefaultTakesIbnKathirWithoutAbridged() {
        let list = [
            info(1, "Other English Tafsir"),
            info(2, "Ma'arif al-Qur'an"),
            info(3, "tafsir ibn kathir")
        ]
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.id, 3)
    }

    func testDefaultSkipsNonEnglishIbnKathir() {
        let list = [
            info(1, "Tafsir Ibn Kathir (abridged)", language: "Arabic"),
            info(2, "Other English Tafsir"),
            info(3, "Ma'arif al-Qur'an")
        ]
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.id, 3)
    }

    func testDefaultMatchesBothMaarifSpellings() {
        XCTAssertEqual(TafsirChoice.defaultPick(in: [info(1, "First"), info(2, "Maarif ul Quran")])?.id, 2)
        XCTAssertEqual(TafsirChoice.defaultPick(in: [info(1, "First"), info(2, "Ma'arif al-Qur'an")])?.id, 2)
        XCTAssertEqual(TafsirChoice.defaultPick(in: [info(1, "First"), info(2, "Ma\u{2019}arif al-Qur\u{2019}an")])?.id, 2)
    }

    func testDefaultFallsBackToFirstEnglish() {
        let list = [
            info(1, "Some Tafsir", language: "urdu"),
            info(2, "Second Tafsir", language: "English"),
            info(3, "Third Tafsir")
        ]
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.id, 2)
    }

    func testDefaultIsNilWithoutEnglish() {
        XCTAssertNil(TafsirChoice.defaultPick(in: []))
        XCTAssertNil(TafsirChoice.defaultPick(in: [info(1, "Tafsir Ibn Kathir", language: "arabic"), info(2, "Other", language: nil)]))
    }

    func testResolveKeepsSavedEnglishChoice() {
        let list = [info(1, "Tafsir Ibn Kathir (abridged)"), info(2, "Other English Tafsir"), info(3, "Other", language: "urdu")]
        XCTAssertEqual(TafsirChoice.resolve(in: list, savedID: 2)?.id, 2)
        XCTAssertEqual(TafsirChoice.resolve(in: list, savedID: 3)?.id, 1, "A saved non-English id falls back to the default")
        XCTAssertEqual(TafsirChoice.resolve(in: list, savedID: 99)?.id, 1, "A saved id no longer listed falls back to the default")
        XCTAssertEqual(TafsirChoice.resolve(in: list, savedID: nil)?.id, 1)
    }

    func testSelectionStoreKeepsOnlyTheID() throws {
        let name = "TafsirTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = TafsirSelectionStore(defaults: defaults)
        XCTAssertNil(store.savedID)
        store.save(id: 169)
        XCTAssertEqual(store.savedID, 169)
        XCTAssertEqual(defaults.integer(forKey: "tafsir.selectedID"), 169)
        XCTAssertEqual(TafsirSelectionStore(defaults: defaults).savedID, 169)
    }

    // MARK: - HTML to plain text

    func testPlainTextStripsTagsAndDecodesEntities() {
        let html = "<h2 class=\"title\">Heading</h2>\n<p>One &amp; two</p><p>Say &quot;hi&quot; &#39;x&#39; &apos;y&apos;<br/>next line</p>\n\n\n<p>  </p><p>Last&nbsp;line &#x41;&#66; &lt;b&gt; &amp;lt;</p>"
        XCTAssertEqual(
            TafsirPlainText.from(html: html),
            "Heading\n\nOne & two\n\nSay \"hi\" 'x' 'y'\nnext line\n\nLast line AB <b> &lt;"
        )
    }

    func testPlainTextCollapsesWhitespaceAndRemovesScripts() {
        let html = "<div>First   part\n   of a\tline</div><script>var x = 1;</script><style>p { }</style><!-- note --><span>Second</span> <b>bold</b><br><br><br><br>Third"
        XCTAssertEqual(TafsirPlainText.from(html: html), "First part of a line\n\nSecond bold\n\nThird")
    }

    func testPlainTextKeepsUnknownEntitiesAndPlainText() {
        XCTAssertEqual(TafsirPlainText.from(html: "Fish &chips; &unknownthing; done"), "Fish &chips; &unknownthing; done")
        XCTAssertEqual(TafsirPlainText.from(html: "No markup at all."), "No markup at all.")
        XCTAssertEqual(TafsirPlainText.from(html: "<p></p><br>"), "")
    }

    func testPlainTextListItemsBecomeLines() {
        XCTAssertEqual(TafsirPlainText.from(html: "<ul><li>One</li><li>Two</li></ul>"), "One\nTwo")
    }

    func testParagraphsSplitAtBlankLines() {
        XCTAssertEqual(TafsirPlainText.paragraphs("A\nB\n\nC\n\n"), ["A\nB", "C"])
    }

    // MARK: - Decoding and paths

    private static let listJSON = """
    {"tafsirs":[
      {"id":169,"name":"Sample Kathir Abridged","author_name":"Author A","slug":"a","language_name":"english","translated_name":{"name":"Sample Kathir Abridged","language_name":"english"}},
      {"id":"168","name":null,"author_name":"Author B","language_name":"english","translated_name":{"name":"Sample Second","language_name":"english"}},
      {"id":14,"name":"Sample Other Language","author_name":"Author C","language_name":"arabic"},
      {"name":"No id"},
      {"id":"x","name":"Bad id"},
      {"id":20,"name":"Sample Third","language_name":"ENGLISH","translated_name":"not an object"}
    ]}
    """

    func testListDecodesLeniently() throws {
        let response = try RelayClient.makeDecoder().decode(TafsirListResponse.self, from: Data(Self.listJSON.utf8))
        XCTAssertEqual(response.tafsirs.map(\.id), [169, 168, 14, 20])
        XCTAssertEqual(response.tafsirs[0].name, "Sample Kathir Abridged")
        XCTAssertEqual(response.tafsirs[0].authorName, "Author A")
        XCTAssertEqual(response.tafsirs[1].name, "Sample Second", "A missing name falls back to translated_name.name")
        XCTAssertEqual(TafsirChoice.english(response.tafsirs).map(\.id), [169, 168, 20])
    }

    func testListWithoutTafsirsDecodesEmpty() throws {
        let response = try RelayClient.makeDecoder().decode(TafsirListResponse.self, from: Data("{}".utf8))
        XCTAssertTrue(response.tafsirs.isEmpty)
    }

    private static let verseJSON = """
    {"verse":{"id":262,"verse_number":255,"verse_key":"2:255","tafsirs":[
      {"id":1,"resource_id":"168","resource_name":"Sample Second","text":"<p>Wrong one</p>"},
      {"id":2,"resource_id":169,"name":"Sample Kathir Abridged","language_id":38,"text":"<h2>Part</h2><p>Sample &amp; commentary.</p>"}
    ]}}
    """

    func testVerseDecodesAndPicksMatchingResource() throws {
        let response = try RelayClient.makeDecoder().decode(TafsirVerseResponse.self, from: Data(Self.verseJSON.utf8))
        XCTAssertEqual(response.verse?.tafsirs.count, 2)
        XCTAssertEqual(response.verse?.tafsirs.first?.resourceId, 168)
        XCTAssertEqual(response.verse?.tafsirs.first?.resourceName, "Sample Second")
        XCTAssertEqual(response.verse?.tafsirs.last?.resourceName, "Sample Kathir Abridged", "Falls back to name")
        XCTAssertEqual(response.html(for: 169), "<h2>Part</h2><p>Sample &amp; commentary.</p>")
        XCTAssertEqual(response.html(for: 168), "<p>Wrong one</p>")
        XCTAssertNil(response.html(for: 5))
    }

    func testVerseWithoutIdsTakesASingleEntry() throws {
        let json = #"{"verse":{"tafsirs":[{"text":"<p>Only</p>"}]}}"#
        let response = try RelayClient.makeDecoder().decode(TafsirVerseResponse.self, from: Data(json.utf8))
        XCTAssertEqual(response.html(for: 7), "<p>Only</p>")
        let empty = try RelayClient.makeDecoder().decode(TafsirVerseResponse.self, from: Data(#"{"verse":{}}"#.utf8))
        XCTAssertNil(empty.html(for: 7))
    }

    func testPathsStayInsideTheRelayAllowList() throws {
        XCTAssertEqual(RelayTafsirProvider.listPath, "/api/v4/resources/tafsirs?language=en")
        let verse = RelayTafsirProvider.commentaryPath(tafsirID: 169, sura: 2, ayah: 255)
        XCTAssertEqual(verse, "/api/v4/verses/by_key/2:255?tafsirs=169")
        for path in [RelayTafsirProvider.listPath, verse] {
            XCTAssertFalse(path.hasPrefix("/api/v4/tafsirs"), "The relay does not allow the tafsirs/ prefix")
            let base = try XCTUnwrap(URL(string: "https://relay.example.com"))
            XCTAssertNoThrow(try RelayClient.url(base: base, relativePath: path))
        }
    }

    func testRelayProviderLoadsListAndCommentary() async throws {
        let relay = TafsirFakeRelay()
        relay.serve(RelayTafsirProvider.listPath, json: Self.listJSON)
        relay.serve(RelayTafsirProvider.commentaryPath(tafsirID: 169, sura: 2, ayah: 255), json: Self.verseJSON)
        let provider = RelayTafsirProvider(client: relay)

        let list = try await provider.englishTafsirs()
        XCTAssertEqual(list.map(\.id), [169, 168, 20])
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.id, 169, "No name matches, so the first English one")

        let text = try await provider.commentary(tafsirID: 169, sura: 2, ayah: 255)
        XCTAssertEqual(text, "Part\n\nSample & commentary.")
        XCTAssertEqual(relay.requested, [
            "/api/v4/resources/tafsirs?language=en",
            "/api/v4/verses/by_key/2:255?tafsirs=169"
        ])
    }

    func testRelayProviderErrors() async throws {
        let relay = TafsirFakeRelay()
        relay.serve(RelayTafsirProvider.listPath, json: #"{"tafsirs":[{"id":1,"name":"Other","language_name":"urdu"}]}"#)
        relay.serve(RelayTafsirProvider.commentaryPath(tafsirID: 3, sura: 1, ayah: 1), json: Self.verseJSON)
        let provider = RelayTafsirProvider(client: relay)

        do {
            _ = try await provider.englishTafsirs()
            XCTFail("Expected noEnglishTafsir")
        } catch {
            XCTAssertEqual(error as? TafsirError, .noEnglishTafsir)
        }
        do {
            _ = try await provider.commentary(tafsirID: 3, sura: 1, ayah: 1)
            XCTFail("Expected empty")
        } catch {
            XCTAssertEqual(error as? TafsirError, .empty)
        }
        do {
            _ = try await provider.commentary(tafsirID: 3, sura: 115, ayah: 1)
            XCTFail("Expected invalidAyah")
        } catch {
            XCTAssertEqual(error as? TafsirError, .invalidAyah)
        }
        do {
            _ = try await provider.commentary(tafsirID: 4, sura: 1, ayah: 2)
            XCTFail("Expected offline")
        } catch {
            XCTAssertEqual(error as? RelayError, .transport)
        }
    }

    func testFakeProviderOffersTwoEnglishSamples() async throws {
        let provider = FakeTafsirProvider()
        let list = try await provider.englishTafsirs()
        XCTAssertEqual(list.map(\.name), ["Sample Tafsir One", "Sample Tafsir Two"])
        XCTAssertTrue(list.allSatisfy(\.isEnglish))
        XCTAssertEqual(TafsirChoice.defaultPick(in: list)?.name, "Sample Tafsir One")
        let text = try await provider.commentary(tafsirID: list[1].id, sura: 1, ayah: 1)
        XCTAssertEqual(text, "Sample commentary for testing.")
    }

    func testCreditAndMessages() {
        XCTAssertEqual(info(1, "Sample Name").creditLine, "Tafsir: Sample Name, through Quran Foundation")
        XCTAssertNil(TafsirInfo(id: 1, name: "A", authorName: "  ", languageName: "english").displayAuthor)
        XCTAssertEqual(TafsirSheet.message(for: RelayError.transport), "No connection. Try again when you are online.")
        XCTAssertEqual(TafsirSheet.message(for: RelayError.notConfigured), TafsirSheet.needsConnectionLine)
        XCTAssertEqual(TafsirSheet.message(for: RelayError.server(status: 500)), "The tafsir could not be loaded. Try again.")
    }
}
