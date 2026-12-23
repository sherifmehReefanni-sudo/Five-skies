import XCTest

/// Learn tab: Prophets in the Quran, the list and one prophet's passages (Musa, row 10).
final class ProphetsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testProphetsListAndDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()

        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "Learn tab button did not appear")
        learnTab.tap()

        let openProphets = element(app, "learnOpenProphets")
        XCTAssertTrue(openProphets.waitForExistence(timeout: 20), "The Prophets in the Quran link did not appear")
        bringOnScreen(app, openProphets)
        openProphets.tap()

        let prophets = element(app, "prophets")
        XCTAssertTrue(prophets.waitForExistence(timeout: 20), "Prophets in the Quran did not open")
        XCTAssertTrue(element(app, "prophetRow-0").waitForExistence(timeout: 10), "The first prophet row did not appear")
        attachScreenshot(named: "prophets")

        let musa = element(app, "prophetRow-10")
        // The list builds its rows as they come on screen, so scroll first.
        bringOnScreen(app, musa)
        XCTAssertTrue(musa.waitForExistence(timeout: 10), "The Musa row did not appear")
        musa.tap()

        let detail = element(app, "prophet-10")
        XCTAssertTrue(detail.waitForExistence(timeout: 20), "The Musa passages did not open")
        XCTAssertTrue(app.buttons.matching(identifier: "prophetPassage-0").firstMatch.waitForExistence(timeout: 10), "The first passage has no Read button")
        attachScreenshot(named: "prophet-detail")
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Swipes up a few times until the element can be tapped.
    @MainActor
    private func bringOnScreen(_ app: XCUIApplication, _ target: XCUIElement) {
        var swipes = 0
        while !(target.exists && target.isHittable) && swipes < 6 {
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
