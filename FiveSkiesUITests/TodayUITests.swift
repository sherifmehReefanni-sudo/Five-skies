import XCTest

/// Today as five horizons: the present prayer open, the others closed, and the ground below Isha.
final class TodayUITests: XCTestCase {
    private let phases = ["fajr", "dhuhr", "asr", "maghrib", "isha"]
    private let names = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Screenshots

    @MainActor
    func testScreenshotOfEachSky() throws {
        for (phase, name) in zip(phases, names) {
            let app = launchApp(phase: phase)
            waitForOpen(name, in: app)
            XCTAssertFalse(app.buttons["tile-\(phase)"].exists, "The open prayer is not offered to open again")
            for other in phases where other != phase {
                XCTAssertTrue(app.buttons["tile-\(other)"].exists, "\(other) is missing while \(phase) is open")
            }
            attachScreenshot(named: "today-\(phase)")
            app.terminate()
        }
    }

    /// The same page by night (Mihrab). `today-mihrab` is Isha, as before.
    @MainActor
    func testScreenshotInMihrab() throws {
        for phase in phases {
            capture(
                ["-FSSkin", "mihrab", "-FSFixedPhase", phase],
                name: phase == "isha" ? "today-mihrab" : "today-mihrab-\(phase)"
            )
        }
    }

    /// Both pages at the largest text size: nothing is cut off, and the page scrolls.
    @MainActor
    func testScreenshotAtTheLargestTextSize() throws {
        for skin in ["mihrab", "iznik"] {
            capture(
                [
                    "-FSSkin", skin, "-FSFixedPhase", "asr",
                    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
                ],
                name: "today-largest-text-\(skin)",
                scrolls: true
            )
        }
    }

    // MARK: - Getting around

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

        // Today's tile leads to You.
        let tile = app.buttons["todayTile"]
        XCTAssertTrue(tile.exists, "Today's tile is missing")
        tile.tap()
        let title = app.descendants(matching: .any)["moreTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The You screen did not appear")
        app.terminate()
    }

    @MainActor
    func testTheGroundBelowIsha() throws {
        let app = launchApp(phase: "dhuhr")
        let more = app.buttons["todayMore"]
        XCTAssertTrue(more.waitForExistence(timeout: 20), "Nothing says that the page goes on")
        XCTAssertLessThan(more.frame.midY, app.tabBars.firstMatch.frame.minY, "Its title is hidden by the tab bar")
        more.tap()
        let tracker = app.buttons["trackerChips"]
        app.scrollUntilHittable(tracker)
        XCTAssertTrue(tracker.isHittable, "The tracker row cannot be reached")
        attachScreenshot(named: "today-more")
        app.terminate()
    }

    @MainActor
    func testContinueCardOpensTheReader() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSContinueSample"]
        app.launch()
        let card = app.buttons["continueCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "The continue row did not appear")
        app.scrollUntilHittable(card)
        attachScreenshot(named: "continue-card")
        card.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["readerTitle"].waitForExistence(timeout: 20)
                || app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ayah-'")).firstMatch.waitForExistence(timeout: 5),
            "The continue row did not open the reader"
        )
        app.terminate()
    }

    // MARK: - Opening and marking

    @MainActor
    func testTappingAndSwipingOpenAnotherPrayer() throws {
        let app = launchApp(phase: "dhuhr")
        waitForOpen("Dhuhr", in: app)
        app.buttons["tile-maghrib"].tap()
        waitForOpen("Maghrib", in: app)
        let sky = app.staticTexts["nextPrayerName"]
        let start = sky.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // To the right: back to Asr.
        start.press(forDuration: 0.02, thenDragTo: start.withOffset(CGVector(dx: 160, dy: 0)))
        waitForOpen("Asr", in: app)
        app.terminate()
    }

    @MainActor
    func testMarkingAPrayerInTheOpenHorizon() throws {
        let app = launchApp(phase: "dhuhr")
        setMark(false, on: "asr", in: app)
        let mark = app.buttons["todayMarkButton"]
        XCTAssertEqual(mark.label, "Mark Asr as prayed")
        mark.tap()
        waitForLabel("Unmark Asr as prayed", on: mark)
        mark.tap()
        waitForLabel("Mark Asr as prayed", on: mark)
        app.terminate()
    }

    @MainActor
    func testFiveOfFive() throws {
        let app = launchApp(phase: "isha")
        for prayer in phases { setMark(false, on: prayer, in: app) }
        for prayer in phases { setMark(true, on: prayer, in: app) }
        XCTAssertTrue(app.staticTexts["fiveOfFive"].waitForExistence(timeout: 10), "All five are marked and nothing says so")
        attachScreenshot(named: "today-five-of-five")
        app.buttons["fiveOfFiveClose"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.staticTexts["fiveOfFive"])
        wait(for: [gone], timeout: 10)
        for prayer in phases { setMark(false, on: prayer, in: app) }
        app.terminate()
    }

    // MARK: - Helpers

    /// Opens the prayer if it is closed, then brings its mark to `isOn`.
    @MainActor
    private func setMark(_ isOn: Bool, on prayer: String, in app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20), "Today did not appear")
        let closed = app.buttons["tile-\(prayer)"]
        if closed.exists { closed.tap() }
        let name = prayer.capitalized
        waitForOpen(name, in: app)
        let mark = app.buttons["todayMarkButton"]
        guard mark.label.hasPrefix("Unmark") != isOn else { return }
        mark.tap()
        if isOn, app.staticTexts["fiveOfFive"].waitForExistence(timeout: 1) { return }
        waitForLabel("\(isOn ? "Unmark" : "Mark") \(name) as prayed", on: mark)
    }

    @MainActor
    private func capture(_ arguments: [String], name: String, scrolls: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20), "Today did not appear for \(name)")
        attachScreenshot(named: name)
        if scrolls {
            app.swipeUp()
            attachScreenshot(named: "\(name)-lower")
        }
        app.terminate()
    }

    @MainActor
    private func launchApp(phase: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", phase]
        app.launch()
        return app
    }

    @MainActor
    private func waitForOpen(_ name: String, in app: XCUIApplication) {
        let open = app.staticTexts["nextPrayerName"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), "Today did not appear")
        waitForLabel(name, on: open)
    }

    @MainActor
    private func waitForLabel(_ label: String, on element: XCUIElement) {
        let predicate = NSPredicate(format: "label == %@", label)
        let labelMatches = expectation(for: predicate, evaluatedWith: element)
        wait(for: [labelMatches], timeout: 10)
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
