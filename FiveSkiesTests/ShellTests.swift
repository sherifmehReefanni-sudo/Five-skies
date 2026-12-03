import XCTest
@testable import FiveSkies

/// Round D2: four tabs, old tab names, the one settings screen and the Learn groups.
final class ShellTests: XCTestCase {
    // MARK: - Tabs and old links

    func testThereAreFourTabsInOrder() {
        XCTAssertEqual(AppTab.allCases, [.today, .quran, .learn, .you])
    }

    func testCurrentTabNamesOpenTheirTab() {
        XCTAssertEqual(AppRoute.named("today"), AppRoute(tab: .today))
        XCTAssertEqual(AppRoute.named("quran"), AppRoute(tab: .quran))
        XCTAssertEqual(AppRoute.named("learn"), AppRoute(tab: .learn))
        XCTAssertEqual(AppRoute.named("you"), AppRoute(tab: .you))
    }

    func testEveryTabRawValueIsARoute() {
        for tab in AppTab.allCases {
            XCTAssertEqual(AppRoute.named(tab.rawValue), AppRoute(tab: tab))
        }
    }

    func testOldQiblaTabOpensTodayWithQiblaOnTop() {
        let route = AppRoute.named("qibla")
        XCTAssertEqual(route?.tab, .today)
        XCTAssertEqual(route?.presentsQibla, true)
    }

    func testOldMoreTabOpensYou() {
        XCTAssertEqual(AppRoute.named("more"), AppRoute(tab: .you))
        XCTAssertEqual(AppRoute.named("more")?.presentsQibla, false)
    }

    func testNamesIgnoreCaseAndSpaces() {
        XCTAssertEqual(AppRoute.named(" Qibla "), AppRoute(tab: .today, presentsQibla: true))
        XCTAssertEqual(AppRoute.named("MORE"), AppRoute(tab: .you))
    }

    func testUnknownNamesAreNotRoutes() {
        XCTAssertNil(AppRoute.named(""))
        XCTAssertNil(AppRoute.named("settings"))
        XCTAssertNil(AppRoute.named("everything"))
    }

    func testOnlyQiblaPresentsQibla() {
        for name in ["today", "quran", "learn", "you", "more"] {
            XCTAssertEqual(AppRoute.named(name)?.presentsQibla, false, name)
        }
    }

    func testLaunchRouteReadsTheArgument() {
        XCTAssertEqual(
            AppRoute.launchRoute(in: ["FiveSkies", "-FSFixedPhase", "dhuhr", "-FSOpenTab", "qibla"]),
            AppRoute(tab: .today, presentsQibla: true)
        )
        XCTAssertEqual(AppRoute.launchRoute(in: ["FiveSkies", "-FSOpenTab", "more"]), AppRoute(tab: .you))
    }

    func testLaunchRouteIsNilWithoutAValidName() {
        XCTAssertNil(AppRoute.launchRoute(in: ["FiveSkies"]))
        XCTAssertNil(AppRoute.launchRoute(in: ["FiveSkies", "-FSOpenTab"]))
        XCTAssertNil(AppRoute.launchRoute(in: ["FiveSkies", "-FSOpenTab", "nowhere"]))
    }

    func testNavigatorStartsOnTodayWithQiblaClosed() {
        let navigator = QuranNavigator()
        XCTAssertEqual(navigator.selectedTab, .today)
        XCTAssertFalse(navigator.showsQibla)
        XCTAssertNil(navigator.pending)
    }

    func testNavigatorStartsAtALaunchRoute() {
        let navigator = QuranNavigator(route: AppRoute.named("qibla"))
        XCTAssertEqual(navigator.selectedTab, .today)
        XCTAssertTrue(navigator.showsQibla)
    }

    func testOpenQiblaComesBackToToday() {
        let navigator = QuranNavigator(route: AppRoute(tab: .learn))
        navigator.openQibla()
        XCTAssertEqual(navigator.selectedTab, .today)
        XCTAssertTrue(navigator.showsQibla)
    }

    func testShowingAnotherTabClosesQibla() {
        let navigator = QuranNavigator(route: AppRoute.named("qibla"))
        navigator.show(AppRoute(tab: .you))
        XCTAssertEqual(navigator.selectedTab, .you)
        XCTAssertFalse(navigator.showsQibla)
    }

    func testOpeningAnAyahSelectsTheQuranTab() {
        let navigator = QuranNavigator()
        navigator.open(QuranReaderTarget(sura: 2, aya: 45))
        XCTAssertEqual(navigator.selectedTab, .quran)
        XCTAssertEqual(navigator.pending?.sura, 2)
    }

    // MARK: - One settings screen

    func testSettingsHomeHasPrayerThenApp() {
        XCTAssertEqual(SettingsHomeSection.allCases, [.prayer, .app])
        XCTAssertEqual(SettingsHomeSection.prayer.identifier, "settingsHomePrayer")
        XCTAssertEqual(SettingsHomeSection.app.identifier, "settingsHomeApp")
    }

    func testSettingsHomeWordsAreFilledInAndDistinct() {
        for section in SettingsHomeSection.allCases {
            XCTAssertFalse(section.header.isEmpty)
            XCTAssertFalse(section.title.isEmpty)
            XCTAssertFalse(section.caption.isEmpty)
            XCTAssertFalse(section.symbol.isEmpty)
        }
        XCTAssertNotEqual(SettingsHomeSection.prayer.title, SettingsHomeSection.app.title)
    }

    func testTheYouTileOpensSettings() {
        XCTAssertEqual(MoreTool.preferences.title, "Settings")
        XCTAssertEqual(MoreGroup.group(of: .preferences), .app)
    }

    // MARK: - Learn groups

    func testLearnHasThreeTitledGroups() {
        XCTAssertEqual(LearnGroup.allCases.map(\.title), ["Start here", "Quran tools", "Library"])
    }

    func testEveryLearnCardIsInExactlyOneGroup() {
        let all: [LearnTabView.Destination] = [
            .review, .path, .memorize, .duas, .prophets, .stories, .hadith, .adhkar, .words, .plan, .pronounce
        ]
        let placed = LearnGroup.allCases.flatMap(\.destinations)
        XCTAssertEqual(placed.count, all.count)
        XCTAssertEqual(Set(placed), Set(all))
    }

    func testLearnGroupContents() {
        XCTAssertEqual(LearnGroup.start.destinations, [.path, .review])
        XCTAssertEqual(LearnGroup.quranTools.destinations, [.memorize, .pronounce, .plan, .words, .duas, .prophets])
        XCTAssertEqual(LearnGroup.library.destinations, [.hadith, .adhkar, .stories])
    }

    func testSomeoneNewAlwaysStartsOnThePath() {
        XCTAssertEqual(LearnLayout.primary(newToIslam: true, dueCount: 0), .path)
        XCTAssertEqual(LearnLayout.primary(newToIslam: true, dueCount: 5), .path)
    }

    func testReviewLeadsOnlyWhileAyahsAreDue() {
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: 0), .path)
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: 1), .review)
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: -1), .path)
    }

    func testTheTwoDuaCaptionsDiffer() {
        XCTAssertNotEqual(LearnLayout.quranDuasCaption, LearnLayout.adhkarCaption)
        XCTAssertTrue(LearnLayout.quranDuasCaption.contains("Quran"))
        XCTAssertTrue(LearnLayout.adhkarCaption.contains("sunnah.com"))
    }
}
