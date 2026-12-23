import XCTest
@testable import FiveSkies

/// VoiceOver gets the stored Arabic whole, marked as Arabic, and nothing else is marked.
/// The Arabic comes from the bundled Quran file only.
final class ReaderSpeechTests: XCTestCase {
    private static var cached: QuranData?

    private func data() throws -> QuranData {
        if let cached = Self.cached { return cached }
        let loaded = try QuranBundle.load()
        Self.cached = loaded
        return loaded
    }

    func testMarkingKeepsEveryScalarOfEveryAyah() throws {
        for ayah in try data().ayahsBySura.joined() {
            let marked = ArabicSpeech.marked(ayah.displayText)
            XCTAssertTrue(
                marked.unicodeScalars.elementsEqual(ayah.displayText.unicodeScalars),
                "\(ayah.sura):\(ayah.number) changed"
            )
        }
    }

    func testTheWholeAyahIsMarkedAsArabic() throws {
        let stored = try XCTUnwrap(try data().ayahs(inSura: 2).last).displayText
        let marked = ArabicSpeech.marked(stored)
        XCTAssertEqual(marked.runs.count, 1)
        XCTAssertEqual(marked.languageIdentifier, "ar")
    }

    func testOnlyTheArabicPartIsMarked() throws {
        let stored = try XCTUnwrap(try data().ayahs(inSura: 1).first).displayText
        let spoken = ArabicSpeech.spoken([.arabic(stored), .plain("Translation: Sample")])
        XCTAssertTrue(spoken.unicodeScalars.elementsEqual("\(stored)\nTranslation: Sample".unicodeScalars))
        let arabic = spoken.runs.filter { $0.languageIdentifier == "ar" }
        XCTAssertEqual(arabic.count, 1)
        let run = try XCTUnwrap(arabic.first)
        XCTAssertTrue(spoken[run.range].unicodeScalars.elementsEqual(stored.unicodeScalars))
        XCTAssertTrue(spoken.runs.contains { $0.languageIdentifier == nil })
    }

    func testEmptyPartsGiveAnEmptyLabel() {
        XCTAssertTrue(ArabicSpeech.spoken([]).characters.isEmpty)
    }

    func testAyahValueReadsArabicThenTransliterationThenTranslation() throws {
        let stored = try XCTUnwrap(try data().ayahs(inSura: 1).first).displayText
        XCTAssertEqual(
            SurahReaderView.ayahSpeechParts(arabic: stored, transliteration: "Sample letters", translation: "Sample meaning"),
            [.arabic(stored), .plain("Transliteration: Sample letters"), .plain("Translation: Sample meaning")]
        )
        XCTAssertEqual(
            SurahReaderView.ayahSpeechParts(arabic: stored, transliteration: nil, translation: ""),
            [.arabic(stored)]
        )
    }
}
