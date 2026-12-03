import XCTest

final class GiveUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Opens the Give page from the You tab and takes a screenshot. No donation button is tapped,
    /// so the test never leaves the app.
    @MainActor
    func testGiveFromYou() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()

        let moreTab = app.tabBars.buttons["You"]
        XCTAssertTrue(moreTab.waitForExistence(timeout: 20), "You tab button did not appear")
        moreTab.tap()

        let tile = app.buttons["moreTile-give"]
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "Give tile did not appear")
        var swipes = 0
        while !tile.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        tile.tap()

        let title = app.descendants(matching: .any)["giveTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Give page did not appear")
        XCTAssertTrue(app.descendants(matching: .any)["giveNotice"].waitForExistence(timeout: 5), "The notice is missing")
        XCTAssertTrue(app.buttons["giveChip-all"].waitForExistence(timeout: 5), "The region chips are missing")
        attachScreenshot(named: "give")
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
