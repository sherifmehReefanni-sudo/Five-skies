import XCTest

/// The first-run flow in screenshot mode: every page captured, then Today.
/// `-FSShowOnboarding` shows the flow and makes every button only move on, so no permission is asked.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchFlow() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSShowOnboarding"]
        app.launch()
        return app
    }

    @MainActor
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    @MainActor
    func testFirstRunFlowPagesThenToday() throws {
        let app = launchFlow()
        for number in 1...4 {
            XCTAssertTrue(
                app.staticTexts["onboardingTitle-\(number)"].waitForExistence(timeout: 20),
                "Onboarding page \(number) did not appear"
            )
            XCTAssertTrue(app.buttons["onboardingSkip"].exists, "Skip is missing on page \(number)")
            // Let the first page settle before the capture.
            Thread.sleep(forTimeInterval: number == 1 ? 1.0 : 0.3)
            screenshot("onboarding-\(number)")
            // "Not now" stands beside the button only where something is asked.
            XCTAssertEqual(app.buttons["onboardingNotNow"].exists, number == 2 || number == 3, "Not now on page \(number)")
            if number == 4 {
                let star = app.buttons["onboardingPractice"]
                XCTAssertTrue(star.waitForExistence(timeout: 5), "The practice star is missing")
                XCTAssertEqual(star.label, "Mark the practice prayer")
                star.tap()
                XCTAssertTrue(
                    app.buttons["Unmark the practice prayer"].waitForExistence(timeout: 5), "The practice star did not fill")
                Thread.sleep(forTimeInterval: 0.3)
                screenshot("onboarding-4-practised")
            }
            let button = app.buttons[number == 4 ? "onboardingDone" : "onboardingNext"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Primary button missing on page \(number)")
            button.tap()
        }
        XCTAssertTrue(waitUntilGone(app.buttons["onboardingDone"], timeout: 10), "Onboarding did not close")
        XCTAssertTrue(
            app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20),
            "Today did not appear after onboarding"
        )
    }

    @MainActor
    func testSkipOpensToday() throws {
        let app = launchFlow()
        XCTAssertTrue(app.staticTexts["onboardingTitle-1"].waitForExistence(timeout: 20))
        let next = app.buttons["onboardingNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["onboardingTitle-2"].waitForExistence(timeout: 5))
        app.buttons["onboardingSkip"].tap()
        XCTAssertTrue(waitUntilGone(app.buttons["onboardingSkip"], timeout: 10), "Skip did not close onboarding")
        XCTAssertTrue(app.staticTexts["nextPrayerName"].waitForExistence(timeout: 20))
    }

    /// The buttons stay on the screen and the words can be scrolled to at the largest text size.
    @MainActor
    func testTheLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-FSSkin", "mihrab", "-FSFixedPhase", "isha", "-FSShowOnboarding",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        for number in 1...4 {
            XCTAssertTrue(app.staticTexts["onboardingTitle-\(number)"].waitForExistence(timeout: 20))
            let button = app.buttons[number == 4 ? "onboardingDone" : "onboardingNext"]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            XCTAssertTrue(button.isHittable, "The button is off the screen on page \(number)")
            XCTAssertTrue(app.buttons["onboardingSkip"].isHittable, "Skip is off the screen on page \(number)")
            Thread.sleep(forTimeInterval: 0.3)
            screenshot("onboarding-largest-text-\(number)")
            button.tap()
        }
        XCTAssertTrue(waitUntilGone(app.buttons["onboardingDone"], timeout: 10), "Onboarding did not close")
    }
}
