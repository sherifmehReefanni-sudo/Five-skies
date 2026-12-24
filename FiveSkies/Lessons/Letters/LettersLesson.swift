import Foundation

/// What happens in the letters lesson, without any drawing: light is poured into the shape from
/// right to left, then dots make it ba, ta and tha.
struct LettersLesson: Equatable {
    enum Step: Equatable {
        /// Slide along the shape.
        case pour
        /// The whole shape is lit.
        case shape
        /// Place the dots of a letter.
        case dots(LessonLetter)
        /// The letter is made and has its name.
        case named(LessonLetter)
        /// All three side by side.
        case review
    }

    /// How far ahead of the light a finger may be and still pull it along, as a share of the line.
    static let lead: CGFloat = 0.14
    /// Close enough to the left end to call it full.
    static let full: CGFloat = 0.95

    private(set) var step: Step = .pour
    /// How much of the shape holds light, 0 to 1, from the right end.
    private(set) var poured: CGFloat = 0
    /// Dots placed on the letter being made.
    private(set) var placed = 0

    /// The finger moved. Points are in letter units; `reach` is how far from the line still counts.
    /// The way between two touches is walked in small steps, so a fast slide pours too.
    mutating func pour(from last: CGPoint?, to point: CGPoint, reach: CGFloat) {
        guard step == .pour else { return }
        let start = last ?? point
        let steps = max(1, Int((LetterSpine.gap(start, point) / 24).rounded(.up)))
        for index in 1...steps {
            let here = LetterSpine.mix(start, point, CGFloat(index) / CGFloat(steps))
            let near = LetterSpine.nearest(to: here, upTo: poured + Self.lead)
            if near.distance <= reach {
                fill(to: near.fraction)
            }
        }
    }

    /// The same without sliding, for VoiceOver and Switch Control: a quarter of the shape at a time.
    mutating func pourAQuarter() {
        guard step == .pour else { return }
        fill(to: poured + 0.25)
    }

    private mutating func fill(to fraction: CGFloat) {
        guard step == .pour else { return }
        poured = min(max(poured, fraction), 1)
        if poured >= Self.full {
            poured = 1
            step = .shape
        }
    }

    /// A dot was put above or below the shape. False when it belongs on the other side.
    @discardableResult
    mutating func placeDot(below: Bool) -> Bool {
        guard case .dots(let letter) = step else { return false }
        guard below == letter.isBelow else { return false }
        placed += 1
        if placed >= letter.dotCount {
            step = .named(letter)
        }
        return true
    }

    /// The button: on to the next letter, and after the last one to all three together.
    mutating func next() {
        switch step {
        case .pour, .dots, .review:
            return
        case .shape:
            step = .dots(.ba)
            placed = 0
        case .named(let letter):
            if let following = LessonLetter(rawValue: letter.rawValue + 1) {
                step = .dots(following)
                placed = 0
            } else {
                step = .review
            }
        }
    }

    /// The letter on the stage, once there is one.
    var letter: LessonLetter? {
        switch step {
        case .dots(let letter), .named(let letter): return letter
        case .pour, .shape, .review: return nil
        }
    }

    /// 0 to 1 for the bar at the top. The shape is two fifths, each letter one fifth.
    var progress: Double {
        switch step {
        case .pour: return Double(poured) * 0.4
        case .shape: return 0.4
        case .dots(let letter):
            return 0.4 + 0.2 * (Double(letter.rawValue) + Double(placed) / Double(letter.dotCount) * 0.5)
        case .named(let letter): return 0.4 + 0.2 * Double(letter.rawValue + 1)
        case .review: return 1
        }
    }
}

/// The words of the letters lesson. Nothing here says how a letter sounds: that needs a reviewed source.
enum LettersLessonText {
    static func title(_ lesson: LettersLesson, missed: Bool) -> String {
        if missed { return "Try the other side" }
        switch lesson.step {
        case .pour: return "Pour light into this shape"
        case .shape: return "One shape, three letters"
        case .dots(.ba): return "Give it one dot below"
        case .dots(.ta): return "Now two dots above"
        case .dots(.tha): return "Three dots above"
        case .named(let letter): return letter.name
        case .review: return "You can read three letters"
        }
    }

    static func detail(_ lesson: LettersLesson, missed: Bool) -> String {
        switch lesson.step {
        case .pour:
            return lesson.poured > 0
                ? "Keep sliding left, all the way to the end."
                : "Start at the bright end on the right and slide left, the way Arabic is written."
        case .shape: return "Only the dots tell them apart."
        case .dots(let letter):
            if missed {
                return letter.isBelow
                    ? "Dots above make a different letter. This one goes below."
                    : "A dot below makes ba. These go above."
            }
            switch letter {
            case .ba: return "Tap under the letter."
            case .ta: return "Same shape, new letter. Tap above it."
            case .tha: return "One more, and it changes again."
            }
        case .named(let letter): return letter.dotsInWords + "."
        case .review: return "Ba, ta and tha: one shape, and the dots do the rest."
        }
    }

    static func button(_ lesson: LettersLesson) -> String? {
        switch lesson.step {
        case .pour, .dots: return nil
        case .shape, .named: return "Next"
        case .review: return "Finish"
        }
    }
}
