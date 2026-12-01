import XCTest

/// Learn tab: the Hadith browser with made-up data (`-FSFakeHadith`): home, a collection's books,
/// one book, one hadith with its credit lines, and "Go to number" on a missing hadith.
final class HadithUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchToHadithHome() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSFixedPhase", "dhuhr", "-FSFakeHadith"]
        app.launch()

        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "Learn tab button did not appear")
        learnTab.tap()

        let openHadith = element(app, "learnOpenHadith")
        XCTAssertTrue(openHadith.waitForExistence(timeout: 20), "The Hadith card did not appear")
        bringOnScreen(app, openHadith)
        openHadith.tap()

        XCTAssertTrue(element(app, "hadithHome").waitForExistence(timeout: 20), "Hadith home did not open")
        return app
    }

    @MainActor
    func testBrowseToOneHadith() throws {
        let app = launchToHadithHome()
        XCTAssertTrue(element(app, "hadithCollection-bukhari").waitForExistence(timeout: 10), "The first collection did not appear")
        XCTAssertTrue(element(app, "hadithCollection-muslim").exists, "The second collection did not appear")
        XCTAssertTrue(element(app, "hadithHomeCredit").exists, "The sunnah.com credit is missing on the home screen")
        attachScreenshot(named: "hadith-home")

        element(app, "hadithCollection-bukhari").tap()
        let firstBook = element(app, "hadithBook-0")
        XCTAssertTrue(firstBook.waitForExistence(timeout: 20), "The books did not load")
        attachScreenshot(named: "hadith-books")

        firstBook.tap()
        let firstRow = element(app, "hadithRow-0")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 20), "The book's hadith did not load")
        XCTAssertTrue(element(app, "hadithChapter-0").exists, "The first chapter header is missing")
        attachScreenshot(named: "hadith-book")

        firstRow.tap()
        XCTAssertTrue(element(app, "hadithDetail").waitForExistence(timeout: 20), "The hadith did not open")
        XCTAssertTrue(element(app, "hadithReference").waitForExistence(timeout: 10), "The reference is missing")
        XCTAssertTrue(element(app, "hadithArabic").exists, "The Arabic side is missing")
        XCTAssertTrue(element(app, "hadithEnglish").exists, "The English side is missing")
        XCTAssertTrue(element(app, "hadithGrade").exists, "The grade line is missing")
        let englishCredit = element(app, "hadithEnglishCredit")
        bringOnScreen(app, englishCredit)
        XCTAssertTrue(englishCredit.exists, "The English credit line is missing")
        XCTAssertTrue(element(app, "hadithSourceLink").exists, "The From sunnah.com link is missing")
        attachScreenshot(named: "hadith-detail")

        let bookmark = element(app, "hadithBookmark")
        XCTAssertTrue(bookmark.waitForExistence(timeout: 10), "The save button is missing")
        bookmark.tap()
        attachScreenshot(named: "hadith-detail-saved")
    }

    @MainActor
    func testGoToMissingNumberShowsMessage() throws {
        let app = launchToHadithHome()
        let field = element(app, "hadithGoToField-bukhari")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The Go to number field did not appear")
        field.tap()
        field.typeText("999")
        element(app, "hadithGoToOpen-bukhari").tap()

        let error = element(app, "hadithDetailError")
        XCTAssertTrue(error.waitForExistence(timeout: 20), "A missing hadith did not show a message")
        let message = element(app, "hadithDetailErrorMessage")
        XCTAssertTrue(message.exists, "The message text is missing")
        attachScreenshot(named: "hadith-not-available")
    }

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
