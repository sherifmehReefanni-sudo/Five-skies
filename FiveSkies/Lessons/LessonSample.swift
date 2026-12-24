#if DEBUG
import Foundation

/// Made-up lessons for UI tests (`-FSSampleLessons`). Not compiled into Release builds. Neutral
/// placeholder words: no Arabic and no religious text. The pictures are the real ones.
enum LessonSample {
    static let argument = "-FSSampleLessons"

    static let launched: LessonContent? = ProcessInfo.processInfo.arguments.contains(argument) ? content : nil

    static let content = LessonContent(
        version: LessonContent.supportedVersion,
        updated: "2026-01-01",
        reviewed: false,
        teacherNote: "A closing note.",
        words: ["one", "two", "three"].map { name in
            LessonWord(
                id: name, arabic: "Word \(name)", transliteration: "Sound \(name)", translation: "Meaning \(name)",
                times: name == "two" ? 3 : nil, source: "Source \(name)")
        },
        lessons: [
            FilmedLesson(
                id: LessonKind.wudu.rawValue,
                steps: [
                    step("First step", still: 0, words: ["one"], scholars: "A note."),
                    step("Second step", still: 1, clip: "c01", wash: 3),
                    step("Last step", still: 8, clip: "c08", wash: 1)
                ],
                order: LessonOrder(ask: "Put them in order", stills: [1, 4, 5]),
                match: [],
                endTitle: "The end", endLine: "A closing line."),
            FilmedLesson(
                id: LessonKind.prayer.rawValue,
                steps: [
                    step("First step", still: 0, scholars: "A note.", women: "Another note."),
                    step("Second step", still: 2, clip: "c02", quran: LessonPassage(sura: 112, first: 1, last: 2), words: ["one"]),
                    step("Last step", still: 6, clip: "c05", words: ["one", "two"])
                ],
                order: LessonOrder(ask: "Put them in order", stills: [2, 3, 6, 7]),
                match: [
                    LessonMatch(still: 3, right: "two", wrong: ["one", "three"]),
                    LessonMatch(still: 6, right: "one", wrong: ["three", "two"])
                ],
                endTitle: "The end", endLine: "A closing line.")
        ]
    )

    private static func step(
        _ title: String, still: Int, clip: String? = nil, quran: LessonPassage? = nil, words: [String]? = nil,
        wash: Int? = nil, scholars: String? = nil, women: String? = nil
    ) -> LessonStep {
        LessonStep(
            title: title, subtitle: "A subtitle", still: still, clip: clip, points: ["Do this.", "Then do that."],
            quran: quran, words: words, wash: wash, tapLabel: wash == nil ? nil : "Tap here",
            goodToKnow: ["Something to know."], scholars: scholars, women: women, sources: "A source")
    }
}
#endif
