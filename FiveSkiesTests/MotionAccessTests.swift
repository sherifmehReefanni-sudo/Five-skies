import Combine
import SwiftUI
import XCTest
@testable import FiveSkies

// The motion rule, the older skyline, contrast of mixed colours, the opening moment on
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

    // MARK: - Contrast of mixed colours

    func testBlendEnds() {
        XCTAssertEqual(FSContrast.blend(0x123456, over: 0xFEDCBA, opacity: 1), 0x123456)
        XCTAssertEqual(FSContrast.blend(0x123456, over: 0xFEDCBA, opacity: 0), 0xFEDCBA)
        XCTAssertEqual(FSContrast.blend(0xFFFFFF, over: 0x000000, opacity: 0.5), 0x808080)
    }

    func testDayNumbersReadOnAPartlyMarkedDay() {
        for skin in FSSkin.allCases {
            let palette = skin.palette
            for count in 1...4 {
                let fill = FSContrast.blend(
                    palette.done,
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
