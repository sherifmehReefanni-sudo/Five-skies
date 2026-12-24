import XCTest
@testable import FiveSkies

/// The living background's numbers: springs, framings and the rule about Quran text.
final class WorldTests: XCTestCase {
    private func stage(_ phase: Prayer = .maghrib, day: Bool = false) -> WorldStage {
        WorldStage(width: 393, height: 852, topInset: 59, bottomInset: 83, phase: phase, isDayGround: day)
    }

    func testAMoveStartsWhereItIsAndEndsAtItsGoal() {
        var from = WorldNumbers(), goal = WorldNumbers()
        from[0] = 10
        goal[0] = 300
        goal[WorldNumbers.Slot.sunBand] = 3
        var move = WorldMove(resting: from)
        move.send(to: goal, at: 5, animated: true)
        XCTAssertEqual(move.numbers(at: 5)[0], 10, accuracy: 0.01)
        XCTAssertEqual(move.numbers(at: 5)[WorldNumbers.Slot.sunBand], 3, "The sun's horizon is a number to switch, not to slide")
        XCTAssertTrue(move.isMoving(at: 5.5))
        XCTAssertEqual(move.numbers(at: 5 + WorldSpring.settleTime), goal)
        XCTAssertFalse(move.isMoving(at: 8))
    }

    func testAnInterruptedMoveKeepsItsPlaceAndSpeed() {
        var goal = WorldNumbers(), other = WorldNumbers()
        goal[0] = 300
        other[0] = -50
        var move = WorldMove(resting: WorldNumbers())
        move.send(to: goal, at: 0, animated: true)
        let place = move.numbers(at: 0.2)[0]
        let speed = (move.numbers(at: 0.201)[0] - place) * 1000
        move.send(to: other, at: 0.2, animated: true)
        XCTAssertEqual(move.numbers(at: 0.2)[0], place, accuracy: 0.05)
        XCTAssertEqual((move.numbers(at: 0.201)[0] - place) * 1000, speed, accuracy: 60)
    }

    func testWithMotionOffTheCameraIsThereAtOnce() {
        var goal = WorldNumbers()
        goal[0] = 300
        var move = WorldMove(resting: WorldNumbers())
        move.send(to: goal, at: 3, animated: false)
        XCTAssertEqual(move.numbers(at: 3), goal)
        XCTAssertFalse(move.isMoving(at: 3))
    }

    func testNoStarsBehindQuranText() {
        for phase in Prayer.allCases {
            for day in [true, false] {
                let shot = WorldShot.page(stage(phase, day: day), sunY: 228, radius: 100, groundTop: 356)
                XCTAssertEqual(shot.numbers[WorldNumbers.bandStars(5)], 0, "Stars can be read as the dots of letters")
            }
        }
    }

    func testTodayLayoutFillsTheScreenAndKeepsEveryPrayerReachable() {
        for open in 0..<5 {
            let layout = TodayWorldLayout(stage: stage(), open: open, header: 105, footer: 92, closedHeight: 72, minimumOpen: 260)
            XCTAssertEqual(layout.contentHeight, 852, accuracy: 0.01)
            XCTAssertEqual(layout.tops, layout.tops.sorted())
            XCTAssertEqual(layout.contentTop(0), 105)
        }
        let large = TodayWorldLayout(stage: stage(), open: 2, header: 160, footer: 92, closedHeight: 130, minimumOpen: 420)
        XCTAssertEqual(large.openHeight, 420)
        XCTAssertGreaterThan(large.contentHeight, 852, "With large text the page scrolls instead of squeezing")
    }

    func testInkIsReadableOnTheTopOfEverySky() {
        for prayer in Prayer.allCases {
            let sky = WorldSky.of(prayer)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(sky.ink, sky.gradient.top), 4.5, prayer.rawValue)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(sky.onButton, sky.button), 4.5, prayer.rawValue)
        }
    }

    func testTheShaderGetsAllItsNumbers() {
        XCTAssertEqual(WorldNumbers().values.count, WorldNumbers.count)
        XCTAssertEqual(WorldNumbers.shaderCount, 92)
    }

    // MARK: - Drifting and leaving

    @MainActor
    func testTheCloudsStandStillAndGoOnFromThere() {
        let camera = WorldCamera()
        let start = Date.now
        var last = camera.skyTime(at: start, drifts: true)
        for frame in 1...30 {
            last = camera.skyTime(at: start.addingTimeInterval(Double(frame) / 15), drifts: true)
        }
        let held = camera.skyTime(at: start.addingTimeInterval(600), drifts: false)
        XCTAssertEqual(held, last)
        let after = camera.skyTime(at: start.addingTimeInterval(600.05), drifts: true)
        XCTAssertEqual(after, held + 0.05, accuracy: 0.001)
    }

    @MainActor
    func testOnlyThePageInFrontLeavesAGap() {
        let camera = WorldCamera()
        camera.show(.reader, shot: WorldShot(), animated: false)
        camera.leave(.quran)
        XCTAssertEqual(camera.vacancies, 0)
        // A swipe back that is let go: the list came and went.
        camera.show(.quran, shot: WorldShot(), animated: false)
        camera.leave(.quran)
        XCTAssertEqual(camera.vacancies, 1)
    }
}
