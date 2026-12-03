import Foundation

/// One piece of text the voice reads in one go: a heading or a paragraph.
struct NarrationSegment: Equatable, Identifiable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case heading
        case paragraph
    }

    /// Also the scroll and highlight id of the matching text on screen, where there is one.
    let id: String
    /// The string handed to the voice. The text on screen is never built from this.
    let text: String
    let kind: Kind

    init(id: String, text: String, kind: Kind = .paragraph) {
        self.id = id
        self.text = text
        self.kind = kind
    }
}

/// Builds what the voice reads from what the screens show. Pure functions.
/// Nothing is reworded or respelled, and nothing is stored: the segments are built when Listen is
/// tapped and dropped when narration stops.
/// Two things are left out of the speech string only (the screen keeps them):
/// 1. Any scalar from an Arabic script block (for example a one-glyph honorific), because the app
///    never gives Arabic to a computer voice (docs/LEARN_LISTEN_PLAN.md section 6).
/// 2. Superscript runs in hadith text (footnote numbers).
/// No pronunciation map is applied (round D1 task, point 6: skipped, see the worker report).
enum NarrationText {
    /// `text` without Arabic script scalars. Everything else is kept as it is.
    static func speechString(_ text: String) -> String {
        guard ListenMeaningText.containsArabicScript(text) else { return text }
        var view = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let isArabic = ListenMeaningText.arabicScriptRanges.contains { $0.contains(scalar.value) }
            if !isArabic {
                view.append(scalar)
            }
        }
        return String(view)
    }

    /// True when the speech string has at least one letter or digit to read.
    static func isSpeakable(_ text: String) -> Bool {
        ListenMeaningText.isSpeakable(speechString(text))
    }

    // MARK: - Stories

    static let storyTitleID = "storyNarration-title"

    static func storyHeadingID(section: Int) -> String {
        "storyNarration-heading-\(section)"
    }

    static func storyParagraphID(section: Int, paragraph: Int) -> String {
        "storyNarration-paragraph-\(section)-\(paragraph)"
    }

    static func storySourceID(collection: String, story: String) -> String {
        "story:\(collection)/\(story)"
    }

    /// The title, then each section's heading and paragraphs in order. References are not read.
    static func storySegments(_ story: Story) -> [NarrationSegment] {
        var result: [NarrationSegment] = []
        if isSpeakable(story.title) {
            result.append(NarrationSegment(id: storyTitleID, text: speechString(story.title), kind: .heading))
        }
        for (sectionIndex, section) in story.sections.enumerated() {
            if let heading = section.heading, isSpeakable(heading) {
                result.append(NarrationSegment(
                    id: storyHeadingID(section: sectionIndex),
                    text: speechString(heading),
                    kind: .heading
                ))
            }
            for (paragraphIndex, paragraph) in section.paragraphs.enumerated() where isSpeakable(paragraph.text) {
                result.append(NarrationSegment(
                    id: storyParagraphID(section: sectionIndex, paragraph: paragraphIndex),
                    text: speechString(paragraph.text),
                    kind: .paragraph
                ))
            }
        }
        return result
    }

    // MARK: - Hadith and Hisn al-Muslim

    static func hadithSourceID(collection: String, number: String?, urn: Int?) -> String {
        "hadith:\(collection)/\(number ?? "-")/\(urn.map { String($0) } ?? "-")"
    }

    /// The roles the voice may read. Hisn al-Muslim marks its parts, so only `translation` is read
    /// (never the transliteration, the reference line or the instructions). The other collections
    /// send the English translation as plain paragraphs (`body`).
    static func spokenRoles(isHisn: Bool) -> [HadithBlockRole] {
        isHisn ? [.translation] : [.body, .translation]
    }

    /// The English translation paragraphs of one hadith, from the same parser the screen uses.
    /// `englishHTML` must be the `en` side's body: never pass the Arabic side or a grade line.
    static func hadithSegments(englishHTML: String?, isHisn: Bool) -> [NarrationSegment] {
        guard let englishHTML, !englishHTML.isEmpty else { return [] }
        let roles = spokenRoles(isHisn: isHisn)
        var result: [NarrationSegment] = []
        for (index, paragraph) in HadithMarkup.paragraphs(englishHTML).enumerated() where roles.contains(paragraph.role) {
            let spoken = speechString(paragraph.runs.filter { !$0.superscript }.map(\.text).joined())
            guard ListenMeaningText.isSpeakable(spoken) else { continue }
            result.append(NarrationSegment(id: "hadithNarration-\(index)", text: spoken, kind: .paragraph))
        }
        return result
    }
}
