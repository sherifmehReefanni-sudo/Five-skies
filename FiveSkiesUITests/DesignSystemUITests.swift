import XCTest

/// The component gallery (owner only) in both skins, for the screenshots.
final class DesignSystemUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testGalleryIznik() throws {
        let app = openGallery(skin: "iznik")
        attachScreenshot(named: "gallery-iznik")

        // The light status bar comes and goes, and the clear window behind it takes no touches.
        let toggle = app.switches["galleryStatusBar"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "The status bar switch is missing")
        captureWhileScrolling(app, to: toggle, name: "gallery-iznik")
        flip(toggle)
        XCTAssertEqual(toggle.value as? String, "1", "The status bar switch did not turn on")
        attachScreenshot(named: "gallery-light-status-bar")
        flip(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "A touch did not reach the app under the light status bar")
    }

    @MainActor
    func testGalleryMihrab() throws {
        let app = openGallery(skin: "mihrab")
        attachScreenshot(named: "gallery-mihrab")
        let toggle = app.switches["galleryStatusBar"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "The status bar switch is missing")
        captureWhileScrolling(app, to: toggle, name: "gallery-mihrab")
    }

    /// The largest text size, where rows and heroes have to wrap instead of cutting words off.
    @MainActor
    func testGalleryAndYouAtTheLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSOpenTab", "you",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        XCTAssertTrue(app.buttons["youHeroPrayers"].waitForExistence(timeout: 20), "You did not appear")
        attachScreenshot(named: "you-largest-text")
        app.swipeUp()
        attachScreenshot(named: "you-largest-text-2")
    }

    @MainActor
    private func openGallery(skin: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", skin, "-FSFixedPhase", "isha", "-FSOpenTab", "you", "-FSGallery"]
        app.launch()
        let title = app.descendants(matching: .any)["galleryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "The gallery did not open")
        return app
    }

    /// One picture per screenful on the way down: `<name>-2`, `<name>-3` and so on.
    @MainActor
    private func captureWhileScrolling(_ app: XCUIApplication, to last: XCUIElement, name: String) {
        var page = 2
        while !last.isHittable, page < 9 {
            app.swipeUp(velocity: .slow)
            attachScreenshot(named: "\(name)-\(page)")
            page += 1
        }
        XCTAssertTrue(last.isHittable, "The end of the gallery was not reached")
    }

    /// A tap in the middle of a labelled switch lands on its words, so this taps the switch itself.
    @MainActor
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
