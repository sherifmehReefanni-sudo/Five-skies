import XCTest
@testable import FiveSkies

/// The Qibla screen's light, compass and horizon. Values only. The direction itself is tested in
/// `QiblaTests` and `CoreAuditQiblaTests`.
final class QiblaLookTests: XCTestCase {
    private func stage(_ width: Double, _ height: Double, top: Double, phase: Prayer = .asr) -> WorldStage {
        WorldStage(width: width, height: height, topInset: top, bottomInset: 34, phase: phase, isDayGround: true)
    }

    /// The smallest and the largest iPhone, and one between.
    private var stages: [WorldStage] {
        [stage(375, 667, top: 20), stage(393, 852, top: 59), stage(440, 956, top: 62)]
    }

    private func pose(bearing: Double?, heading: Double?, header: Double = 100) -> QiblaPose {
        var turn = QiblaTurn()
        turn.follow(heading)
        return QiblaPose(headerHeight: header, bearing: bearing, turn: turn)
    }

    func testTheLightIsInTheMiddleExactlyWhileFacingTheQibla() {
        for bearing in stride(from: 0.0, to: 360.0, by: 29) {
            for heading in stride(from: 0.0, to: 360.0, by: 1.7) {
                let facing = QiblaGuidance.isAligned(heading: heading, bearing: bearing)
                let reach = QiblaLight.reach(heading: heading, bearing: bearing)
                XCTAssertEqual(reach == 0, facing, "\(heading) to \(bearing)")
                XCTAssertEqual(pose(bearing: bearing, heading: heading).isFacing, facing)
                XCTAssertTrue((0...1).contains(reach))
            }
        }
    }

    func testTheLightComesInWithoutAJumpAndNeverGoesBack() {
        var last = 0.0
        for away in stride(from: 0.0, through: 180.0, by: 0.5) {
            let reach = QiblaLight.reach(heading: 0, bearing: away)
            XCTAssertGreaterThanOrEqual(reach, last)
            XCTAssertLessThan(reach - last, 0.03)
            last = reach
        }
        XCTAssertEqual(last, 1)
    }

    func testWithoutACompassTheLightStaysOutEvenWhenTheQiblaIsNorth() {
        XCTAssertEqual(QiblaLight.reach(heading: nil, bearing: 0), 1)
        XCTAssertFalse(pose(bearing: 0, heading: nil).isFacing)
        XCTAssertEqual(pose(bearing: 58, heading: nil).direction, 58)
    }

    /// Seen from the middle of the compass, the sun is always at the same angle as the mark on the rim.
    func testTheSunStandsAtTheExactAngle() throws {
        for stage in stages {
            let layout = QiblaLayout(stage: stage, headerHeight: 100)
            for heading in stride(from: 0.0, to: 360.0, by: 11) {
                let pose = pose(bearing: 58.48, heading: heading)
                guard pose.reach > 0.01 else { continue }
                let shot = QiblaLayout.shot(stage, pose: pose)
                let x = Double(shot.numbers[WorldNumbers.Slot.sunX]) - layout.centerX
                let y = Double(shot.numbers[WorldNumbers.Slot.sunY]) - layout.centerY
                let angle = atan2(x, -y) * 180 / Double.pi
                let expected = QiblaGuidance.needleRotation(bearing: 58.48, heading: heading)
                XCTAssertEqual(QiblaGuidance.signedDifference(from: expected, to: angle), 0, accuracy: 0.2)
            }
        }
    }

    func testTheSunStaysInsideTheLettersAndAboveTheHorizonOnEveryPhone() {
        for stage in stages {
            for header in [90.0, 100, 240] {
                let layout = QiblaLayout(stage: stage, headerHeight: header)
                XCTAssertLessThanOrEqual(layout.side, stage.width - 40)
                XCTAssertEqual(layout.centerY - layout.side / 2, stage.topInset + header + QiblaLayout.markRoom, accuracy: 0.001)
                for step in 0...10 {
                    let light = layout.light(direction: 200, reach: Double(step) / 10)
                    let far = hypot(light.x - layout.centerX, light.y - layout.centerY) + light.radius
                    // The letters start about 106 from the middle.
                    XCTAssertLessThan(far, 104 * layout.scale)
                    XCTAssertLessThan(light.y + light.radius, layout.groundTop)
                }
            }
        }
    }

    func testTheHorizonSettlesWhenFacingTheQibla() {
        let stage = stages[1]
        let away = QiblaLayout.shot(stage, pose: pose(bearing: 58, heading: 20)).numbers.top(5)
        let facing = QiblaLayout.shot(stage, pose: pose(bearing: 58, heading: 58)).numbers.top(5)
        XCTAssertEqual(away - facing, QiblaLayout.settle, accuracy: 0.01)
        XCTAssertGreaterThan(QiblaLayout.wordsRoom, QiblaLayout.settle + 10, "The words never touch the horizon")
    }

    func testWithoutADirectionThereIsNoSun() {
        let shot = QiblaLayout.shot(stages[1], pose: pose(bearing: nil, heading: 20))
        XCTAssertLessThan(shot.numbers[WorldNumbers.Slot.sunY], 0)
    }

    /// The stars turn with the iPhone, also past north, and do not rush in with the first reading.
    func testTurningIsCountedWithoutJumps() {
        var turn = QiblaTurn()
        turn.follow(nil)
        XCTAssertNil(turn.heading)
        turn.follow(350)
        XCTAssertEqual(turn.turned, 0)
        turn.follow(10)
        XCTAssertEqual(turn.turned, 20, accuracy: 1e-9)
        turn.follow(340)
        XCTAssertEqual(turn.turned, -10, accuracy: 1e-9)
        XCTAssertEqual(QiblaGuidance.normalized(turn.heading ?? 0), 340, accuracy: 1e-9)
        turn.follow(nil)
        XCTAssertEqual(QiblaGuidance.normalized(turn.heading ?? 0), 340, accuracy: 1e-9, "The last reading is kept")
    }

    /// The small numbers of the rose, on the sky from its top to its foot.
    func testTheRoseReadsOnEverySky() {
        for phase in Prayer.allCases {
            let stage = stage(393, 852, top: 59, phase: phase)
            let layout = QiblaLayout(stage: stage, headerHeight: 100)
            let shot = QiblaLayout.shot(stage, pose: pose(bearing: 58, heading: 200))
            for y in [layout.centerY - layout.side / 2, layout.centerY, layout.centerY + layout.side / 2] {
                let color = SkyColorProbe.color(of: shot, phase: phase, y: y)
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(WorldSky.of(phase).ink, color), FSContrast.minimumForText, "\(phase) at \(y)")
            }
        }
    }
}

/// The plain colour of an hour's sky at a height, as the background mixes it, without clouds and light.
enum SkyColorProbe {
    static func color(of shot: WorldShot, phase: Prayer, y: Double) -> UInt32 {
        let band = Prayer.allCases.firstIndex(of: phase) ?? 0
        let top = shot.numbers.top(band)
        let height = Double(shot.numbers[WorldNumbers.bandHeight(band)])
        let v = min(max((y - top) / height, 0), 1)
        let sky = WorldSky.of(phase).gradient
        return v < 0.5
            ? FSContrast.blend(sky.middle, over: sky.top, opacity: v * 2)
            : FSContrast.blend(sky.bottom, over: sky.middle, opacity: v * 2 - 1)
    }
}
