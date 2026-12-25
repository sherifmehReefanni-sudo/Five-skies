import XCTest

final class QiblaUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNewYorkScreenshotAsksToTurnRight() throws {
        let app = launchQibla(heading: "20")
        XCTAssertTrue(guidance("Turn right", in: app).waitForExistence(timeout: 10), "Turn right guidance missing")
        XCTAssertTrue(app.descendants(matching: .any)["qiblaCompass"].exists, "The compass is missing")
        XCTAssertTrue(app.staticTexts["qiblaTurnDetail"].exists, "The degrees to go are missing")
        XCTAssertTrue(app.descendants(matching: .any)["qiblaBearing"].exists, "The direction is missing")
        attachScreenshot(named: "qibla-newyork")
        app.terminate()
    }

    @MainActor
    func testFacingTheQiblaWhenHeadingMatchesBearing() throws {
        let app = launchQibla(heading: "58")
        XCTAssertTrue(
            guidance("You are facing the Qibla", in: app).waitForExistence(timeout: 10),
            "Aligned guidance missing"
        )
        attachScreenshot(named: "qibla-aligned")
        app.terminate()
    }

    /// The moon as the light, and on the largest text the page scrolls with nothing cut off.
    @MainActor
    func testQiblaAtNightAndOnTheLargestText() throws {
        let direction = ["-FSFixedCoordinate", "40.7128,-74.0060", "-FSOpenTab", "qibla"]
        for (name, extra) in [
            ("qibla-night", ["-FSFixedPhase", "isha", "-FSFixedHeading", "300"]),
            ("qibla-largest-text", [
                "-FSFixedPhase", "maghrib", "-FSFixedHeading", "58",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ])
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["-FSSkin", "mihrab"] + direction + extra
            app.launch()
            XCTAssertTrue(app.staticTexts["qiblaTitle"].waitForExistence(timeout: 20), "Qibla screen did not appear")
            attachScreenshot(named: name)
            app.swipeUp()
            attachScreenshot(named: name + "-lower")
            app.terminate()
        }
    }

    /// Qibla is no longer a tab. The old tab name still opens it, over Today (`-FSOpenTab qibla`).
    @MainActor
    func testLocatingStateShowsBeforeAnyDirection() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "dhuhr", "-FSQiblaLocating", "-FSOpenTab", "qibla"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 20), "The tab bar did not appear")
        XCTAssertFalse(app.tabBars.buttons["Qibla"].exists, "Qibla should not be a tab")
        XCTAssertTrue(
            app.descendants(matching: .any)["qiblaLocating"].waitForExistence(timeout: 20),
            "Locating state did not appear"
        )
        XCTAssertFalse(app.staticTexts["qiblaBearing"].exists, "No direction is shown while locating")
        attachScreenshot(named: "qibla-locating")

        // Done goes back to Today.
        let done = app.buttons["qiblaDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "The Qibla screen has no Done button")
        done.tap()
        XCTAssertTrue(app.buttons["todayQiblaButton"].waitForExistence(timeout: 10), "Done did not return to Today")
        app.terminate()
    }

    @MainActor
    private func launchQibla(heading: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-FSSkin", "iznik",
            "-FSFixedPhase", "asr",
            "-FSFixedCoordinate", "40.7128,-74.0060",
            "-FSFixedHeading", heading
        ]
        app.launch()
        // Qibla opens from its button on Today.
        let open = app.buttons["todayQiblaButton"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), "The Qibla button on Today did not appear")
        open.tap()
        XCTAssertTrue(app.staticTexts["qiblaTitle"].waitForExistence(timeout: 20), "Qibla screen did not appear")
        return app
    }

    @MainActor
    private func guidance(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
