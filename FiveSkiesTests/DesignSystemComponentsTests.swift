import XCTest
import SwiftUI
@testable import FiveSkies

/// The shared components: heroes, marks, title, status bar, gallery.
/// Pure logic and geometry only.
final class DesignSystemComponentsTests: XCTestCase {
    // MARK: - Hero contrast

    func testHeroTextReadsOnBothEndsOfTheGroundAndOverItsLineWork() {
        for skin in FSSkin.allCases {
            let hero = skin.palette.hero
            for ground in [hero.top, hero.bottom] {
                let line = FSContrast.blend(hero.line, over: ground, opacity: hero.lineOpacity)
                for ink in [hero.text, hero.secondary] {
                    for surface in [ground, line] {
                        XCTAssertGreaterThanOrEqual(
                            FSContrast.ratio(ink, surface), FSContrast.minimumForText, skin.rawValue
                        )
                    }
                }
                // A ring is a graphic: 3 to 1 is the bar.
                XCTAssertGreaterThanOrEqual(FSContrast.ratio(hero.mark, ground), 3, skin.rawValue)
            }
            XCTAssertGreaterThanOrEqual(
                FSContrast.ratio(hero.onMark, hero.mark), FSContrast.minimumForText, skin.rawValue
            )
        }
    }

    func testMarksAndDoneWordsReadOnPanelAndGround() {
        for skin in FSSkin.allCases {
            let palette = skin.palette
            for surface in [palette.panel, palette.ground, palette.emphasisFill] {
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(palette.done, surface), FSContrast.minimumForText, skin.rawValue
                )
            }
            // A pressed row keeps its words readable.
            for ink in [palette.text, palette.secondary] {
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(ink, palette.emphasisFill), FSContrast.minimumForText, skin.rawValue
                )
            }
        }
    }

    /// Today's ring on a done day, "Fast" beside "All five": each needs its own colour.
    func testDoneIsNeverTheAccent() {
        for skin in FSSkin.allCases {
            XCTAssertNotEqual(skin.palette.done, skin.palette.accent, skin.rawValue)
            // What is drawn on a done day (its number, today's ring, the fasting dot) uses `onDone`.
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(skin.palette.onDone, skin.palette.done), 4.5, skin.rawValue)
        }
        // On a sky the light done colour is used in both skins, over the dark chips of Today.
        let chip = FSContrast.blend(0x120B1F, over: 0xFFFFFF, opacity: 0.55)
        XCTAssertGreaterThanOrEqual(FSContrast.ratio(FSSkin.mihrab.palette.done, chip), 3)
    }

    // MARK: - Progress

    func testProgressStaysBetweenEmptyAndFull() {
        XCTAssertEqual(FSProgressRule.share(-1), 0)
        XCTAssertEqual(FSProgressRule.share(0.4), 0.4)
        XCTAssertEqual(FSProgressRule.share(7), 1)
        XCTAssertEqual(FSProgressRule.share(.nan), 0)
        XCTAssertEqual(FSProgressRule.share(.infinity), 0)
    }

    func testSpokenProgressIsNeverAheadOfTheTruth() {
        XCTAssertEqual(FSProgressRule.spoken(0), "0 percent")
        XCTAssertEqual(FSProgressRule.spoken(0.001), "1 percent")
        XCTAssertEqual(FSProgressRule.spoken(0.6), "60 percent")
        XCTAssertEqual(FSProgressRule.spoken(0.999), "99 percent")
        XCTAssertEqual(FSProgressRule.spoken(1), "100 percent")
    }

    // MARK: - Title

    func testTheBarShowsTheNameOnlyAfterTheTitleHasScrolledAway() {
        func isPast(_ offset: CGFloat, height: CGFloat = 50) -> Bool {
            FSScreenTitleRule.isPast(offset: offset, topInset: 103, titleHeight: height)
        }
        // At rest the offset is minus the inset.
        XCTAssertFalse(isPast(-103))
        XCTAssertFalse(isPast(-80))
        XCTAssertTrue(isPast(-40))
        // A title of two lines keeps the bar empty until its second line is gone.
        XCTAssertFalse(isPast(-40, height: 100))
        XCTAssertTrue(isPast(0, height: 100))
        // Pulled down.
        XCTAssertFalse(isPast(-200))
    }

    // MARK: - Status bar

    func testOnlyTheLightSkinAsksForALightStatusBar() {
        XCTAssertTrue(FSStatusBarRule.asksForLight(skin: .iznik, isOverSky: true))
        XCTAssertFalse(FSStatusBarRule.asksForLight(skin: .iznik, isOverSky: false))
        XCTAssertFalse(FSStatusBarRule.asksForLight(skin: .mihrab, isOverSky: true))
    }

    func testTheSkyCountsUntilItsFootPassesTheClock() {
        XCTAssertTrue(FSStatusBarRule.skyIsBehindClock(bottom: 560, foot: 60))
        XCTAssertTrue(FSStatusBarRule.skyIsBehindClock(bottom: 105, foot: 60))
        XCTAssertFalse(FSStatusBarRule.skyIsBehindClock(bottom: 100, foot: 60))
        XCTAssertFalse(FSStatusBarRule.skyIsBehindClock(bottom: -20, foot: 0))
    }

    func testEachRequestIsKeptApart() {
        var requests = FSStatusBarRequests()
        let first = UUID()
        let second = UUID()
        requests.set(first, asksForLight: true)
        requests.set(second, asksForLight: true)
        requests.set(first, asksForLight: false)
        XCTAssertTrue(requests.wantsLight)
        requests.set(second, asksForLight: false)
        XCTAssertFalse(requests.wantsLight)
    }

    func testALightPageOverASkyHoldsTheLightBarBack() {
        var requests = FSStatusBarRequests()
        let today = UUID()
        let page = UUID()
        requests.set(today, asksForLight: true)
        requests.set(page, blocks: true)
        XCTAssertFalse(requests.wantsLight)
        requests.set(page, blocks: false)
        XCTAssertTrue(requests.wantsLight, "Today still has its sky once the page is gone")
    }

    @MainActor
    func testTheDeskForgetsTheScreensOfASceneThatWentAway() {
        let center = NotificationCenter()
        let desk = FSStatusBarDesk(center: center)
        desk.set(UUID(), asksForLight: true)
        desk.set(UUID(), blocks: true)
        center.post(name: UIScene.didDisconnectNotification, object: nil)
        XCTAssertEqual(desk.requests, FSStatusBarRequests())
    }

    // MARK: - Art

    func testTheTickStaysInItsFrame() {
        let frame = CGRect(x: 10, y: 20, width: 40, height: 40)
        let bounds = FSArt.Tick().path(in: frame).boundingRect
        XCTAssertFalse(bounds.isEmpty)
        XCTAssertTrue(frame.contains(bounds))
    }

    // MARK: - Gallery

    func testTheGalleryNeedsTheOwnerAndTheArgument() {
        XCTAssertTrue(FSGalleryLaunch.isRequested(arguments: ["app", "-FSGallery"], isOwner: true))
        XCTAssertFalse(FSGalleryLaunch.isRequested(arguments: ["app", "-FSGallery"], isOwner: false))
        XCTAssertFalse(FSGalleryLaunch.isRequested(arguments: ["app"], isOwner: true))
    }
}
