import XCTest
@testable import FiveSkies

/// The letters lesson: pouring light from right to left, and dots on the right side.
final class LettersLessonTests: XCTestCase {
    private let reach: CGFloat = 124

    /// The whole way, as a steady finger gives it.
    private let wholeWay: [CGFloat] = (0...20).map { CGFloat($0) / 20 }

    /// Slides through these places of the line and gives the lesson afterwards.
    private func slide(_ fractions: [CGFloat], in lesson: LettersLesson = LettersLesson()) -> LettersLesson {
        var lesson = lesson
        var last: CGPoint?
        for fraction in fractions {
            let point = LetterSpine.point(at: fraction)
            lesson.pour(from: last, to: point, reach: reach)
            last = point
        }
        return lesson
    }

    // MARK: - The shape

    func testTheOutlineIsClosedAndInsideItsBox() throws {
        let last = try XCTUnwrap(LetterOutline.curves.last)
        XCTAssertEqual(last[2], LetterOutline.start.x)
        XCTAssertEqual(last[3], LetterOutline.start.y)
        for curve in LetterOutline.curves {
            XCTAssertEqual(curve.count, 4)
            XCTAssertTrue((LetterOutline.left - 1...LetterOutline.right + 1).contains(curve[2]))
            XCTAssertTrue((LetterOutline.top...LetterOutline.bottom).contains(curve[3]))
        }
    }

    func testTheLineRunsFromRightToLeft() {
        XCTAssertGreaterThan(LetterSpine.point(at: 0).x, 780)
        XCTAssertLessThan(LetterSpine.point(at: 1).x, 200)
        XCTAssertEqual(LetterSpine.point(at: -1), LetterSpine.points.first)
        XCTAssertEqual(LetterSpine.point(at: 2), LetterSpine.points.last)
    }

    func testNearestFindsAPlaceAgainAndStaysInsideTheLimit() {
        for fraction in stride(from: CGFloat(0.05), through: 0.95, by: 0.05) {
            let near = LetterSpine.nearest(to: LetterSpine.point(at: fraction), upTo: 1)
            XCTAssertEqual(near.fraction, fraction, accuracy: 0.001)
            XCTAssertEqual(near.distance, 0, accuracy: 0.01)
        }
        let limited = LetterSpine.nearest(to: LetterSpine.point(at: 0.8), upTo: 0.3)
        XCTAssertLessThanOrEqual(limited.fraction, 0.3001)
        XCTAssertGreaterThan(limited.distance, 300)
    }

    // MARK: - The letters

    func testDotsTellTheLettersApart() {
        XCTAssertEqual(LessonLetter.allCases.map(\.name), ["Ba", "Ta", "Tha"])
        XCTAssertEqual(LessonLetter.allCases.map(\.dotCount), [1, 2, 3])
        XCTAssertEqual(LessonLetter.allCases.map(\.isBelow), [true, false, false])
        for letter in LessonLetter.allCases {
            for dot in letter.dots {
                XCTAssertEqual(dot.y > LetterOutline.base, letter.isBelow, "\(letter)")
                XCTAssertGreaterThanOrEqual(dot.y - LetterDot.reach, LetterOutline.top)
                XCTAssertLessThanOrEqual(dot.y + LetterDot.reach, LetterOutline.bottom)
            }
            for (index, dot) in letter.dots.enumerated() {
                for other in letter.dots.dropFirst(index + 1) {
                    XCTAssertGreaterThan(LetterSpine.gap(dot, other), 110, "Dots stay apart")
                }
            }
        }
    }

    // MARK: - Pouring

    func testASlowSlideFillsTheShapeAndProgressOnlyGrows() {
        var lesson = LettersLesson()
        var last: CGPoint?
        var seen = lesson.progress
        for part in 0...40 {
            let point = LetterSpine.point(at: CGFloat(part) / 40)
            lesson.pour(from: last, to: point, reach: reach)
            last = point
            XCTAssertGreaterThanOrEqual(lesson.progress, seen)
            seen = lesson.progress
        }
        XCTAssertEqual(lesson.step, .shape)
        XCTAssertEqual(lesson.poured, 1)
        XCTAssertEqual(lesson.progress, 0.4, accuracy: 0.0001)
    }

    func testAFastSlideWithFewTouchesStillPours() {
        XCTAssertEqual(slide([0.05, 0.25, 0.55, 0.8, 1]).step, .shape)
    }

    func testAnUnsteadyFingerIsForgiven() {
        var lesson = LettersLesson()
        var last: CGPoint?
        for part in 0...40 {
            let place = LetterSpine.point(at: CGFloat(part) / 40)
            let point = CGPoint(x: place.x, y: place.y + (part % 2 == 0 ? 80 : -80))
            lesson.pour(from: last, to: point, reach: reach)
            last = point
        }
        XCTAssertEqual(lesson.step, .shape)
    }

    func testTheLeftEndDoesNotStartIt() {
        XCTAssertEqual(slide([1, 0.9, 0.8]).poured, 0)
    }

    func testItWaitsWhereTheLightEndsAndGoesOnFromThere() {
        let half = slide([0.02, 0.2, 0.4])
        XCTAssertEqual(half.step, .pour)
        XCTAssertGreaterThan(half.poured, 0.39)
        XCTAssertLessThan(half.poured, 0.6)
        XCTAssertEqual(slide([0.1], in: half).poured, half.poured, "Light never flows back")
        XCTAssertEqual(slide([0.45, 0.7, 1], in: half).step, .shape)
    }

    func testVoiceOverFillsItInFourActions() {
        var lesson = LettersLesson()
        for _ in 0..<3 { lesson.pourAQuarter() }
        XCTAssertEqual(lesson.step, .pour)
        lesson.pourAQuarter()
        XCTAssertEqual(lesson.step, .shape)
        lesson.pourAQuarter()
        XCTAssertEqual(lesson.step, .shape)
    }

    // MARK: - Dots

    func testTheWholeLesson() {
        var lesson = slide(wholeWay)
        var seen = lesson.progress
        for letter in LessonLetter.allCases {
            lesson.next()
            XCTAssertEqual(lesson.step, .dots(letter))
            XCTAssertEqual(lesson.placed, 0)
            XCTAssertFalse(lesson.placeDot(below: !letter.isBelow), "The other side is another letter")
            XCTAssertEqual(lesson.placed, 0)
            for _ in 0..<letter.dotCount {
                XCTAssertEqual(lesson.step, .dots(letter))
                XCTAssertTrue(lesson.placeDot(below: letter.isBelow))
            }
            XCTAssertEqual(lesson.step, .named(letter))
            XCTAssertFalse(lesson.placeDot(below: letter.isBelow), "No dot too many")
            XCTAssertGreaterThan(lesson.progress, seen)
            seen = lesson.progress
        }
        lesson.next()
        XCTAssertEqual(lesson.step, .review)
        XCTAssertEqual(lesson.progress, 1)
        lesson.next()
        XCTAssertEqual(lesson.step, .review)
    }

    func testNextDoesNothingBeforeTheShapeIsFull() {
        var lesson = slide([0, 0.2])
        lesson.next()
        XCTAssertEqual(lesson.step, .pour)
        XCTAssertNil(LettersLessonText.button(lesson))
        XCTAssertNil(lesson.letter)
    }

    // MARK: - On the screen

    func testTheLetterFitsCommonAndSmallStages() {
        for size in [CGSize(width: 354, height: 500), CGSize(width: 339, height: 330), CGSize(width: 339, height: 180)] {
            let map = LetterMap(size: size)
            let high = map.place(CGPoint(x: LetterOutline.left, y: LetterOutline.top))
            let low = map.place(CGPoint(x: LetterOutline.right, y: LetterOutline.bottom))
            XCTAssertGreaterThanOrEqual(high.x, 27.9)
            XCTAssertGreaterThanOrEqual(high.y, 0)
            XCTAssertLessThanOrEqual(low.x, size.width - 27.9)
            XCTAssertLessThanOrEqual(low.y, size.height)
            let back = map.unit(map.place(CGPoint(x: 300, y: -100)))
            XCTAssertEqual(back.x, 300, accuracy: 0.01)
            XCTAssertEqual(back.y, -100, accuracy: 0.01)
        }
        XCTAssertGreaterThan(LetterMap(size: .zero).scale, 0)
    }

    func testTheWordsAreThereForEveryStep() {
        var lesson = slide(wholeWay)
        lesson.next()
        XCTAssertEqual(LettersLessonText.title(lesson, missed: true), "Try the other side")
        XCTAssertNotEqual(LettersLessonText.detail(lesson, missed: true), LettersLessonText.detail(lesson, missed: false))
        lesson.placeDot(below: true)
        XCTAssertEqual(LettersLessonText.title(lesson, missed: false), "Ba")
        XCTAssertEqual(LettersLessonText.detail(lesson, missed: false), "One dot below.")
        XCTAssertEqual(LettersLessonText.button(lesson), "Next")
    }
}
