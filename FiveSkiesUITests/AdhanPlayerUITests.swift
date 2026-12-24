import XCTest

/// The full screen player, opened with "Play now" on the alert sound screen.
final class AdhanPlayerUITests: XCTestCase {
    @MainActor
    func testPlayNowOpensThePlayerAndItCloses() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 20), "Settings button did not appear")
        gear.tap()
        let prayerRow = app.buttons["settingsHomePrayer"]
        XCTAssertTrue(prayerRow.waitForExistence(timeout: 10), "The settings screen did not appear")
        prayerRow.tap()
        let link = app.buttons["adhanSettingsLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "The alert sound row did not appear")
        scroll(app, to: link)
        link.tap()
        let playNow = app.buttons["adhanPlayNow"]
        XCTAssertTrue(playNow.waitForExistence(timeout: 10), "Play now did not appear")
        scroll(app, to: playNow)
        playNow.tap()

        XCTAssertTrue(app.staticTexts["adhanPlayerTitle"].waitForExistence(timeout: 10), "The player did not open")
        XCTAssertTrue(app.staticTexts["adhanPlayerStatus"].exists)
        // The chime is short: by now it may play or have ended.
        let stop = app.buttons["adhanPlayerStop"], close = app.buttons["adhanPlayerClose"]
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "adhan-player"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(stop.exists || close.exists, "There is no way out of the player")
        XCTAssertTrue(close.waitForExistence(timeout: 30), "The chime did not end")
        XCTAssertTrue(app.buttons["adhanPlayerAgain"].exists, "Play again is missing")
        close.tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.staticTexts["adhanPlayerTitle"])
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "The player did not close")
    }

    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        var swipes = 0
        while !element.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
    }

    /// Every sky the player can stand in. Nothing plays: the pictures are of the screen at rest.
    @MainActor
    func testScreenshotOfEachSky() throws {
        for prayer in ["fajr", "dhuhr", "asr", "maghrib", "isha"] {
            let app = XCUIApplication()
            app.launchArguments = ["-FSSkin", "mihrab", "-FSFixedPhase", prayer, "-FSAdhanPlayer", prayer]
            app.launch()
            Thread.sleep(forTimeInterval: 4)
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "adhan-player-\(prayer)"
            picture.lifetime = .keepAlways
            add(picture)
            app.terminate()
        }
    }
}
