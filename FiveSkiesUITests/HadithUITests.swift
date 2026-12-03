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
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "dhuhr", "-FSFakeHadith"]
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

    // MARK: - Duas and adhkar (Hisn al-Muslim, made-up data)

    @MainActor
    func testDuasAndAdhkar() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "dhuhr", "-FSFakeHadith"]
        app.launch()

        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "Learn tab button did not appear")
        learnTab.tap()

        let openAdhkar = element(app, "learnOpenAdhkar")
        XCTAssertTrue(openAdhkar.waitForExistence(timeout: 20), "The Duas and adhkar card did not appear")
        // The caption says these are daily remembrances, unlike "Duas from the Quran".
        let caption = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Daily remembrances from Hisn al-Muslim"))
            .firstMatch
        XCTAssertTrue(caption.exists, "The Duas and adhkar caption is missing")
        bringOnScreen(app, openAdhkar)
        openAdhkar.tap()

        XCTAssertTrue(element(app, "hisnHome").waitForExistence(timeout: 20), "Duas and adhkar did not open")
        let introduction = element(app, "hisnIntroduction")
        XCTAssertTrue(introduction.waitForExistence(timeout: 20), "The Introduction row did not appear")
        XCTAssertTrue(element(app, "hisnChapter-0").waitForExistence(timeout: 20), "The chapters did not load")
        XCTAssertTrue(element(app, "hisnTitle").exists, "The title is missing")
        attachScreenshot(named: "adhkar-home")

        introduction.tap()
        XCTAssertTrue(element(app, "hisnIntroductionEnglish").waitForExistence(timeout: 20), "The introduction did not load")
        XCTAssertTrue(element(app, "hisnIntroductionArabic").exists, "The Arabic side of the introduction is missing")
        attachScreenshot(named: "adhkar-introduction")

        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 10), "No back button on the introduction")
        back.tap()

        let firstChapter = element(app, "hisnChapter-0")
        XCTAssertTrue(firstChapter.waitForExistence(timeout: 20), "Back did not return to the chapter list")
        firstChapter.tap()

        XCTAssertTrue(element(app, "hisnChapterScreen").waitForExistence(timeout: 20), "The chapter did not open")
        XCTAssertTrue(element(app, "hisnEntry0Arabic").waitForExistence(timeout: 20), "The first entry's Arabic side is missing")
        XCTAssertTrue(element(app, "hisnEntry0English").exists, "The first entry's English side is missing")
        XCTAssertTrue(staticText(app, "Transliteration").exists, "The Transliteration caption is missing")
        XCTAssertTrue(staticText(app, "Translation").exists, "The Translation caption is missing")
        attachScreenshot(named: "adhkar-chapter")

        let credit = element(app, "hisnEntry0Credit")
        bringOnScreen(app, credit)
        XCTAssertTrue(credit.exists, "The credit line is missing")
        XCTAssertEqual(credit.label, "As published by sunnah.com")
        XCTAssertTrue(element(app, "hisnEntry0SourceLink").exists, "The From sunnah.com link is missing")
        let save = element(app, "hisnSave-0")
        bringOnScreen(app, save)
        XCTAssertTrue(save.exists, "The save toggle is missing")
        save.tap()
        attachScreenshot(named: "adhkar-chapter-saved")

        let backToList = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backToList.waitForExistence(timeout: 10), "No back button on the chapter")
        backToList.tap()

        let filter = element(app, "hisnFilter")
        XCTAssertTrue(filter.waitForExistence(timeout: 20), "The chapter filter is missing")
        filter.tap()
        filter.typeText("Two")
        XCTAssertTrue(element(app, "hisnChapter-1").waitForExistence(timeout: 10), "The matching chapter is missing")
        XCTAssertFalse(element(app, "hisnChapter-0").exists, "A chapter that does not match still shows")
        attachScreenshot(named: "adhkar-filter")
    }

    @MainActor
    private func staticText(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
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
