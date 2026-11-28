import XCTest
@testable import FiveSkies

/// FABLE decision (Nov 28): reciters above 3% fallback in docs/W4_PRODUCTION.md highlight by ayah.
final class ReciterHighlightTests: XCTestCase {
    func testTheListsDoNotOverlap() {
        XCTAssertTrue(ReciterHighlight.ayahLevelOnly.isDisjoint(with: ReciterHighlight.wordByWord))
        XCTAssertEqual(ReciterHighlight.ayahLevelOnly, [1, 161, 4])
        XCTAssertEqual(ReciterHighlight.wordByWord.count + ReciterHighlight.ayahLevelOnly.count, 21)
        XCTAssertFalse(ReciterHighlight.isWordByWord(1))
        XCTAssertTrue(ReciterHighlight.isWordByWord(7))
        XCTAssertFalse(ReciterHighlight.isWordByWord(999))
    }

    func testAyahLevelReciterNeverHighlightsWords() throws {
        let data = try QuranBundle.load()
        let ayahs = data.ayahs(inSura: 1)
        func timings(_ reciter: Int) -> SurahTimings {
            SurahTimings(reciterID: reciter, chapter: 1, ayahs: ayahs.map { ayah in
                let count = AyahWordSplitter.wordCount(in: ayah.displayText)
                let words = (1...max(1, count)).map { WordTiming(position: $0, start: Double($0), end: Double($0) + 1) }
                return AyahTiming(ayah: ayah.number, start: 0, end: 100, words: words)
            })
        }
        let shatri = SurahFollowAlong(chapter: 1, ayahs: ayahs, timings: timings(4))
        XCTAssertEqual(shatri.ayahsFallingBack, ayahs.count)
        XCTAssertEqual(shatri.fallbackReason(forAyah: 2), .reciterAyahLevel)

        let alafasy = SurahFollowAlong(chapter: 1, ayahs: ayahs, timings: timings(7))
        XCTAssertEqual(alafasy.ayahsFallingBack, 0)
    }

    func testFixedAyahsAreRealAyahs() throws {
        let data = try QuranBundle.load()
        XCTAssertEqual(ReciterHighlight.ayahLevelAyahs.count, 4)
        for ref in ReciterHighlight.ayahLevelAyahs {
            XCTAssertNotNil(data.ayah(ref))
        }
    }
}
