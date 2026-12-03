import XCTest

/// Round E3: the Tafsir sheet from the ayah toolbar, with fake tafsir data (`-FSFakeTafsir`).
final class TafsirUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTafsirSheetScreenshot() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSFakeTafsir"]
        app.launch()

        let quranTab = app.tabBars.buttons["Quran"]
        XCTAssertTrue(quranTab.waitForExistence(timeout: 20), "Quran tab button did not appear")
        quranTab.tap()

        let firstSura = app.buttons["suraRow-1"]
        XCTAssertTrue(firstSura.waitForExistence(timeout: 20), "The sura list did not load")
        firstSura.tap()

        let ayah = app.buttons["ayah-1"]
        XCTAssertTrue(ayah.waitForExistence(timeout: 20), "Ayah 1 did not appear")
        ayah.tap()

        // The Tafsir button sits on the bar, or inside More when the bar is full.
        let direct = app.buttons.matching(identifier: "toolbarTafsir").firstMatch
        if direct.waitForExistence(timeout: 5) {
            direct.tap()
        } else {
            let more = app.buttons.matching(identifier: "toolbarMore").firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 10), "The ayah toolbar has neither Tafsir nor More")
            more.tap()
            let inMenu = app.buttons.matching(identifier: "toolbarTafsir").firstMatch
            if inMenu.waitForExistence(timeout: 3) {
                inMenu.tap()
            } else {
                let labelled = app.buttons["Tafsir"].firstMatch
                XCTAssertTrue(labelled.waitForExistence(timeout: 5), "The More menu has no Tafsir item")
                labelled.tap()
            }
        }

        let sheet = app.descendants(matching: .any).matching(identifier: "tafsirSheet").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The Tafsir sheet did not open")

        // The fake answers at once; wait for the text so the screenshot shows loaded commentary.
        let text = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Sample commentary for testing."))
            .firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 15), "The tafsir did not load")
        let name = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Sample Tafsir One"))
            .firstMatch
        XCTAssertTrue(name.exists, "The tafsir name is missing")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "tafsirPicker").firstMatch.exists,
            "The tafsir picker is missing"
        )

        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "tafsir-sheet"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
