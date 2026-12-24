import SwiftUI
import XCTest
@testable import FiveSkies

/// The ayah lesson, run on the stored text itself: the string that is drawn is always the stored one,
/// and only the ink of one whole word changes. No Quran text is typed here.
final class FinishAyahLessonTests: XCTestCase {
    private func ayahs() throws -> [Ayah] {
        try QuranBundle.load().ayahs(inSura: FinishAyahLesson.sura)
    }

    private func rounds() throws -> [FinishAyahRound] {
        var generator = SystemRandomNumberGenerator()
        return FinishAyahLesson.rounds(ayahs: try ayahs(), using: &generator)
    }

    private func scalars(_ text: String) -> [UInt32] {
        text.unicodeScalars.map(\.value)
    }

    // MARK: - The text

    func testEveryAyahIsARoundWithItsStoredText() throws {
        let stored = try ayahs()
        let all = try rounds()
        XCTAssertEqual(stored.count, 7)
        XCTAssertEqual(all.map(\.ayah), stored.map(\.number))
        for (ayah, round) in zip(stored, all) {
            XCTAssertEqual(scalars(round.words.text), scalars(ayah.text), "ayah \(ayah.number)")
        }
    }

    func testTheDrawnStringIsTheStoredStringInEveryState() throws {
        for (ayah, round) in zip(try ayahs(), try rounds()) {
            for mark in [FinishAyahTextView.Mark.none, .hidden(round.hidden), .placed(round.hidden), .hidden(99)] {
                let drawn = FinishAyahTextView.attributed(round.words, mark: mark)
                XCTAssertEqual(scalars(String(drawn.characters)), scalars(ayah.text), "ayah \(ayah.number), \(mark)")
            }
        }
    }

    func testOnlyTheWaitingWordHasClearInkAndItIsWhole() throws {
        for round in try rounds() {
            let word = FinishAyahLesson.slice(round.words, round.hidden)
            let drawn = FinishAyahTextView.attributed(round.words, mark: .hidden(round.hidden))
            var clear: [UInt32] = []
            for run in drawn.runs {
                let ink: Color? = run.foregroundColor
                if ink == Color.clear {
                    clear += drawn[run.range].unicodeScalars.map(\.value)
                } else {
                    XCTAssertNil(ink, "The other words are left alone")
                }
            }
            XCTAssertEqual(clear, scalars(word), "ayah \(round.ayah)")

            let placed = FinishAyahTextView.attributed(round.words, mark: .placed(round.hidden))
            for run in placed.runs {
                let ink: Color? = run.foregroundColor
                XCTAssertNotEqual(ink, Color.clear, "Nothing stays hidden once the word is placed")
            }
            XCTAssertEqual(FinishAyahTextView.attributed(round.words, mark: .none), AttributedString(round.words.text))
        }
    }

    func testTheWaitingWordIsTheLastOne() throws {
        for round in try rounds() {
            XCTAssertEqual(round.hidden, round.words.count - 1)
            XCTAssertEqual(round.words.offsets[round.hidden].upperBound, round.words.text.unicodeScalars.count)
        }
    }

    func testVoiceOverHearsTheShownWordsAndNotTheHiddenOne() throws {
        for round in try rounds() {
            let spoken = FinishAyahLesson.spokenBefore(round.words, hidden: round.hidden)
            let all = scalars(round.words.text)
            XCTAssertEqual(scalars(spoken), Array(all.prefix(round.words.offsets[round.hidden - 1].upperBound)))
        }
    }

    // MARK: - The choices

    func testThreeFairChoicesFromTheSameSurah() throws {
        let loaded = try ayahs()
        let stored = loaded.map { HifzWords(text: $0.displayText) }
        var generator = SystemRandomNumberGenerator()
        let surah = Set(stored.flatMap { words in (0..<words.count).map { scalars(FinishAyahLesson.slice(words, $0)) } })
        // The order is drawn by lot, so look at many.
        for _ in 0..<40 {
            for round in FinishAyahLesson.rounds(ayahs: loaded, using: &generator) {
                XCTAssertEqual(round.choices.count, 3)
                XCTAssertEqual(round.choices.map(\.id), [0, 1, 2])
                XCTAssertEqual(round.choices.filter(\.isRight).count, 1)
                XCTAssertEqual(Set(round.choices.map { FinishAyahLesson.letters(of: $0.word) }).count, 3)
                let own = Set((0..<round.words.count).map { FinishAyahLesson.letters(of: FinishAyahLesson.slice(round.words, $0)) })
                for choice in round.choices {
                    XCTAssertTrue(surah.contains(scalars(choice.word)), "Exactly as stored")
                    if choice.isRight {
                        XCTAssertEqual(scalars(choice.word), scalars(FinishAyahLesson.slice(round.words, round.hidden)))
                    } else {
                        XCTAssertFalse(own.contains(FinishAyahLesson.letters(of: choice.word)))
                    }
                }
            }
        }
    }

    func testNoRoundWithoutEnoughWords() throws {
        var generator = SystemRandomNumberGenerator()
        XCTAssertTrue(FinishAyahLesson.rounds(ayahs: [], using: &generator).isEmpty)
        XCTAssertTrue(FinishAyahLesson.rounds(ayahs: [try XCTUnwrap(try ayahs().first)], using: &generator).isEmpty)
        XCTAssertEqual(FinishAyahLesson.slice(HifzWords(text: ""), 0), "")
    }

    // MARK: - The gap and the flight

    func testTheGapIsAtTheLeftEndOfTheLastLine() throws {
        let line = CGRect(x: 20, y: 73, width: 180, height: 73)
        let gap = try XCTUnwrap(FinishAyahGap.rect(line: line, wordWidth: 60, in: CGSize(width: 240, height: 146)))
        XCTAssertEqual(gap, CGRect(x: 20, y: 73, width: 60, height: 73))
        XCTAssertNil(FinishAyahGap.rect(line: line, wordWidth: 0, in: CGSize(width: 240, height: 146)))
        XCTAssertNil(FinishAyahGap.rect(line: line, wordWidth: 60, in: CGSize(width: 240, height: 90)), "Outside the text")
    }

    func testTheWordArrivesFromStraightBelow() {
        let from = CGPoint(x: 300, y: 600), to = CGPoint(x: 90, y: 250)
        XCTAssertEqual(FinishAyahGap.path(from: from, to: to, at: 0), from)
        XCTAssertEqual(FinishAyahGap.path(from: from, to: to, at: 1), to)
        var last = from
        for part in 1...20 {
            let here = FinishAyahGap.path(from: from, to: to, at: CGFloat(part) / 20)
            XCTAssertLessThan(here.y, last.y, "Always rising, never above its place")
            XCTAssertGreaterThanOrEqual(here.y, to.y - 0.001)
            if here.y < to.y + 60 {
                XCTAssertLessThan(abs(here.x - to.x), 12, "In its own column before it reaches the line")
            }
            last = here
        }
    }

    func testProgressLeavesRoomForTheWholeSurah() {
        XCTAssertEqual(FinishAyahLesson.progress(finished: 0, of: 7), 0)
        XCTAssertEqual(FinishAyahLesson.progress(finished: 7, of: 7), 0.875)
        XCTAssertEqual(FinishAyahLesson.progress(finished: 1, of: 0), 0)
    }
}
