import Combine
import XCTest
@testable import FiveSkies

/// Hadith markup kept between redraws, Arabic marked for speech, and stories progress after a
/// restored backup. Made-up placeholder strings only.
final class LibraryTests: XCTestCase {
    // MARK: - Parsed once

    func testKeptMarkupIsTheSameAsAFreshParse() {
        let samples = [
            "", "Sample", "<p>One <b>two</b></p><p>Three<sup>1</sup></p>",
            "<span class=\"translation\">Sample</span> <span class=\"reference_label\">Label</span>",
        ]
        for html in samples {
            let fresh = HadithMarkup.parse(html)
            XCTAssertEqual(HadithMarkup.paragraphs(html), fresh)
            XCTAssertEqual(HadithMarkup.paragraphs(html), fresh, "asked again")
        }
    }

    /// Two long texts that differ in one character must never share an answer.
    func testLongTextsThatDiffInTheMiddleAreKeptApart() {
        let start = String(repeating: "Sample words here. ", count: 200)
        let one = "<p>\(start)A\(start)</p>"
        let two = "<p>\(start)B\(start)</p>"
        XCTAssertNotEqual(HadithMarkup.paragraphs(one), HadithMarkup.paragraphs(two))
        XCTAssertEqual(HadithMarkup.paragraphs(two), HadithMarkup.parse(two))
        XCTAssertEqual(HadithMarkup.paragraphs(one), HadithMarkup.parse(one))
    }

    // MARK: - Speech

    /// What VoiceOver is given has the very characters of the paragraph on screen.
    func testSpokenParagraphHasTheCharactersOnScreen() {
        for paragraph in HadithMarkup.paragraphs("<p>One <b>two</b><sup>1</sup></p><p>Three<br>four</p>") {
            let spoken = ArabicSpeech.marked(paragraph.plainText)
            XCTAssertEqual(String(spoken.characters), String(paragraph.styled.characters))
            XCTAssertEqual(spoken.languageIdentifier, "ar")
        }
    }

    // MARK: - Made-up data

    func testOnlyMadeUpDataSkipsTheTafsirIndex() {
        XCTAssertFalse(FakeHadithProvider().keepsTafsirIndex)
        XCTAssertTrue(HadithTafsirStubProvider(pages: []).keepsTafsirIndex)
    }

    // MARK: - Restored backup

    @MainActor
    func testStoriesProgressIsReadAgainAfterARestore() async throws {
        let suite = "LibraryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        let store = StoriesStore(fetcher: nil, directory: folder, defaults: defaults, arguments: [])
        store.noteReached(section: 1, sectionCount: 6, collection: "sample", story: "one")

        let key = StoriesRules.storyKey(collection: "sample", story: "two")
        defaults.set([key: 4], forKey: StoriesStore.furthestKey)
        defaults.set([key], forKey: StoriesStore.readKey)

        let reloaded = expectation(description: "reloaded")
        let watching = store.$readKeys.dropFirst().sink { _ in reloaded.fulfill() }
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        await fulfillment(of: [reloaded], timeout: 5)
        watching.cancel()

        XCTAssertEqual(store.progress(collection: "sample", story: "two", sectionCount: 6), StoryProgress(furthestSection: 4, isRead: true))
        XCTAssertNil(store.progress(collection: "sample", story: "one", sectionCount: 6).furthestSection, "the old list is gone")

        // The next save adds to the restored list and does not write the old one over it.
        store.noteReached(section: 2, sectionCount: 6, collection: "sample", story: "three")
        let saved = defaults.dictionary(forKey: StoriesStore.furthestKey) as? [String: [String: Int]]
        XCTAssertEqual(saved?[key]?[StoriesStore.sectionField], 4)
    }
}
