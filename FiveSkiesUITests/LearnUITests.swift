import XCTest

/// The Learn tab: the climb with its lamps, a filmed lesson from its lamp to its end, Memorize and the
/// duas from the Quran.
final class LearnUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Every lamp is there, the next one is on screen, and a lamp whose words are not on this phone
    /// says so.
    @MainActor
    func testTheClimbAndALessonThatIsNotHereYet() throws {
        let app = launchToLearn(["-FSFreshLessons"])
        for lesson in ["wudu", "letters", "prayer", "ayah"] {
            XCTAssertTrue(app.buttons["lesson-\(lesson)"].exists, "The \(lesson) lamp is missing")
        }
        let wudu = app.buttons["lesson-wudu"]
        XCTAssertTrue(wudu.isHittable, "Learn should open at the next lesson")
        attachScreenshot(named: "learn")

        wudu.tap()
        XCTAssertTrue(app.staticTexts["lessonMissing"].waitForExistence(timeout: 10), "The lesson does not say that it downloads")
        XCTAssertTrue(app.buttons["lessonRetry"].exists, "There is no way to try again")
        attachScreenshot(named: "lesson-missing")
        app.buttons["lessonClose"].tap()
        XCTAssertTrue(wudu.waitForExistence(timeout: 10), "Closing did not go back to the climb")
        XCTAssertTrue(app.tabBars.buttons["Learn"].waitForExistence(timeout: 10), "The tab bar did not come back")
    }

    /// The wudu lesson with made-up words, from the lamp to the lit lamp.
    @MainActor
    func testAFilmedLessonLightsItsLamp() throws {
        let app = launchToLearn(["-FSFreshLessons", "-FSSampleLessons"])
        let lamp = app.buttons["lesson-wudu"]
        XCTAssertTrue(lamp.waitForExistence(timeout: 10))
        lamp.tap()

        let title = app.staticTexts["lessonStepTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The lesson did not open")
        XCTAssertEqual(title.label, "First step")
        attachScreenshot(named: "lesson-first-step")
        app.buttons["lessonPerson-female"].tap()
        app.buttons["lessonNext"].tap()

        let film = app.descendants(matching: .any)["lessonFilm"].firstMatch
        XCTAssertTrue(film.waitForExistence(timeout: 10))
        for _ in 0..<3 {
            film.tap()
            // The film takes one pour at a time.
            Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertEqual(film.value as? String, "3 of 3 times")
        attachScreenshot(named: "lesson-wash")
        app.buttons["lessonLookCloser"].tap()
        attachScreenshot(named: "lesson-close-up")

        app.buttons["lessonAllSteps"].tap()
        let last = app.buttons["lessonStep-2"]
        XCTAssertTrue(last.waitForExistence(timeout: 10), "The list of steps did not open")
        attachScreenshot(named: "lesson-steps")
        last.tap()
        XCTAssertTrue(app.buttons["lessonNext"].waitForExistence(timeout: 10))
        app.buttons["lessonNext"].tap()

        for place in 0..<3 {
            let card = app.buttons["lessonOrder-\(place)"]
            XCTAssertTrue(card.waitForExistence(timeout: 10), "Picture \(place) of the order game is missing")
            card.tap()
        }
        attachScreenshot(named: "lesson-order-game")
        tapWhenReady(app, "lessonGameNext")
        XCTAssertTrue(app.staticTexts["lessonEndTitle"].waitForExistence(timeout: 10), "The lesson has no end")
        attachScreenshot(named: "lesson-end")
        tapWhenReady(app, "lessonFinish")

        XCTAssertTrue(lamp.waitForExistence(timeout: 10), "The lesson did not close")
        let isLit = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Done"), object: lamp)
        XCTAssertEqual(XCTWaiter().wait(for: [isLit], timeout: 10), .completed, "The lamp did not light")
        attachScreenshot(named: "learn-one-lit")
    }

    /// The prayer lesson with made-up words: the ayahs are the app's own text, and each tap counts.
    @MainActor
    func testWhatToSayInALesson() throws {
        let app = launchToLearn(["-FSFreshLessons", "-FSSampleLessons"])
        let lamp = app.buttons["lesson-prayer"]
        app.scrollUntilHittable(lamp)
        lamp.tap()
        XCTAssertTrue(app.buttons["lessonNext"].waitForExistence(timeout: 10), "The lesson did not open")
        app.buttons["lessonNext"].tap()
        // Two ayahs, then a word.
        let firstLine = app.buttons["lessonLine-0"]
        XCTAssertTrue(firstLine.waitForExistence(timeout: 20), "The ayah is missing")
        XCTAssertTrue(app.buttons["lessonLine-2"].exists, "The word after the ayahs is missing")
        let pane = app.scrollViews["lessonPane"]
        var swipes = 0
        while !firstLine.isHittable && swipes < 6 {
            pane.swipeUp(velocity: .slow)
            swipes += 1
        }
        // Let the page come to rest, then take a line that is wholly in view.
        Thread.sleep(forTimeInterval: 1)
        let lines = (0...2).map { app.buttons["lessonLine-\($0)"] }
        let line = lines.first { $0.isHittable && pane.frame.contains($0.frame) } ?? firstLine
        line.tap()
        let said = expectation(for: NSPredicate(format: "value == %@", "Said"), evaluatedWith: line)
        wait(for: [said], timeout: 5)
        attachScreenshot(named: "lesson-what-to-say")
        app.buttons["lessonClose"].tap()
        XCTAssertTrue(app.buttons["lesson-prayer"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func launchToLearn(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "mihrab", "-FSFixedPhase", "isha"] + arguments
        app.launch()
        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "The Learn tab did not appear")
        learnTab.tap()
        XCTAssertTrue(app.buttons["lesson-wudu"].waitForExistence(timeout: 20), "The climb did not appear")
        return app
    }

    @MainActor
    private func tapWhenReady(_ app: XCUIApplication, _ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(identifier) is missing")
        app.scrollUntilHittable(button)
        button.tap()
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testMemorizeOpensFromLearn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()

        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "The Learn tab did not appear")
        learnTab.tap()

        let memorize = app.buttons["learnOpenMemorize"]
        XCTAssertTrue(memorize.waitForExistence(timeout: 20), "The Memorize button did not appear")
        var swipes = 0
        while !memorize.isHittable && swipes < 5 {
            app.swipeUp()
            swipes += 1
        }
        memorize.tap()
        let firstSura = app.buttons["memorizeSura-1"]
        XCTAssertTrue(firstSura.waitForExistence(timeout: 30), "The sura list did not load")
        firstSura.tap()
        let start = app.buttons["memorizeStart"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "Start button did not appear")
        start.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["memorizePracticeTitle"].waitForExistence(timeout: 15),
            "Practice screen did not appear"
        )
        XCTAssertTrue(app.buttons["memorizeKnown"].waitForExistence(timeout: 15), "Practice controls did not appear")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "memorize"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testDuasFromTheQuranShowWholeAyahs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()

        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 20), "The Learn tab did not appear")
        learnTab.tap()
        let duas = app.buttons["learnOpenDuas"]
        XCTAssertTrue(duas.waitForExistence(timeout: 20), "The Duas row did not appear")
        // The caption says these are verses, unlike "Duas and adhkar".
        let caption = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Verses of dua from the Quran"))
            .firstMatch
        XCTAssertTrue(caption.exists, "The Duas caption is missing")
        var swipes = 0
        while !duas.isHittable && swipes < 5 {
            app.swipeUp()
            swipes += 1
        }
        duas.tap()
        XCTAssertTrue(app.buttons["quranDuaOpen-0"].waitForExistence(timeout: 20), "The duas did not load")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "quran-duas"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
