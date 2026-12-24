import XCTest

final class DayViewUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testDayViewScreenshots() throws {
        let app = openDay(["-FSSkin", "iznik", "-FSFixedPhase", "dhuhr"])
        let title = app.descendants(matching: .any)["dayViewTitle"]
        attachScreenshot(named: "day-view")

        let todayTitle = title.label
        let next = app.buttons["dayNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Next day button did not appear")
        next.tap()
        waitForLabel(differentFrom: todayTitle, on: title)
        let today = app.buttons["dayToday"]
        XCTAssertTrue(today.waitForExistence(timeout: 10), "Today button did not appear")
        attachScreenshot(named: "day-view-next")

        let tomorrowTitle = title.label
        today.tap()
        waitForLabel(differentFrom: tomorrowTitle, on: title)
        XCTAssertEqual(title.label, todayTitle, "Today did not come back")
        app.buttons["dayPrevious"].tap()
        waitForLabel(differentFrom: todayTitle, on: title)

        app.swipeUp()
        attachScreenshot(named: "day-view-lower")
        // The bar stays, so the day can also be changed from down here.
        XCTAssertTrue(app.buttons["dayNext"].isHittable, "The day buttons scrolled away")
        XCTAssertTrue(app.buttons["dayClose"].isHittable, "Close scrolled away")
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(
            app.descendants(matching: .any)["dayHijriStepper"].waitForExistence(timeout: 10),
            "Day settings did not appear"
        )
        attachScreenshot(named: "day-view-settings")

        app.buttons["dayClose"].tap()
        XCTAssertTrue(app.buttons["openDayView"].waitForExistence(timeout: 10), "Close did not return to Today")
    }

    /// The moon under the path of the day, on the night page.
    @MainActor
    func testDayViewAtNight() throws {
        _ = openDay(["-FSSkin", "mihrab", "-FSFixedPhase", "isha"])
        attachScreenshot(named: "day-view-night")
    }

    @MainActor
    func testDayViewAtTheLargestTextSize() throws {
        let app = openDay([
            "-FSSkin", "mihrab", "-FSFixedPhase", "maghrib",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        attachScreenshot(named: "day-view-largest-text")
        app.swipeUp()
        attachScreenshot(named: "day-view-largest-text-lower")
    }

    @MainActor
    private func openDay(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        let open = app.buttons["openDayView"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), "Day view button on Today did not appear")
        open.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["dayViewTitle"].waitForExistence(timeout: 10), "Day view did not appear")
        XCTAssertTrue(
            app.descendants(matching: .any)["dayRow-fajr"].waitForExistence(timeout: 10), "Prayer rows did not appear")
        return app
    }

    @MainActor
    private func waitForLabel(differentFrom label: String, on element: XCUIElement) {
        let predicate = NSPredicate(format: "label != %@", label)
        let changed = expectation(for: predicate, evaluatedWith: element)
        wait(for: [changed], timeout: 10)
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
