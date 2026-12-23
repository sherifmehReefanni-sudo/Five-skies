import SwiftUI
import Observation
import XCTest
@testable import FiveSkies

/// Following the recitation in the reader, "Play from this ayah" and the ayah's spoken value.
/// Placeholder English only; no scripture.
final class ReaderFollowTests: XCTestCase {
    func testFollowsOnlyThisSurahWhileOn() {
        XCTAssertEqual(ReaderFollow.target(follows: true, readerChapter: 2, playingChapter: 2, currentAyah: 5, ayahCount: 286), 5)
        XCTAssertNil(ReaderFollow.target(follows: false, readerChapter: 2, playingChapter: 2, currentAyah: 5, ayahCount: 286))
        XCTAssertNil(ReaderFollow.target(follows: true, readerChapter: 2, playingChapter: 3, currentAyah: 5, ayahCount: 286))
        XCTAssertNil(ReaderFollow.target(follows: true, readerChapter: 2, playingChapter: nil, currentAyah: 5, ayahCount: 286))
        XCTAssertNil(ReaderFollow.target(follows: true, readerChapter: 2, playingChapter: 2, currentAyah: nil, ayahCount: 286))
    }

    func testIgnoresAyahsOutsideTheSurah() {
        XCTAssertNil(ReaderFollow.target(follows: true, readerChapter: 1, playingChapter: 1, currentAyah: 8, ayahCount: 7))
        XCTAssertNil(ReaderFollow.target(follows: true, readerChapter: 1, playingChapter: 1, currentAyah: 0, ayahCount: 7))
        XCTAssertEqual(ReaderFollow.target(follows: true, readerChapter: 1, playingChapter: 1, currentAyah: 7, ayahCount: 7), 7)
    }

    func testAnchorIsInTheUpperThird() {
        XCTAssertLessThan(ReaderFollow.anchor.y, 1.0 / 3.0)
        XCTAssertGreaterThan(ReaderFollow.anchor.y, 0)
    }

    func testPlayFromTitle() {
        XCTAssertEqual(QuranListenModel.playFromAyahTitle(startsAtBeginning: false), "Play from this ayah")
        XCTAssertEqual(
            QuranListenModel.playFromAyahTitle(startsAtBeginning: true),
            "Play from this ayah (starts at the beginning for this reciter)"
        )
    }

    func testProblemKeepsTheChosenAyahForRetry() {
        let plain = ListenPlayProblem(chapter: 2, chapterName: "Surah 2", kind: .unavailable)
        XCTAssertNil(plain.fromAyah)
        let fromAyah = ListenPlayProblem(chapter: 2, chapterName: "Surah 2", kind: .unavailable, fromAyah: 5)
        XCTAssertEqual(fromAyah.fromAyah, 5)
    }

    func testAccessibilityValueOrder() {
        func spoken(_ transliteration: String?, _ translation: String?) -> String {
            let parts = SurahReaderView.ayahSpeechParts(arabic: "stored", transliteration: transliteration, translation: translation)
            return String(ArabicSpeech.spoken(parts).characters)
        }
        XCTAssertEqual(spoken(nil, nil), "stored")
        XCTAssertEqual(spoken(nil, "meaning"), "stored\nTranslation: meaning")
        XCTAssertEqual(spoken("sounds", "meaning"), "stored\nTransliteration: sounds\nTranslation: meaning")
        XCTAssertEqual(spoken("", nil), "stored")
    }

    func testRecitingHighlightBelongsToOneAyahOnly() {
        let reciting = ReaderReciting()
        XCTAssertNil(reciting.highlight(forAyah: 3))
        reciting.update(.wholeAyah(ayah: 3))
        XCTAssertEqual(reciting.highlight(forAyah: 3), .wholeAyah(ayah: 3))
        XCTAssertNil(reciting.highlight(forAyah: 4))
        reciting.update(nil)
        XCTAssertNil(reciting.highlight(forAyah: 3))
    }

    /// The player reports its position many times a second. Rows may only hear about a new word.
    func testRecitingTellsNobodyWhenNothingChanged() {
        let reciting = ReaderReciting()
        reciting.update(.betweenWords(ayah: 3))
        let changed = expectation(description: "same highlight")
        changed.isInverted = true
        withObservationTracking {
            _ = reciting.current
        } onChange: {
            changed.fulfill()
        }
        reciting.update(.betweenWords(ayah: 3))
        wait(for: [changed], timeout: 0.1)
    }
}
