import XCTest

final class MoreUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testMoreTabAndToolsScreenshots() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha"]
        app.launch()

        let moreTab = app.tabBars.buttons["You"]
        XCTAssertTrue(moreTab.waitForExistence(timeout: 20), "You tab button did not appear")
        moreTab.tap()

        let trackerTile = app.buttons["moreTile-tracker"]
        XCTAssertTrue(trackerTile.waitForExistence(timeout: 10), "More grid did not appear")
        XCTAssertTrue(todayTile(app).exists, "The wall has no tile for today")
        XCTAssertTrue(app.buttons["youMonthPrevious"].exists, "There is no way to earlier months")
        attachScreenshot(named: "more")
        for tool in ["preferences", "glossary", "sources", "give", "mosques", "halal", "themes", "ramadan"] {
            XCTAssertTrue(app.buttons["moreTile-\(tool)"].exists, "\(tool) is not on You any more")
        }

        openTool(app, tile: "moreTile-tracker", title: "trackerTitle", screenshot: "tracker")
        scrollToTrackerHistory(app)
        attachScreenshot(named: "tracker-history")
        goBack(app)

        openTool(app, tile: "moreTile-tasbih", title: "tasbihTitle", screenshot: nil)
        let reset = app.buttons["tasbihReset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 10), "Tasbih reset button did not appear")
        reset.tap()
        let counter = app.buttons["tasbihCounter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10), "Tasbih counter did not appear")
        waitForValue("0", on: counter)
        counter.tap()
        counter.tap()
        counter.tap()
        waitForValue("3", on: counter)
        XCTAssertEqual(counter.value as? String, "3")
        attachScreenshot(named: "tasbih")
        goBack(app)

        openTool(app, tile: "moreTile-zakat", title: "zakatTitle", screenshot: "zakat")
        goBack(app)

        openTool(app, tile: "moreTile-hijriCalendar", title: "hijriTitle", screenshot: "hijri-calendar")
        goBack(app)

        // The end of the list: the last tools and the calm support row.
        let support = app.buttons["supportRow"]
        XCTAssertTrue(support.waitForExistence(timeout: 10), "Support row did not appear")
        app.scrollUntilHittable(support)
        attachScreenshot(named: "more-lower")
    }

    /// A tile opens its day, a prayer marked there is a change on the wall, and the reading place under
    /// the shelves opens the reader.
    @MainActor
    func testATileOpensItsDayAndThePlaceOpensTheQuran() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSContinueSample", "-FSOpenTab", "you"]
        app.launch()

        let tile = todayTile(app)
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "Today's tile did not appear")
        let before = tile.label
        tile.tap()
        let fajr = app.buttons["dayEditor-fajr"]
        XCTAssertTrue(fajr.waitForExistence(timeout: 10), "The day did not open")
        attachScreenshot(named: "you-day")
        fajr.tap()
        app.buttons["dayEditorDone"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "The wall did not come back")
        let changed = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: tile)
        wait(for: [changed], timeout: 10)

        // Leave the day as it was found.
        tile.tap()
        XCTAssertTrue(fajr.waitForExistence(timeout: 10), "The day did not open again")
        fajr.tap()
        app.buttons["dayEditorDone"].tap()

        let place = app.buttons["youPlace"]
        XCTAssertTrue(place.waitForExistence(timeout: 10), "The reading place is missing")
        app.scrollUntilHittable(place)
        attachScreenshot(named: "you-lower")
        place.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "ayah-")).firstMatch
                .waitForExistence(timeout: 20),
            "The place did not open the reader"
        )
    }

    /// Days that can be marked are buttons, and only one of them is today.
    @MainActor
    private func todayTile(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'youDay-' AND label CONTAINS ', today,'")
        ).firstMatch
    }

    @MainActor
    private func openTool(_ app: XCUIApplication, tile identifier: String, title: String, screenshot: String?) {
        let tile = app.buttons[identifier]
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "\(identifier) did not appear")
        app.scrollUntilHittable(tile)
        tile.tap()
        let heading = app.descendants(matching: .any)[title]
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "\(title) did not appear")
        if let screenshot {
            attachScreenshot(named: screenshot)
        }
    }

    /// Swipes the tracker up until the month history is on screen, then once more so the
    /// whole month grid shows.
    @MainActor
    private func scrollToTrackerHistory(_ app: XCUIApplication) {
        let monthTitle = app.descendants(matching: .any)["historyMonthTitle"]
        XCTAssertTrue(monthTitle.waitForExistence(timeout: 10), "Tracker month history did not appear")
        var swipes = 0
        while !monthTitle.isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(monthTitle.isHittable, "Tracker month history is not on screen")
        app.swipeUp()
        XCTAssertTrue(monthTitle.waitForExistence(timeout: 5), "Tracker month history disappeared")
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 10), "Back button did not appear")
        back.tap()
        XCTAssertTrue(app.buttons["moreTile-tracker"].waitForExistence(timeout: 10), "Did not return to More")
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func waitForValue(_ value: String, on element: XCUIElement) {
        let predicate = NSPredicate(format: "value == %@", value)
        let valueMatches = expectation(for: predicate, evaluatedWith: element)
        wait(for: [valueMatches], timeout: 10)
    }
}

extension XCUIApplication {
    /// Brings a row of a tab's own long screen where a tap reaches it: whole, and clear of the bars.
    /// `isHittable` alone is not enough, a row half under the tab bar can say yes. It goes the way the
    /// row lies, so a row above works as well. Not for sheets: they cover the tab bar, and a swipe
    /// down closes them.
    @MainActor
    func scrollUntilHittable(_ element: XCUIElement, swipes limit: Int = 12) {
        let bar = tabBars.firstMatch
        for _ in 0..<limit {
            let foot = bar.exists ? bar.frame.minY : frame.maxY
            let row = element.exists ? element.frame : CGRect.zero
            if element.exists, row.maxY <= foot, element.isHittable { return }
            // A lazy list builds a row only near the screen; one that is not there yet lies further down.
            if !element.exists || row.midY > frame.midY {
                swipeUp(velocity: .slow)
            } else {
                swipeDown(velocity: .slow)
            }
        }
    }
}
