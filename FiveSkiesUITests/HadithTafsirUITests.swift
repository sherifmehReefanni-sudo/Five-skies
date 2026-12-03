import XCTest

/// "Hadith about this surah" with made-up data (`-FSFakeHadith`): from the Hadith home through the
/// surah picker, the empty state, and the one entry in the surah reader's header.
final class HadithTafsirUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "dhuhr", "-FSFakeHadith"]
        app.launch()
        return app
    }

    @MainActor
    func testTafsirBySurahFromHadithHome() throws {
        let app = launch()
        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "Learn tab button did not appear")
        learnTab.tap()

        let openHadith = element(app, "learnOpenHadith")
        XCTAssertTrue(openHadith.waitForExistence(timeout: 20), "The Hadith card did not appear")
        bringOnScreen(app, openHadith)
        openHadith.tap()
        XCTAssertTrue(element(app, "hadithHome").waitForExistence(timeout: 20), "Hadith home did not open")

        let entry = element(app, "hadithTafsirBySurah")
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "The Tafsir by surah row is missing")
        bringOnScreen(app, entry)
        entry.tap()

        XCTAssertTrue(element(app, "hadithTafsirPicker").waitForExistence(timeout: 20), "The surah picker did not open")
        let secondSurah = element(app, "hadithTafsirSurah-2")
        XCTAssertTrue(secondSurah.waitForExistence(timeout: 20), "The surah list did not load")
        attachScreenshot(named: "hadith-tafsir-picker")
        secondSurah.tap()

        XCTAssertTrue(element(app, "hadithTafsirScreen").waitForExistence(timeout: 20), "The surah's hadith list did not open")
        let firstRow = element(app, "hadithTafsirRow-0")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 20), "The surah's hadith did not load")
        XCTAssertTrue(element(app, "hadithTafsirChapter-0").exists, "The first chapter header is missing")
        XCTAssertTrue(element(app, "hadithTafsirChapter-1").exists, "The second chapter header is missing")
        XCTAssertTrue(element(app, "hadithTafsirCredit").exists, "The sunnah.com credit is missing")
        XCTAssertTrue(element(app, "hadithTafsirGrouping").exists, "The grouping line is missing")
        attachScreenshot(named: "hadith-tafsir-surah")

        firstRow.tap()
        XCTAssertTrue(element(app, "hadithDetail").waitForExistence(timeout: 20), "The hadith did not open")
        XCTAssertTrue(element(app, "hadithReference").waitForExistence(timeout: 10), "The reference is missing")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element(app, "hadithTafsirRow-0").waitForExistence(timeout: 10), "Did not return to the surah's list")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let thirdSurah = element(app, "hadithTafsirSurah-3")
        XCTAssertTrue(thirdSurah.waitForExistence(timeout: 10), "Did not return to the surah picker")
        thirdSurah.tap()
        XCTAssertTrue(element(app, "hadithTafsirEmpty").waitForExistence(timeout: 20), "The empty state did not show")
        attachScreenshot(named: "hadith-tafsir-empty")
    }

    @MainActor
    func testEntryInSurahReader() throws {
        let app = launch()
        let quranTab = app.tabBars.buttons["Quran"]
        XCTAssertTrue(quranTab.waitForExistence(timeout: 20), "Quran tab button did not appear")
        quranTab.tap()

        let firstSura = app.buttons["suraRow-1"]
        XCTAssertTrue(firstSura.waitForExistence(timeout: 20), "The sura list did not load")
        firstSura.tap()

        let entry = element(app, "readerSurahHadith")
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "The reader's hadith entry is missing")
        attachScreenshot(named: "reader-surah-hadith-entry")
        entry.tap()

        XCTAssertTrue(element(app, "hadithTafsirScreen").waitForExistence(timeout: 20), "The surah's hadith list did not open")
        XCTAssertTrue(element(app, "hadithTafsirRow-0").waitForExistence(timeout: 20), "The surah's hadith did not load")
        XCTAssertTrue(element(app, "hadithTafsirRow-1").exists, "The second hadith row is missing")
        attachScreenshot(named: "reader-surah-hadith-list")
    }

    // MARK: - Helpers

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Swipes up a few times until the element can be tapped.
    @MainActor
    private func bringOnScreen(_ app: XCUIApplication, _ target: XCUIElement) {
        var swipes = 0
        while !target.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
