import XCTest
@testable import FiveSkies

// The Listen buttons outside stories and hadith (FiveSkies/Learn/Path/ListenMoreText.swift).
// Every text here is a placeholder or one of the app's own notes read from its constant.
// No religious text is typed. Arabic script is only ever built from code points at run time.

private func listenMoreScalars(_ values: [UInt32]) -> String {
    var view = String.UnicodeScalarView()
    for value in values {
        if let scalar = Unicode.Scalar(value) {
            view.append(scalar)
        }
    }
    return String(view)
}

final class ListenMoreTextTests: XCTestCase {
    // MARK: Pieces

    func testSegmentsKeepOrderIdsAndKinds() {
        let segments = ListenMoreText.segments([
            ListenMoreText.Piece(id: "a", text: "Placeholder heading", kind: .heading),
            ListenMoreText.Piece(id: "b", text: "Placeholder paragraph one."),
            ListenMoreText.Piece(id: "c", text: "Placeholder paragraph two.")
        ])
        XCTAssertEqual(segments.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(segments.map(\.kind), [.heading, .paragraph, .paragraph])
        XCTAssertEqual(segments.map(\.text), ["Placeholder heading", "Placeholder paragraph one.", "Placeholder paragraph two."])
    }

    func testSegmentsDropPiecesWithNothingToRead() {
        let arabicOnly = listenMoreScalars([0x0627, 0x0628, 0x062A])
        let segments = ListenMoreText.segments([
            ListenMoreText.Piece(id: "empty", text: ""),
            ListenMoreText.Piece(id: "marks", text: " ... "),
            ListenMoreText.Piece(id: "arabic", text: arabicOnly),
            ListenMoreText.Piece(id: "kept", text: "Placeholder.")
        ])
        XCTAssertEqual(segments.map(\.id), ["kept"])
    }

    func testSpeechLeavesOutArabicScriptButKeepsTheRest() {
        let glyph = listenMoreScalars([0xFDFA])
        let segments = ListenMoreText.segments([
            ListenMoreText.Piece(id: "mixed", text: "Placeholder \(glyph) words")
        ])
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments.first?.text, "Placeholder  words")
        XCTAssertFalse(ListenMeaningText.containsArabicScript(segments.first?.text ?? ""))
    }

    // MARK: Tafsir

    func testTafsirSegmentsFollowTheSheetParagraphs() {
        let text = "First placeholder paragraph.\n\nSecond placeholder paragraph.\n\n\n\nThird one."
        let shown = TafsirPlainText.paragraphs(text)
        let segments = ListenMoreText.tafsirSegments(text: text)
        XCTAssertEqual(segments.map(\.text), shown)
        XCTAssertEqual(segments.map(\.id), shown.indices.map { ListenMoreText.tafsirParagraphID($0) })
    }

    func testTafsirSegmentIdsKeepTheParagraphIndexWhenOneIsSkipped() {
        let arabicOnly = listenMoreScalars([0x0642, 0x0644])
        let text = "First placeholder.\n\n\(arabicOnly)\n\nThird placeholder."
        let segments = ListenMoreText.tafsirSegments(text: text)
        XCTAssertEqual(segments.map(\.id), [ListenMoreText.tafsirParagraphID(0), ListenMoreText.tafsirParagraphID(2)])
    }

    func testTafsirSourceChangesWithTafsirAndAyah() {
        let base = ListenMoreText.tafsirSourceID(tafsirID: 1, sura: 2, ayah: 3)
        XCTAssertNotEqual(base, ListenMoreText.tafsirSourceID(tafsirID: 9, sura: 2, ayah: 3))
        XCTAssertNotEqual(base, ListenMoreText.tafsirSourceID(tafsirID: 1, sura: 2, ayah: 4))
        XCTAssertNotEqual(base, ListenMoreText.tafsirSourceID(tafsirID: 1, sura: 3, ayah: 3))
        XCTAssertEqual(ListenMoreText.tafsirSegments(text: ""), [])
    }

    // MARK: Meaning of a passage

    private func placeholderMeaning(_ ref: AyahRef) -> String? {
        "Placeholder meaning \(ref.sura) \(ref.aya)<sup foot_note=1>1</sup>."
    }

    func testMeaningSegmentsAreOnePerAyahInOrderWithoutFootnotes() {
        let range = AyahRange(sura: 20, first: 25, last: 28)
        let segments = ListenMoreText.meaningSegments(
            range: range,
            showsTranslation: true,
            isEnglish: true,
            text: placeholderMeaning
        )
        XCTAssertEqual(segments.count, 4)
        XCTAssertEqual(segments.map(\.id), range.refs.map { ListenMoreText.meaningSegmentID($0) })
        XCTAssertEqual(segments.first?.text, "Placeholder meaning 20 25.")
        XCTAssertEqual(segments.last?.text, "Placeholder meaning 20 28.")
        XCTAssertFalse(segments.contains { $0.text.contains("<sup") })
    }

    func testMeaningHiddenWhenSwitchedOffOrNotEnglish() {
        let range = AyahRange(sura: 2, first: 201)
        XCTAssertEqual(
            ListenMoreText.meaningSegments(range: range, showsTranslation: false, isEnglish: true, text: placeholderMeaning),
            []
        )
        XCTAssertEqual(
            ListenMoreText.meaningSegments(range: range, showsTranslation: true, isEnglish: false, text: placeholderMeaning),
            []
        )
    }

    func testMeaningHiddenWhenNothingIsDownloadedOrAnAyahIsMissing() {
        let range = AyahRange(sura: 26, first: 83, last: 85)
        XCTAssertEqual(
            ListenMoreText.meaningSegments(range: range, showsTranslation: true, isEnglish: true, text: { _ in nil }),
            []
        )
        let partial = ListenMoreText.meaningSegments(
            range: range,
            showsTranslation: true,
            isEnglish: true,
            text: { $0.aya == 84 ? nil : "Placeholder." }
        )
        XCTAssertEqual(partial, [])
    }

    func testMeaningSourceNamesTheScreenAndThePassage() {
        let range = AyahRange(sura: 20, first: 25, last: 28)
        XCTAssertEqual(ListenMoreText.meaningSourceID(screen: "quranDuas", range: range), "quranDuas:20:25-28")
        XCTAssertNotEqual(
            ListenMoreText.meaningSourceID(screen: "quranDuas", range: range),
            ListenMoreText.meaningSourceID(screen: "prophets", range: range)
        )
    }

    // MARK: Glossary

    func testEveryGlossaryMeaningCanBeReadAndTheWordIsNotAdded() {
        for term in GlossaryTerm.allCases {
            let segments = ListenMoreText.glossarySegments(meaning: term.meaning)
            XCTAssertEqual(segments.count, 1, "No speech for \(term.rawValue)")
            XCTAssertEqual(segments.first?.text, NarrationText.speechString(term.meaning))
        }
        XCTAssertTrue(ListenMoreText.glossarySourceID("adhan").hasPrefix(ListenMoreText.glossarySourcePrefix))
        XCTAssertNotEqual(ListenMoreText.glossarySourceID("adhan"), ListenMoreText.glossarySourceID("wudu"))
    }

    // MARK: Day view

    func testDayNotesInScreenOrder() {
        let segments = ListenMoreText.daySegments(hasSchedule: true, hijriNote: "Placeholder Hijri note.")
        XCTAssertEqual(segments.map(\.id), [
            ListenMoreText.dayCommonPracticeID,
            ListenMoreText.dayDiscouragedID,
            ListenMoreText.dayIshaEndID,
            ListenMoreText.dayHijriID
        ])
        XCTAssertEqual(segments.map(\.text), [
            DayDefinitions.commonPracticeNote,
            DayDefinitions.discouragedNote,
            DayDefinitions.ishaEndNote,
            "Placeholder Hijri note."
        ])
    }

    func testDayNotesWithoutAScheduleSkipTheMoreTimesCard() {
        let segments = ListenMoreText.daySegments(hasSchedule: false, hijriNote: "Placeholder Hijri note.")
        XCTAssertEqual(segments.map(\.id), [ListenMoreText.dayIshaEndID, ListenMoreText.dayHijriID])
    }

    // MARK: Start here and the promise page

    func testStartHereReadsTheIntroThenTheTeacherNote() {
        let segments = ListenMoreText.startHereSegments(intro: "Placeholder intro.")
        XCTAssertEqual(segments.map(\.id), [ListenMoreText.startHereIntroID, ListenMoreText.startHereTeacherNoteID])
        XCTAssertEqual(segments.map(\.text), ["Placeholder intro.", StartHerePath.teacherNote])
    }

    func testMissionReadsTitleThenEachPromise() {
        let segments = ListenMoreText.missionSegments(
            title: "Placeholder title",
            promises: [
                (id: "one", title: "First", detail: "First placeholder detail."),
                (id: "two", title: "Second", detail: "Second placeholder detail.")
            ]
        )
        XCTAssertEqual(segments.map(\.id), [
            ListenMoreText.missionTitleID,
            ListenMoreText.missionPromiseTitleID("one"),
            ListenMoreText.missionPromiseDetailID("one"),
            ListenMoreText.missionPromiseTitleID("two"),
            ListenMoreText.missionPromiseDetailID("two")
        ])
        XCTAssertEqual(segments.map(\.kind), [.heading, .heading, .paragraph, .heading, .paragraph])
        XCTAssertEqual(segments.last?.text, "Second placeholder detail.")
    }

    func testSourcesDoNotCollide() {
        let sources = [
            ListenMoreText.daySource,
            ListenMoreText.startHereSource,
            ListenMoreText.missionSource,
            ListenMoreText.glossarySourceID("adhan"),
            ListenMoreText.tafsirSourceID(tafsirID: 1, sura: 1, ayah: 1),
            ListenMoreText.meaningSourceID(screen: "prophets", range: AyahRange(sura: 1, first: 1))
        ]
        XCTAssertEqual(Set(sources).count, sources.count)
    }
}
