import XCTest

/// Pictures of the Home Screen widgets through the day ("widgets-skies"), and without the picture,
/// without a place, without times and at a large text size ("widgets-states").
final class WidgetLookUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScreenshotsOfTheSkiesAndStates() throws {
        capture(page: "skies", section: "widgetGallerySkies", name: "widgets-skies")
        capture(page: "states", section: "widgetGalleryStates", name: "widgets-states")
    }

    @MainActor
    private func capture(page: String, section: String, name: String) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-FSSkin", "iznik", "-FSFixedPhase", "maghrib", "-FSWidgetGallery", "-FSWidgetGalleryPage", page
        ]
        app.launch()
        XCTAssertTrue(
            app.descendants(matching: .any)[section].waitForExistence(timeout: 20),
            "Section \(section) did not appear"
        )
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }
}
