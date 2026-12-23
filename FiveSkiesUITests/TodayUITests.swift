import XCTest

final class TodayUITests: XCTestCase {
    private let phases = ["fajr", "dhuhr", "asr", "maghrib", "isha"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScreenshotOfEachSky() throws {
        for phase in phases {
            let app = launchApp(phase: phase)
            XCTAssertTrue(
                app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20),
                "Today screen did not appear for \(phase)"
            )
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "today-\(phase)"
            attachment.lifetime = .keepAlways
            add(attachment)
            app.terminate()
        }
    }

    /// The same Today screen in the dark skin (Mihrab), with the sun or moon inside the arch.
    /// `today-mihrab` is Isha, as before.
    @MainActor
    func testScreenshotInMihrab() throws {
        for phase in phases {
            capture(
                ["-FSSkin", "mihrab", "-FSFixedPhase", phase],
                name: phase == "isha" ? "today-mihrab" : "today-mihrab-\(phase)"
            )
        }
    }

    /// Both skins at the largest text size: the words take the whole panel and nothing is cut off.
    @MainActor
    func testScreenshotAtTheLargestTextSize() throws {
        for skin in ["mihrab", "iznik"] {
            capture(
                [
                    "-FSSkin", skin, "-FSFixedPhase", "asr",
                    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
                ],
                name: "today-largest-text-\(skin)"
            )
        }
    }

    @MainActor
    private func capture(_ arguments: [String], name: String) {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20), "Today did not appear for \(name)")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }

    /// Four tabs: Today, Quran, Learn, You. Qibla is a button on Today.
    @MainActor
    func testFourTabsAndQiblaButton() throws {
        let app = launchApp(phase: "dhuhr")
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 20), "The tab bar did not appear")
        XCTAssertEqual(tabBar.buttons.count, 4, "There should be four tabs")
        for name in ["Today", "Quran", "Learn", "You"] {
            XCTAssertTrue(tabBar.buttons[name].exists, "The \(name) tab is missing")
        }
        XCTAssertFalse(tabBar.buttons["Qibla"].exists, "Qibla should not be a tab")
        XCTAssertFalse(tabBar.buttons["More"].exists, "The More tab should be called You")

        let qibla = app.buttons["todayQiblaButton"]
        XCTAssertTrue(qibla.waitForExistence(timeout: 10), "The Qibla button on Today did not appear")
        XCTAssertEqual(qibla.label, "Qibla")

        tabBar.buttons["You"].tap()
        let title = app.descendants(matching: .any)["moreTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The You screen did not appear")
        XCTAssertEqual(title.label, "You")
        app.terminate()
    }

    @MainActor
    func testContinueCardOpensTheReader() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSContinueSample"]
        app.launch()
        let card = app.buttons["continueCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "The continue card did not appear")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "continue-card"
        attachment.lifetime = .keepAlways
        add(attachment)
        card.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["readerTitle"].waitForExistence(timeout: 20)
                || app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ayah-'")).firstMatch.waitForExistence(timeout: 5),
            "The continue card did not open the reader"
        )
        app.terminate()
    }

    @MainActor
    func testTappingATileMarksItAsPrayed() throws {
        let app = launchApp(phase: "dhuhr")
        let tile = app.buttons["tile-asr"]
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "Asr tile did not appear")

        if tile.label.hasPrefix("Unmark") {
            tile.tap()
            waitForLabel("Mark Asr as prayed", on: tile)
        }
        XCTAssertEqual(tile.label, "Mark Asr as prayed")

        tile.tap()
        waitForLabel("Unmark Asr as prayed", on: tile)

        tile.tap()
        waitForLabel("Mark Asr as prayed", on: tile)
    }

    @MainActor
    private func launchApp(phase: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", phase]
        app.launch()
        return app
    }

    @MainActor
    private func waitForLabel(_ label: String, on element: XCUIElement) {
        let predicate = NSPredicate(format: "label == %@", label)
        let labelMatches = expectation(for: predicate, evaluatedWith: element)
        wait(for: [labelMatches], timeout: 10)
    }
}
