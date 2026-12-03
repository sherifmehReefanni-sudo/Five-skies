import SwiftUI

/// What the voice reads on the screens outside stories and hadith: tafsir, the meaning of a
/// passage, the glossary, the Day view notes, the Start here path and the promise page.
/// Pure functions. Every string comes from what the screen already shows; nothing is typed,
/// reworded or stored. Arabic-script glyphs are left out of the speech string only
/// (`NarrationText.speechString`).
enum ListenMoreText {
    /// One piece of on-screen English text, with the id its highlight uses.
    struct Piece: Equatable {
        let id: String
        let text: String
        let kind: NarrationSegment.Kind

        init(id: String, text: String, kind: NarrationSegment.Kind = .paragraph) {
            self.id = id
            self.text = text
            self.kind = kind
        }
    }

    /// The pieces the voice may read, in order. A piece with nothing to read is left out.
    static func segments(_ pieces: [Piece]) -> [NarrationSegment] {
        var result: [NarrationSegment] = []
        for piece in pieces {
            let spoken = NarrationText.speechString(piece.text)
            guard ListenMeaningText.isSpeakable(spoken) else { continue }
            result.append(NarrationSegment(id: piece.id, text: spoken, kind: piece.kind))
        }
        return result
    }

    // MARK: - Tafsir

    static func tafsirSourceID(tafsirID: Int, sura: Int, ayah: Int) -> String {
        "tafsir:\(tafsirID)/\(sura):\(ayah)"
    }

    /// The id of paragraph `index` of the commentary, as `TafsirPlainText.paragraphs` numbers them.
    static func tafsirParagraphID(_ index: Int) -> String {
        "tafsirNarration-\(index)"
    }

    /// The paragraphs the sheet shows, from the same function the sheet uses, one segment each.
    static func tafsirSegments(text: String) -> [NarrationSegment] {
        let paragraphs = TafsirPlainText.paragraphs(text)
        return segments(paragraphs.enumerated().map { index, paragraph in
            Piece(id: tafsirParagraphID(index), text: paragraph)
        })
    }

    // MARK: - The meaning of a passage

    static func meaningSourceID(screen: String, range: AyahRange) -> String {
        "\(screen):\(range.reference)"
    }

    static func meaningSegmentID(_ ref: AyahRef) -> String {
        "meaningNarration-\(ref.sura)-\(ref.aya)"
    }

    /// The chosen translation's text for each ayah of `range`, in order, one segment per ayah,
    /// with footnote markers removed by the reader's own function.
    /// Empty (so the button hides) when the meaning is switched off, when the translation is
    /// not English, or when any ayah of the passage has no text on the device.
    static func meaningSegments(
        range: AyahRange,
        showsTranslation: Bool,
        isEnglish: Bool,
        text: (AyahRef) -> String?
    ) -> [NarrationSegment] {
        guard showsTranslation, isEnglish else { return [] }
        var pieces: [Piece] = []
        for ref in range.refs {
            guard let stored = text(ref), !stored.isEmpty else { return [] }
            pieces.append(Piece(id: meaningSegmentID(ref), text: TranslationText.removingFootnotes(stored)))
        }
        return segments(pieces)
    }

    // MARK: - Glossary

    static let glossarySourcePrefix = "glossary:"

    static func glossarySourceID(_ term: String) -> String {
        glossarySourcePrefix + term
    }

    /// Only the plain meaning is read, never the word itself.
    static func glossarySegments(meaning: String) -> [NarrationSegment] {
        segments([Piece(id: "glossaryNarration-meaning", text: meaning)])
    }

    // MARK: - Day view

    static let daySource = "day:notes"
    static let dayCommonPracticeID = "dayNarration-commonPractice"
    static let dayDiscouragedID = "dayNarration-discouraged"
    static let dayIshaEndID = "dayNarration-ishaEnd"
    static let dayHijriID = "dayNarration-hijri"

    /// The notes on the Day view, in the order they are shown. The first two sit on the
    /// "More times" card, which is there only when the day has a schedule.
    static func daySegments(hasSchedule: Bool, hijriNote: String) -> [NarrationSegment] {
        var pieces: [Piece] = []
        if hasSchedule {
            pieces.append(Piece(id: dayCommonPracticeID, text: DayDefinitions.commonPracticeNote))
            pieces.append(Piece(id: dayDiscouragedID, text: DayDefinitions.discouragedNote))
        }
        pieces.append(Piece(id: dayIshaEndID, text: DayDefinitions.ishaEndNote))
        pieces.append(Piece(id: dayHijriID, text: hijriNote))
        return segments(pieces)
    }

    // MARK: - Start here

    static let startHereSource = "startHere:notes"
    static let startHereIntroID = "startHereNarration-intro"
    static let startHereTeacherNoteID = "startHereNarration-teacherNote"

    static func startHereSegments(intro: String) -> [NarrationSegment] {
        segments([
            Piece(id: startHereIntroID, text: intro),
            Piece(id: startHereTeacherNoteID, text: StartHerePath.teacherNote)
        ])
    }

    // MARK: - Our promise

    static let missionSource = "mission:promises"
    static let missionTitleID = "missionNarration-title"

    static func missionPromiseTitleID(_ promise: String) -> String {
        "missionNarration-\(promise)-title"
    }

    static func missionPromiseDetailID(_ promise: String) -> String {
        "missionNarration-\(promise)-detail"
    }

    /// The screen title, then each promise's title and detail.
    static func missionSegments(
        title: String,
        promises: [(id: String, title: String, detail: String)]
    ) -> [NarrationSegment] {
        var pieces = [Piece(id: missionTitleID, text: title, kind: .heading)]
        for promise in promises {
            pieces.append(Piece(id: missionPromiseTitleID(promise.id), text: promise.title, kind: .heading))
            pieces.append(Piece(id: missionPromiseDetailID(promise.id), text: promise.detail))
        }
        return segments(pieces)
    }
}

/// The shared Listen button with a screen's own identifier (`listen-<screen>`) around it.
/// Shows nothing when there is nothing the voice may read.
struct ListenMoreButton: View {
    let title: String
    let identifier: String
    let source: String
    let segments: [NarrationSegment]
    var stopsOnDisappear = true

    init(
        title: String,
        identifier: String,
        source: String,
        segments: [NarrationSegment],
        stopsOnDisappear: Bool = true
    ) {
        self.title = title
        self.identifier = identifier
        self.source = source
        self.segments = segments
        self.stopsOnDisappear = stopsOnDisappear
    }

    var body: some View {
        if !segments.isEmpty {
            NarrationListenControl(
                title: title,
                source: source,
                segments: segments,
                inlineControls: true,
                stopsOnDisappear: stopsOnDisappear
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
        }
    }
}
