import XCTest
import SwiftUI
@testable import FiveSkies

/// Round 1: the shared components (heroes, marks, title, status bar, gallery) and the You hero.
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
                // An unmarked arch and a ring are graphics: 3 to 1 is the bar.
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
        XCTAssertTrue(FSStatusBarRule.asksForLight(skin: .iznik, isOverSky: true, isCovered: false))
        XCTAssertFalse(FSStatusBarRule.asksForLight(skin: .iznik, isOverSky: false, isCovered: false))
        XCTAssertFalse(FSStatusBarRule.asksForLight(skin: .iznik, isOverSky: true, isCovered: true))
        XCTAssertFalse(FSStatusBarRule.asksForLight(skin: .mihrab, isOverSky: true, isCovered: false))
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

    func testArtFillsItsFrameAndNeverLeavesTheWidth() {
        let frame = CGRect(x: 10, y: 20, width: 200, height: 96)
        let shapes: [(String, Path)] = [
            ("star", FSArt.Star().path(in: frame)),
            ("lattice", FSArt.Lattice(cell: 40).path(in: frame)),
            ("niche", FSArt.Niche().path(in: frame)),
            ("tick", FSArt.Tick().path(in: frame)),
            ("band", FSArt.Band().path(in: frame))
        ]
        for (name, path) in shapes {
            XCTAssertFalse(path.isEmpty, name)
            XCTAssertGreaterThanOrEqual(path.boundingRect.minX, frame.minX - 0.5, name)
            XCTAssertLessThanOrEqual(path.boundingRect.maxX, frame.maxX + 0.5, name)
            XCTAssertGreaterThanOrEqual(path.boundingRect.minY, frame.minY - 0.5, name)
        }
    }

    func testArtDrawsNothingInAnEmptyFrame() {
        XCTAssertTrue(FSArt.Star().path(in: .zero).isEmpty)
        XCTAssertTrue(FSArt.Lattice().path(in: .zero).isEmpty)
        XCTAssertTrue(FSArt.Lattice(cell: 0).path(in: CGRect(x: 0, y: 0, width: 100, height: 100)).isEmpty)
    }

    // MARK: - Gallery

    func testTheGalleryNeedsTheOwnerAndTheArgument() {
        XCTAssertTrue(FSGalleryLaunch.isRequested(arguments: ["app", "-FSGallery"], isOwner: true))
        XCTAssertFalse(FSGalleryLaunch.isRequested(arguments: ["app", "-FSGallery"], isOwner: false))
        XCTAssertFalse(FSGalleryLaunch.isRequested(arguments: ["app"], isOwner: true))
    }

    // MARK: - The You hero

    func testTheHeroCountsWhatIsMarkedAndNeverWhatIsMissing() {
        XCTAssertEqual(YouHeroText.title(marked: 0, isPaused: false), "Your five prayers")
        XCTAssertEqual(YouHeroText.title(marked: 1, isPaused: false), "One prayer marked")
        XCTAssertEqual(YouHeroText.title(marked: 3, isPaused: false), "Three prayers marked")
        XCTAssertEqual(YouHeroText.title(marked: 5, isPaused: false), "All five prayers marked")
        XCTAssertEqual(YouHeroText.title(marked: 0, isPaused: true), "Your tracker is paused")
        // A prayer marked on a paused day still counts.
        XCTAssertEqual(YouHeroText.title(marked: 2, isPaused: true), "Two prayers marked")
        for count in 0...5 {
            let words = YouHeroText.title(marked: count, isPaused: false).lowercased()
            for judging in ["missed", "only", "left", "not ", "0"] {
                XCTAssertFalse(words.contains(judging), words)
            }
        }
    }

    func testTheHeroNamesTheReadingPlace() {
        let reading = ContinueEntry(kind: .reading, sura: 2, ayah: 45, reciterName: nil, date: Date())
        let listening = ContinueEntry(kind: .listening, sura: 36, ayah: nil, reciterName: "Reciter One", date: Date())
        XCTAssertEqual(YouHeroText.place(for: reading, suraName: "Al-Baqara"), "Reading: Al-Baqara, ayah 45")
        XCTAssertEqual(YouHeroText.place(for: reading, suraName: nil), "Reading: Surah 2, ayah 45")
        XCTAssertEqual(YouHeroText.place(for: listening, suraName: nil), "Listening: Surah 36")
        XCTAssertEqual(YouHeroText.action(for: reading), "Continue")
        XCTAssertEqual(YouHeroText.action(for: nil), "Open the Quran")
        XCTAssertFalse(YouHeroText.place(for: nil, suraName: nil).isEmpty)
    }

    func testVoiceOverHearsTheMarkedPrayersInOrder() {
        XCTAssertEqual(YouHeroText.spoken(marked: [], isPaused: false), "Your five prayers")
        XCTAssertEqual(YouHeroText.spoken(marked: [], isPaused: true), "Your tracker is paused")
        XCTAssertEqual(YouHeroText.spoken(marked: [.isha, .fajr], isPaused: false), "Marked today: Fajr, Isha")
    }
}
