import XCTest
@testable import FiveSkies

final class QuranLevelMeterTests: XCTestCase {
    func testLevelStaysBetweenLowAndFull() {
        for bar in 0..<QuranLevelMeter.barCount {
            for step in 0..<40 {
                let level = QuranLevelMeter.level(bar: bar, time: Double(step) * 0.05)
                XCTAssertGreaterThanOrEqual(level, 0.35 - 0.0001)
                XCTAssertLessThanOrEqual(level, 1.0001)
            }
        }
    }

    func testFirstBarIsLowAtWholeSecondsAndFullHalfWay() {
        XCTAssertEqual(QuranLevelMeter.level(bar: 0, time: 0), 0.35, accuracy: 0.0001)
        XCTAssertEqual(QuranLevelMeter.level(bar: 0, time: 3), 0.35, accuracy: 0.0001)
        XCTAssertEqual(QuranLevelMeter.level(bar: 0, time: 0.5), 1, accuracy: 0.0001)
    }

    func testEachBarFollowsTheOneBeforeIt() {
        let first = QuranLevelMeter.level(bar: 0, time: 0.2)
        let second = QuranLevelMeter.level(bar: 1, time: 0.35)
        XCTAssertEqual(first, second, accuracy: 0.0001)
    }
}
