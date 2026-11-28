import XCTest
@testable import FiveSkies

/// Duas from the Quran: a manifest of keys and titles only, checked against the bundled text.
final class QuranDuasTests: XCTestCase {
    func testEveryRangeIsRealWholeAndListedOnce() throws {
        let data = try QuranBundle.load()
        let ranges = QuranDuas.entries.map(\.range)
        XCTAssertEqual(ranges.count, 27)
        XCTAssertEqual(QuranDuas.groups.count, 7)
        XCTAssertEqual(Set(ranges).count, ranges.count)
        for range in ranges {
            XCTAssertTrue(range.isValid(in: data), range.reference)
            XCTAssertLessThanOrEqual(range.first, range.last)
            for ref in range.refs {
                let ayah = try XCTUnwrap(data.ayah(ref))
                // None starts at an ayah 1, so the shown text is the whole stored ayah.
                XCTAssertEqual(ayah.displayText, ayah.text, range.reference)
            }
        }
        XCTAssertEqual(AyahRange(sura: 20, first: 25, last: 28).reference, "20:25-28")
        XCTAssertEqual(AyahRange(sura: 2, first: 201).reference, "2:201")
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
