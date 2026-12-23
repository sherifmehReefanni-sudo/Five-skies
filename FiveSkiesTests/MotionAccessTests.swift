import Combine
import SwiftUI
import XCTest
@testable import FiveSkies

// The motion rule, what gives way to what on Today, contrast of mixed colours, the opening moment on
// alert and widget launches, and screens that follow a restored backup. Pure logic only.

final class MotionAccessTests: XCTestCase {
    /// Lets work queued on the main queue run.
    private func pumpMainQueue() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    // MARK: - When things may move

    func testContinuousMotionNeedsMotionTheAppInFrontAndFullPower() {
        XCTAssertTrue(MotionPolicy.allowsAmbient(motionEnabled: true, isSceneActive: true, isLowPower: false))
        XCTAssertFalse(MotionPolicy.allowsAmbient(motionEnabled: false, isSceneActive: true, isLowPower: false))
        XCTAssertFalse(MotionPolicy.allowsAmbient(motionEnabled: true, isSceneActive: false, isLowPower: false))
        XCTAssertFalse(MotionPolicy.allowsAmbient(motionEnabled: true, isSceneActive: true, isLowPower: true))
    }

    func testLowPowerModeIsFollowedWhileTheAppRuns() {
        let center = NotificationCenter()
        var isLow = false
        let monitor = LowPowerMonitor(center: center, read: { isLow })
        XCTAssertFalse(monitor.isOn)

        isLow = true
        center.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
        pumpMainQueue()
        XCTAssertTrue(monitor.isOn)

        isLow = false
        center.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
        pumpMainQueue()
        XCTAssertFalse(monitor.isOn)
    }

    func testAPictureThatStopsKeepsItsLastMoment() {
        let moment = AmbientMoment()
        let first = Date(timeIntervalSinceReferenceDate: 100)
        let later = Date(timeIntervalSinceReferenceDate: 160)
        XCTAssertNil(moment.time(at: first, animates: false), "at rest until it first runs")
        XCTAssertEqual(moment.time(at: first, animates: true), 100)
        XCTAssertEqual(moment.time(at: later, animates: false), 100)
        XCTAssertEqual(moment.time(at: later, animates: true), 160)
    }

    func testPacesAreNoFasterThanNeeded() {
        XCTAssertGreaterThanOrEqual(AmbientPace.calm, 1.0 / 12.0)
        XCTAssertGreaterThanOrEqual(AmbientPace.drift, 1.0 / 20.0)
        XCTAssertGreaterThanOrEqual(AmbientPace.streak, 1.0 / 30.0)
    }

    func testTheNightSkyIsOnlyRedrawnForAShootingStarWhileOneCrosses() {
        for index in [0, 1, 7, 33_000_000] {
            let start = ShootingStarTiming.start(ofWindow: index)
            let end = start + ShootingStarTiming.duration
            let nextStart = ShootingStarTiming.start(ofWindow: index + 1)
            XCTAssertEqual(ShootingStarTiming.nextDraw(after: end + 0.01), nextStart, "sleeps until the next one")
            XCTAssertEqual(ShootingStarTiming.nextDraw(after: end - 0.001), end, accuracy: 0.000_01, "one last draw clears it")
            XCTAssertEqual(
                ShootingStarTiming.nextDraw(after: start + 0.1),
                start + 0.1 + AmbientPace.streak,
                accuracy: 0.000_01
            )
            XCTAssertGreaterThanOrEqual(nextStart - start, 20)
            XCTAssertLessThanOrEqual(nextStart - start, 30)
        }
    }

    func testTheShootingStarScheduleAlwaysMovesOn() {
        let begin = Date(timeIntervalSinceReferenceDate: 820_000_000)
        var previous: Date?
        var count = 0
        for date in ShootingStarSchedule().entries(from: begin, mode: .normal).prefix(200) {
            if let previous {
                XCTAssertGreaterThan(date, previous)
            } else {
                XCTAssertEqual(date, begin)
            }
            previous = date
            count += 1
        }
        XCTAssertEqual(count, 200)
        // About 25 draws for each streak, one streak in 25 seconds: 200 draws last minutes, not seconds.
        XCTAssertGreaterThan(previous?.timeIntervalSince(begin) ?? 0, 120)
    }

    // MARK: - Nothing on Today sits on anything else

    private let panelWidths: [CGFloat] = [375, 390, 402, 440]

    func testTheSkylineStaysInItsStripUnderTheWords() {
        for skin in FSSkin.allCases {
            let foot = TodayHeroLayout.skylineFoot(for: skin)
            for width in panelWidths + [305, 332, 370] {
                for height in [CGFloat(420), 610, 900, 1500] {
                    let top = SkylineLayout.top(in: CGSize(width: width, height: height), fraction: 0.52, foot: foot)
                    let tip = top + SkylineLayout.tip * width / SkylineLayout.designSize.width
                    XCTAssertGreaterThanOrEqual(tip, height - foot, "\(skin.rawValue) \(width) x \(height)")
                    XCTAssertLessThan(tip, height, "the skyline is still in sight")
                }
            }
        }
        // In the light skin some of it must show above the tiles and arches drawn over its foot.
        XCTAssertGreaterThan(
            TodayHeroLayout.skylineFoot(for: .iznik),
            TodayHeroLayout.tileStripHeight + TodayHeroLayout.archRowHeight + 40
        )
    }

    func testTheSkylineTipIsTheHighestPointOfTheDrawing() {
        let rect = CGRect(origin: .zero, size: SkylineLayout.designSize)
        for path in [HillShape().path(in: rect), MosqueSkylineShape().path(in: rect)] {
            // The curve itself, not its control points.
            XCTAssertGreaterThanOrEqual(path.cgPath.boundingBoxOfPath.minY, SkylineLayout.tip)
        }
    }

    func testWithoutAStripTheSkylineKeepsItsShareOfTheHeight() {
        let size = CGSize(width: 390, height: 844)
        XCTAssertEqual(SkylineLayout.top(in: size, fraction: 0.52, foot: nil), 844 * 0.52, accuracy: 0.001)
    }

    /// The sun and moon of the light skin against the words, at every moment of the day. The boxes are the
    /// lines of the headline block at the standard text size, measured from the middle of the clear band:
    /// the period line, "NEXT PRAYER", the longest name, the time, the countdown, the button, the chips.
    func testTheDayArcNeverMeetsTheWords() {
        let lines: [(name: String, top: CGFloat, bottom: CGFloat, halfWidth: CGFloat)] = [
            ("now", 21, 37, 45), ("next", 45, 61, 60), ("name", 87, 144, 121), ("time", 168, 196, 55),
            ("countdown", 208, 244, 70), ("qibla", 252, 296, 55), ("chips", 304, 332, 114)
        ]
        let band: CGFloat = 170
        let markerRadius: CGFloat = 14
        for width in panelWidths {
            let rect = CGRect(x: 0, y: 0, width: width, height: band + 446)
            let skylineTop = SkylineLayout.top(in: rect.size, fraction: 0, foot: TodayHeroLayout.skylineFoot(for: .iznik))
            for step in 0...400 {
                let share = Double(step) / 400
                let spot = TodayDayArcShape.point(
                    share: share,
                    in: rect,
                    topClear: band,
                    bottomClear: rect.height - skylineTop - 20
                )
                for line in lines {
                    let across = max(0, abs(spot.x - width / 2) - line.halfWidth)
                    let down = max(0, max(band + line.top - spot.y, spot.y - band - line.bottom))
                    let gap = (across * across + down * down).squareRoot() - markerRadius
                    XCTAssertGreaterThan(gap, 3, "\(line.name) at \(share) of the day, \(width) wide")
                }
            }
        }
    }

    func testTheSunAndMoonStayAwayWhereTheyWouldCrossTheWords() {
        // 320 points: Display Zoom on the smaller iPhones.
        XCTAssertFalse(TodayHeroLayout.fitsMarker(screenWidth: 320))
        XCTAssertFalse(TodayHeroLayout.showsArchCelestial(at: .large, screenWidth: 320))
        for width in panelWidths {
            XCTAssertTrue(TodayHeroLayout.fitsMarker(screenWidth: width))
        }
    }

    func testTheMarkerMovesEvenlyAlongTheArc() {
        // No jump at noon or at the feet: each hundredth of the day moves it a small, similar step.
        var previous = TodayArcMath.arcPoint(share: 0, left: 22, right: 368, base: 440, peak: 170)
        for step in 1...100 {
            let next = TodayArcMath.arcPoint(share: Double(step) / 100, left: 22, right: 368, base: 440, peak: 170)
            let length = hypot(next.x - previous.x, next.y - previous.y)
            XCTAssertGreaterThan(length, 3)
            XCTAssertLessThan(length, 15)
            previous = next
        }
    }

    func testTheSunInTheArchLeavesTheTimeAndCountdownFree() {
        // The arch on the narrowest and widest iPhones, at the standard text size.
        for width in [CGFloat(305), 332, 370] {
            for phase in Prayer.allCases {
                let radius = width * SkyStyle.style(for: phase).celestial.bodySize / 2
                let left = width * TodayHeroLayout.archCelestialCenter.x - radius
                XCTAssertGreaterThan(left, width / 2 + 60, "\(phase.rawValue) at \(width)")
                XCTAssertLessThan(width * TodayHeroLayout.archCelestialCenter.x + radius, width)
            }
        }
    }

    func testLargeTextTakesThePlaceOfTheSunAndTheArc() {
        XCTAssertTrue(TodayHeroLayout.showsArchCelestial(at: .large, screenWidth: 375))
        XCTAssertFalse(TodayHeroLayout.showsArchCelestial(at: .xxLarge, screenWidth: 375))
        XCTAssertFalse(TodayHeroLayout.showsArchCelestial(at: .accessibility1, screenWidth: 375))
        XCTAssertTrue(TodayHeroLayout.showsDayArc(at: .xxxLarge))
        XCTAssertFalse(TodayHeroLayout.showsDayArc(at: .accessibility1))
    }

    // MARK: - Contrast of mixed colours

    func testBlendEnds() {
        XCTAssertEqual(FSContrast.blend(0x123456, over: 0xFEDCBA, opacity: 1), 0x123456)
        XCTAssertEqual(FSContrast.blend(0x123456, over: 0xFEDCBA, opacity: 0), 0xFEDCBA)
        XCTAssertEqual(FSContrast.blend(0xFFFFFF, over: 0x000000, opacity: 0.5), 0x808080)
    }

    func testDayNumbersReadOnAPartlyMarkedDay() {
        // The done colour (`FSColor.done`) in each skin.
        let done: [FSSkin: UInt32] = [
            .mihrab: FSSkin.mihrab.palette.accentSmallText,
            .iznik: FSSkin.iznik.palette.accentSmallText
        ]
        for skin in FSSkin.allCases {
            let palette = skin.palette
            for count in 1...4 {
                let fill = FSContrast.blend(
                    done[skin] ?? 0,
                    over: palette.panel,
                    opacity: TrackerPalette.partFillOpacity(count: count)
                )
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(palette.text, fill),
                    FSContrast.minimumForText,
                    "\(skin.rawValue), \(count) marked"
                )
            }
        }
        XCTAssertLessThan(TrackerPalette.partFillOpacity(count: 1), TrackerPalette.partFillOpacity(count: 4))
    }

    func testCaptionsReadOnTheEmphasisFill() {
        for skin in FSSkin.allCases {
            XCTAssertGreaterThanOrEqual(
                FSContrast.ratio(skin.palette.secondary, skin.palette.emphasisFill),
                FSContrast.minimumForText,
                skin.rawValue
            )
        }
    }

    // MARK: - The opening moment gives way

    func testAnythingButAPlainOpenEndsTheMoment() {
        for source in IntroLaunchSource.allCases {
            XCTAssertEqual(IntroPolicy.givesWay(to: source, arguments: ["FiveSkies"]), source != .icon, source.rawValue)
            XCTAssertFalse(IntroPolicy.givesWay(to: source, arguments: ["FiveSkies", IntroPolicy.showArgument]))
        }
    }

    func testTheRecorderTellsAMomentThatAlreadyStarted() {
        let recorder = IntroLaunchRecorder()
        var heard: [IntroLaunchSource] = []
        let listener = recorder.$source.sink { heard.append($0) }
        recorder.note(.activity)
        XCTAssertEqual(heard, [.icon, .activity])
        listener.cancel()
    }

    // MARK: - A restored backup

    func testAScreenHearsOfEachRestore() {
        let center = NotificationCenter()
        let ticker = BackupRestoreTicker(center: center)
        XCTAssertEqual(ticker.count, 0)
        center.post(name: .fiveSkiesBackupRestored, object: nil)
        pumpMainQueue()
        XCTAssertEqual(ticker.count, 1)
        center.post(name: .fiveSkiesBackupRestored, object: nil)
        pumpMainQueue()
        XCTAssertEqual(ticker.count, 2)
    }
}
