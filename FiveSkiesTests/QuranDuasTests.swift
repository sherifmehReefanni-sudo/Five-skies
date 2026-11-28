import XCTest
@testable import FiveSkies

/// Duas from the Quran: a manifest of keys and titles only, checked against the bundled text.
final class QuranDuasTests: XCTestCase {
    func testEveryKeyIsARealAyahAndAppearsOnce() throws {
        let data = try QuranBundle.load()
        let refs = QuranDuas.entries.map(\.ref)
        XCTAssertEqual(refs.count, 5)
        XCTAssertEqual(Set(refs).count, refs.count)
        for ref in refs {
            let ayah = try XCTUnwrap(data.ayah(ref), "\(ref.sura):\(ref.aya) is not in the bundled text")
            // Whole ayah: none of these is an ayah 1, so the shown text is the stored text.
            XCTAssertEqual(ayah.displayText, ayah.text)
        }
    }

    func testTitlesArePlainEnglish() {
        for entry in QuranDuas.entries {
            XCTAssertFalse(entry.title.isEmpty)
            XCTAssertFalse(entry.title.contains("\u{2014}"))
            XCTAssertTrue(entry.title.unicodeScalars.allSatisfy { $0.isASCII }, entry.title)
        }
    }
}

/// The translation picked for Learn when the user has none yet.
final class ReadingAidsDefaultTests: XCTestCase {
    private func info(_ id: Int, _ language: String) -> TranslationInfo {
        TranslationInfo(id: id, name: "T\(id)", authorName: nil, languageName: language)
    }

    func testPrefersTheListedEnglishTranslationsInOrder() {
        XCTAssertEqual(TranslationStore.defaultEnglish(in: [info(85, "english"), info(131, "english")])?.id, 131)
        XCTAssertEqual(TranslationStore.defaultEnglish(in: [info(85, "english"), info(7, "french")])?.id, 85)
    }

    func testFallsBackToAnyEnglishThenNothing() {
        XCTAssertEqual(TranslationStore.defaultEnglish(in: [info(7, "french"), info(99, "English")])?.id, 99)
        XCTAssertNil(TranslationStore.defaultEnglish(in: [info(7, "french")]))
    }
}
