import XCTest

final class SettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOpensSettingsFromToday() throws {
        let app = launchApp(phase: "isha")
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 20), "Settings button did not appear")
        gear.tap()

        // The gear opens the one settings screen; prayer and alerts is its first row.
        let prayerRow = app.buttons["settingsHomePrayer"]
        XCTAssertTrue(prayerRow.waitForExistence(timeout: 10), "The settings screen did not appear")
        XCTAssertTrue(app.buttons["settingsHomeApp"].exists, "The app, privacy and backup row is missing")
        attachScreenshot(named: "settings-home")
        prayerRow.tap()
        XCTAssertTrue(
            app.staticTexts["Adhan and alerts"].waitForExistence(timeout: 10),
            "Settings screen did not appear"
        )
        attachScreenshot(named: "settings")

        // Night alarm: scroll to it, turn it on to show its options, screenshot, then turn it off again.
        let toggle = app.switches["nightAlarmToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "Night alarm switch did not appear")
        var swipes = 0
        while !toggle.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(toggle.isHittable, "Night alarm switch is not on screen")

        let wasOn = Self.isOn(toggle)
        if !wasOn {
            setSwitch(toggle)
        }
        XCTAssertTrue(
            app.staticTexts["Rings on"].waitForExistence(timeout: 5),
            "Night alarm options did not appear"
        )
        if !app.staticTexts["Rings on"].isHittable {
            app.swipeUp()
        }
        attachScreenshot(named: "settings-night-alarm")

        if !wasOn, toggle.isHittable {
            setSwitch(toggle)
        }
    }

    /// With only the chime in the app the alert sound screen says so and offers no adhan.
    @MainActor
    func testAlertSoundScreenPromisesNoAdhan() throws {
        let app = launchApp(phase: "isha")
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 20), "Settings button did not appear")
        gear.tap()
        let prayerRow = app.buttons["settingsHomePrayer"]
        XCTAssertTrue(prayerRow.waitForExistence(timeout: 10), "The settings screen did not appear")
        prayerRow.tap()

        let link = app.buttons["adhanSettingsLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "The alert sound row did not appear")
        var swipes = 0
        while !link.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        link.tap()

        let title = app.descendants(matching: .any)["adhanSettingsTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The alert sound screen did not appear")
        let coming = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "New adhan voices"))
        XCTAssertEqual(coming.count, 1, "The line about new voices should be there once")
        XCTAssertTrue(app.buttons["adhanVoicePreview-chime"].exists, "The chime has no preview button")
        for words in ["Full adhan", "Adhan opening", "Play adhan"] {
            let promises = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words))
            XCTAssertEqual(promises.count, 0, words)
        }
        attachScreenshot(named: "settings-alert-sound")
    }

    /// Taps a switch, falling back to its right edge where the knob sits.
    @MainActor
    private func setSwitch(_ toggle: XCUIElement) {
        let before = Self.isOn(toggle)
        toggle.tap()
        if Self.isOn(toggle) == before {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
    }

    @MainActor
    private static func isOn(_ toggle: XCUIElement) -> Bool {
        (toggle.value as? String) == "1"
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func launchApp(phase: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", phase]
        app.launch()
        return app
    }
}
