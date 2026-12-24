import Foundation

/// How far someone is in a filmed lesson: what was said and washed at each step. Values only.
/// Nothing is ever asked for: a step can always be left, the counts only show what was done.
struct LessonRun: Equatable {
    /// For each step, how many times each line is said.
    private let lines: [[Int]]
    private let washes: [Int]
    private(set) var said: [[Int]]
    private(set) var washed: [Int]

    init(lesson: FilmedLesson, content: LessonContent) {
        self.init(lines: lesson.steps.map { content.lines(of: $0).map(\.times) }, washes: lesson.steps.map(\.washCount))
    }

    init(lines: [[Int]], washes: [Int]) {
        self.lines = lines
        self.washes = washes
        said = lines.map { $0.map { _ in 0 } }
        washed = washes.map { _ in 0 }
    }

    var stepCount: Int { lines.count }

    /// Says a line once. False when it was said often enough already.
    mutating func say(line: Int, step: Int) -> Bool {
        guard lines.indices.contains(step), lines[step].indices.contains(line), said[step][line] < lines[step][line] else {
            return false
        }
        said[step][line] += 1
        return true
    }

    /// Washes once. False when it was washed often enough already.
    mutating func wash(step: Int) -> Bool {
        guard washes.indices.contains(step), washed[step] < washes[step] else { return false }
        washed[step] += 1
        return true
    }

    func need(_ step: Int) -> Int {
        lines[step].reduce(0, +) + washes[step]
    }

    func done(_ step: Int) -> Int {
        said[step].reduce(0, +) + washed[step]
    }

    /// Everything at this step was said and washed. False for a step that asks for nothing.
    func isComplete(_ step: Int) -> Bool {
        need(step) > 0 && done(step) >= need(step)
    }

    /// Nothing is left to do here, so the way on lights up.
    func isReady(_ step: Int) -> Bool {
        done(step) >= need(step)
    }

    /// 0 to just under 1: the games at the end are the rest.
    func fraction(at current: Int) -> Double {
        let sum = lines.indices.reduce(0.0) { sum, step in
            let need = need(step)
            guard need > 0 else { return sum + (step < current ? 1 : 0) }
            return sum + Double(done(step)) / Double(need)
        }
        return sum / (Double(lines.count) + 0.6)
    }
}

/// Who the lesson follows. Remembered on this phone.
enum LessonPerson: String, CaseIterable, Identifiable {
    case male, female

    static let storageKey = "lessons.person"

    var id: String { rawValue }

    var title: String { self == .male ? "Man" : "Woman" }
    var spoken: String { self == .male ? "A man" : "A woman" }
}

/// The names of the bundled pictures and clips, and how they are framed.
struct LessonMedia: Equatable {
    let lesson: String
    let person: LessonPerson

    /// Width over height of the stills and the clips. They match, so one fades into the other.
    static let aspect: Double = 6.0 / 7.0

    private func name(_ part: String) -> String { "\(lesson)-\(person.rawValue)-\(part)" }
    private func number(_ still: Int) -> String { still < 10 ? "0\(still)" : String(still) }

    func still(_ number: Int) -> String { name("h" + self.number(number)) }
    func closeUp(_ number: Int) -> String { name("n" + self.number(number)) }
    func clip(_ clip: String) -> String { name(clip) }

    /// Which part of the picture shows in a wide frame, 0 the top to 1 the foot. It follows the
    /// person down to the ground, and the water down to the feet.
    func focus(_ still: Int) -> Double {
        if lesson == "wudu" {
            return still > 7 ? 0.78 : 0.38
        }
        if still == 3 { return 0.6 }
        return still < 6 ? 0.32 : 1
    }

    /// The part that shows in a square tile.
    static let tileFocus = 0.62
}
