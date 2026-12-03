import XCTest

/// The dark skin (Mihrab) on the main screens. Every other screenshot test passes `-FSSkin iznik`,
/// so these are the only dark screenshots besides `today-mihrab`. Each screenshot is named
/// `mihrab-<screen>`. Only the screen's known identifier is checked before each one.
/// Stories are left out: they need content from the relay and there is no made-up fixture.
final class MihrabSkinUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Today, the Quran list, the reader, Learn, one hadith, and the reader with the play bar.
    @MainActor
    func testTodayQuranLearnAndHadithInMihrab() throws {
        let app = launchApp(extra: ["-FSFakeListen", "-FSFakeHadith"])
        XCTAssertTrue(
            app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20),
            "Today screen did not appear in Mihrab"
        )
        attachScreenshot(named: "mihrab-today")

        // Quran list and the reader (Al-Fatiha).
        openTab(app, "Quran")
        let firstSura = app.buttons["suraRow-1"]
        XCTAssertTrue(firstSura.waitForExistence(timeout: 20), "The sura list did not load")
        attachScreenshot(named: "mihrab-quran-list")
        firstSura.tap()
        waitFor(app, "readerTitle", message: "The reader did not appear")
        XCTAssertTrue(app.buttons["ayah-1"].waitForExistence(timeout: 10), "The first ayah did not appear")
        attachScreenshot(named: "mihrab-reader")
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 10), "Back button did not appear")
        back.tap()
        XCTAssertTrue(app.buttons["suraRow-1"].waitForExistence(timeout: 10), "Did not return to the sura list")

        // Learn, then one hadith (made-up data).
        openTab(app, "Learn")
        let openHadith = element(app, "learnOpenHadith")
        XCTAssertTrue(openHadith.waitForExistence(timeout: 20), "The Hadith card did not appear")
        attachScreenshot(named: "mihrab-learn")
        bringOnScreen(app, openHadith)
        openHadith.tap()
        waitFor(app, "hadithHome", message: "Hadith home did not open")
        let collection = element(app, "hadithCollection-bukhari")
        XCTAssertTrue(collection.waitForExistence(timeout: 10), "The first collection did not appear")
        collection.tap()
        let firstBook = element(app, "hadithBook-0")
        XCTAssertTrue(firstBook.waitForExistence(timeout: 20), "The books did not load")
        firstBook.tap()
        let firstRow = element(app, "hadithRow-0")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 20), "The book's hadith did not load")
        firstRow.tap()
        waitFor(app, "hadithDetail", message: "The hadith did not open")
        waitFor(app, "hadithReference", timeout: 10, message: "The reference is missing")
        attachScreenshot(named: "mihrab-hadith-detail")

        // The reader with the play bar (fake reciters, simulated player).
        openTab(app, "Quran")
        let play = app.buttons["quranPlay-1"]
        XCTAssertTrue(play.waitForExistence(timeout: 20), "The surah play button did not appear")
        play.tap()
        waitFor(app, "nowPlayingBar", message: "The now playing bar did not appear")
        let open = app.buttons["nowPlayingOpen"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "The now playing bar has no open button")
        open.tap()
        waitFor(app, "readerTitle", message: "The bar did not open the reader")
        attachScreenshot(named: "mihrab-reader-playing")
    }

    /// Duas and adhkar, the You tab and its tools, then the settings screens.
    @MainActor
    func testAdhkarYouToolsAndSettingsInMihrab() throws {
        let app = launchApp(extra: ["-FSFakeHadith"])

        // Duas and adhkar home (made-up data).
        openTab(app, "Learn")
        let openAdhkar = element(app, "learnOpenAdhkar")
        XCTAssertTrue(openAdhkar.waitForExistence(timeout: 20), "The Duas and adhkar card did not appear")
        bringOnScreen(app, openAdhkar)
        openAdhkar.tap()
        waitFor(app, "hisnHome", message: "Duas and adhkar did not open")
        waitFor(app, "hisnChapter-0", message: "The chapters did not load")
        attachScreenshot(named: "mihrab-adhkar-home")

        // The You tab.
        openTab(app, "You")
        XCTAssertTrue(app.buttons["moreTile-tracker"].waitForExistence(timeout: 15), "The You grid did not appear")
        attachScreenshot(named: "mihrab-you")

        let tools: [(tile: String, title: String, shot: String)] = [
            ("moreTile-tracker", "trackerTitle", "mihrab-tracker"),
            ("moreTile-tasbih", "tasbihTitle", "mihrab-tasbih"),
            ("moreTile-hijriCalendar", "hijriTitle", "mihrab-hijri-calendar"),
            ("moreTile-zakat", "zakatTitle", "mihrab-zakat"),
            ("moreTile-themes", "themesTitle", "mihrab-themes"),
            ("moreTile-glossary", "glossary", "mihrab-glossary")
        ]
        for tool in tools {
            openTool(app, tile: tool.tile, title: tool.title)
            attachScreenshot(named: tool.shot)
            goBackToYou(app)
        }

        // Settings home, then prayer and alerts.
        let settingsTile = app.buttons["moreTile-preferences"]
        XCTAssertTrue(settingsTile.waitForExistence(timeout: 10), "Settings tile did not appear")
        bringOnScreen(app, settingsTile)
        settingsTile.tap()
        let prayerRow = app.buttons["settingsHomePrayer"]
        XCTAssertTrue(prayerRow.waitForExistence(timeout: 10), "The settings screen did not appear")
        attachScreenshot(named: "mihrab-settings-home")
        prayerRow.tap()
        XCTAssertTrue(
            app.staticTexts["Adhan and alerts"].waitForExistence(timeout: 10),
            "Prayer and alerts did not appear"
        )
        attachScreenshot(named: "mihrab-settings-prayer")
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "mihrab", "-FSFixedPhase", "isha"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func openTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 20), "\(name) tab button did not appear")
        tab.tap()
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func waitFor(_ app: XCUIApplication, _ identifier: String, timeout: TimeInterval = 20, message: String) {
        XCTAssertTrue(element(app, identifier).waitForExistence(timeout: timeout), message)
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
    private func openTool(_ app: XCUIApplication, tile identifier: String, title: String) {
        let tile = app.buttons[identifier]
        XCTAssertTrue(tile.waitForExistence(timeout: 15), "\(identifier) did not appear")
        bringOnScreen(app, tile)
        tile.tap()
        waitFor(app, title, timeout: 15, message: "\(title) did not appear")
    }

    /// Taps the back button and waits for the You grid.
    @MainActor
    private func goBackToYou(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 10), "Back button did not appear")
        back.tap()
        XCTAssertTrue(app.buttons["moreTile-tracker"].waitForExistence(timeout: 10), "Did not return to You")
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
