import Foundation

/// The words of the filmed lessons (wudu and prayer). They come with the stories document, under its
/// optional key `lessons`, and live only on the relay and in the device copy: none are in the repo.
/// Quran lines are references; their text is the app's own.
struct LessonContent: Codable, Equatable, Sendable {
    static let supportedVersion = 1

    let version: Int
    /// "YYYY-MM-DD", as sent.
    let updated: String
    /// False until a scholar has read the text. Missing counts as false.
    let reviewed: Bool
    /// Added after a note about something scholars differ on.
    let teacherNote: String?
    let words: [LessonWord]
    let lessons: [FilmedLesson]

    init(version: Int, updated: String, reviewed: Bool, teacherNote: String?, words: [LessonWord], lessons: [FilmedLesson]) {
        self.version = version
        self.updated = updated
        self.reviewed = reviewed
        self.teacherNote = teacherNote
        self.words = words
        self.lessons = lessons
    }

    private enum CodingKeys: String, CodingKey {
        case version, updated, reviewed, teacherNote, words, lessons
    }

    /// Throws `StoriesDecodeError.unsupportedVersion` for any version but 1.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        guard version == Self.supportedVersion else {
            throw StoriesDecodeError.unsupportedVersion(version)
        }
        updated = try container.decodeIfPresent(String.self, forKey: .updated) ?? ""
        reviewed = try container.decodeIfPresent(Bool.self, forKey: .reviewed) ?? false
        teacherNote = try container.decodeIfPresent(String.self, forKey: .teacherNote)
        words = try container.decodeIfPresent([LessonWord].self, forKey: .words) ?? []
        lessons = try container.decodeIfPresent([FilmedLesson].self, forKey: .lessons) ?? []
    }

    /// A lesson with something in it, or nil.
    func lesson(_ id: String) -> FilmedLesson? {
        lessons.first { $0.id == id && !$0.steps.isEmpty }
    }

    func word(_ id: String) -> LessonWord? {
        words.first { $0.id == id }
    }

    /// Everything that is said at a step, in order: the ayahs first, then the words.
    func lines(of step: LessonStep) -> [LessonLine] {
        (step.passage?.refs ?? []).map(LessonLine.ayah) + (step.words ?? []).compactMap(word).map(LessonLine.word)
    }

    /// The matching rounds whose words are all here.
    func rounds(of lesson: FilmedLesson) -> [LessonRound] {
        lesson.match.enumerated().compactMap { index, match in
            LessonRound(match: match, index: index, words: self)
        }
    }
}

/// One thing that is said, with where it comes from.
struct LessonWord: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let arabic: String
    let transliteration: String
    let translation: String
    /// How many times it is said. Missing is once.
    let times: Int?
    let source: String

    var count: Int { max(1, times ?? 1) }
}

/// Ayahs said in a lesson, as a reference only.
struct LessonPassage: Codable, Equatable, Sendable {
    let sura: Int
    let first: Int
    let last: Int
}

struct LessonStep: Codable, Equatable, Sendable {
    let title: String
    let subtitle: String
    /// The number of the picture the step ends on.
    let still: Int
    /// The filmed movement, such as "c01". Missing when nothing moves.
    let clip: String?
    let points: [String]
    let quran: LessonPassage?
    /// Ids into `LessonContent.words`.
    let words: [String]?
    /// How many times to wash. Missing when there is nothing to wash.
    let wash: Int?
    let tapLabel: String?
    let goodToKnow: [String]?
    let scholars: String?
    /// Shown when the lesson follows a woman.
    let women: String?
    let sources: String

    /// The passage when it can be one: a real surah number, first not after last.
    var passage: AyahRange? {
        guard let quran, StoryRef.suraRange.contains(quran.sura), quran.first >= 1, quran.first <= quran.last else { return nil }
        return AyahRange(sura: quran.sura, first: quran.first, last: quran.last)
    }

    var washCount: Int { max(0, wash ?? 0) }
}

struct FilmedLesson: Codable, Equatable, Identifiable, Sendable {
    /// Also the name of its pictures and clips.
    let id: String
    let steps: [LessonStep]
    let order: LessonOrder?
    let match: [LessonMatch]
    let endTitle: String
    let endLine: String
}

/// The first game: put these pictures in order.
struct LessonOrder: Codable, Equatable, Sendable {
    let ask: String
    let stills: [Int]
}

/// The second game: which words belong to this picture.
struct LessonMatch: Codable, Equatable, Sendable {
    let still: Int
    let right: String
    let wrong: [String]
}

/// One line on a "What to say" list.
enum LessonLine: Equatable {
    case ayah(AyahRef)
    case word(LessonWord)

    var times: Int {
        switch self {
        case .ayah: return 1
        case .word(let word): return word.count
        }
    }
}

/// One round of the matching game, ready to show. The right answer moves with the round.
struct LessonRound: Equatable {
    let still: Int
    let right: LessonWord
    let choices: [LessonWord]

    init?(match: LessonMatch, index: Int, words: LessonContent) {
        guard let right = words.word(match.right) else { return nil }
        let wrong = match.wrong.compactMap(words.word)
        guard !wrong.isEmpty, wrong.count == match.wrong.count else { return nil }
        still = match.still
        self.right = right
        var choices = wrong
        choices.insert(right, at: 1)
        if index % 2 == 1 {
            choices.insert(choices.removeLast(), at: 0)
        }
        self.choices = choices
    }
}

extension LessonOrder {
    /// The pictures as they lie on the table: mixed, but the same every time. Each keeps its place
    /// in the right order as `place`.
    var mixed: [(still: Int, place: Int)] {
        let count = stills.count
        return stills.enumerated()
            .map { (still: $0.element, place: $0.offset) }
            .sorted { left, right in
                let a = (left.place * 3 + 2) % count, b = (right.place * 3 + 2) % count
                return a == b ? left.place < right.place : a < b
            }
    }
}

// MARK: - Who may see it

/// What stands behind a filmed lesson's lamp. The rule is the one the stories have (`StoriesGate`).
enum LessonAvailability: Equatable {
    case ready(FilmedLesson, LessonContent)
    /// Nothing on this phone yet: the lamp is there and says so.
    case missing
    /// Known to be an unreviewed draft, and drafts are off: no lamp.
    case hidden

    static func of(_ id: String, content: LessonContent?, showDrafts: Bool, relayReviewed: Bool?) -> LessonAvailability {
        if let content, let lesson = content.lesson(id) {
            return StoriesGate.isVisible(showDrafts: showDrafts, reviewed: content.reviewed) ? .ready(lesson, content) : .hidden
        }
        return !showDrafts && relayReviewed == false ? .hidden : .missing
    }
}
