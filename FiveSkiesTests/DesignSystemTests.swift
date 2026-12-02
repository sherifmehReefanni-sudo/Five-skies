import XCTest
@testable import FiveSkies

final class DesignSystemTests: XCTestCase {
    // MARK: - Contrast maths

    func testContrastRatioOfBlackAndWhite() {
        XCTAssertEqual(FSContrast.ratio(0x000000, 0xFFFFFF), 21, accuracy: 0.001)
        XCTAssertEqual(FSContrast.ratio(0xFFFFFF, 0x000000), 21, accuracy: 0.001)
        XCTAssertEqual(FSContrast.ratio(0x336699, 0x336699), 1, accuracy: 0.001)
    }

    func testLuminanceEnds() {
        XCTAssertEqual(FSContrast.luminance(0x000000), 0, accuracy: 0.0001)
        XCTAssertEqual(FSContrast.luminance(0xFFFFFF), 1, accuracy: 0.0001)
        // A known value: mid grey 0x777777 is about 4.48 to 1 on white, just under the bar.
        XCTAssertEqual(FSContrast.ratio(0x777777, 0xFFFFFF), 4.48, accuracy: 0.01)
    }

    // MARK: - Tokens

    func testPaletteValuesFromTheBrief() {
        let mihrab = FSSkin.mihrab.palette
        XCTAssertEqual(mihrab.ground, 0x0A0F24)
        XCTAssertEqual(mihrab.panel, 0x111838)
        XCTAssertEqual(mihrab.text, 0xF4EFE3)
        XCTAssertEqual(mihrab.secondary, 0xB9B3A2)
        XCTAssertEqual(mihrab.accent, 0xE3C27A)

        let iznik = FSSkin.iznik.palette
        XCTAssertEqual(iznik.ground, 0xF7F9FC)
        XCTAssertEqual(iznik.text, 0x0F1B3D)
        XCTAssertEqual(iznik.secondary, 0x4E5B7A)
        XCTAssertEqual(iznik.accent, 0x1F3FA8)
        XCTAssertEqual(iznik.accentSmallText, 0x076E6E)
        XCTAssertEqual(iznik.accentBright, 0x39C6C6)
        XCTAssertEqual(iznik.hairline, 0xD5DCEA)
    }

    func testTextTokensMeetContrastOnGroundAndPanelInBothSkins() {
        for skin in FSSkin.allCases {
            let palette = skin.palette
            let textTokens: [(String, UInt32)] = [
                ("text", palette.text),
                ("secondary", palette.secondary),
                ("accent", palette.accent),
                ("accentSmallText", palette.accentSmallText),
                ("arabicText", palette.arabicText),
                ("error", palette.error)
            ]
            let surfaces: [(String, UInt32)] = [("ground", palette.ground), ("panel", palette.panel)]
            for (tokenName, token) in textTokens {
                for (surfaceName, surface) in surfaces {
                    let ratio = FSContrast.ratio(token, surface)
                    XCTAssertGreaterThanOrEqual(
                        ratio,
                        FSContrast.minimumForText,
                        "\(skin.rawValue): \(tokenName) on \(surfaceName) is \(ratio)"
                    )
                }
            }
        }
    }

    func testEmphasisedRowAndAccentFillsMeetContrast() {
        for skin in FSSkin.allCases {
            let palette = skin.palette
            // The next prayer row: accent text on the emphasis fill.
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(palette.accent, palette.emphasisFill), 4.5, skin.rawValue)
            // Buttons: text on the accent fill.
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(palette.onAccent, palette.accent), 4.5, skin.rawValue)
            // The check mark on its fill is a graphic: 3 to 1 is the bar.
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(palette.onSuccess, palette.success), 3, skin.rawValue)
        }
    }

    func testMihrabIsDarkAndIznikIsLight() {
        XCTAssertTrue(FSSkin.mihrab.isDark)
        XCTAssertFalse(FSSkin.iznik.isDark)
        XCTAssertLessThan(FSContrast.luminance(FSSkin.mihrab.palette.ground), 0.05)
        XCTAssertGreaterThan(FSContrast.luminance(FSSkin.iznik.palette.ground), 0.9)
    }

    // MARK: - Appearance

    func testAppearanceResolvesToSkin() {
        XCTAssertEqual(FSAppearance.defaultAppearance, .auto)
        XCTAssertEqual(FSAppearance.auto.skin(systemIsDark: true), .mihrab)
        XCTAssertEqual(FSAppearance.auto.skin(systemIsDark: false), .iznik)
        XCTAssertEqual(FSAppearance.light.skin(systemIsDark: true), .iznik)
        XCTAssertEqual(FSAppearance.dark.skin(systemIsDark: false), .mihrab)
    }

    func testAppearanceLabels() {
        XCTAssertEqual(FSAppearance.auto.label, "Auto: follows your iPhone")
        XCTAssertEqual(FSAppearance.light.label, "Light: Iznik")
        XCTAssertEqual(FSAppearance.dark.label, "Dark: Mihrab")
        XCTAssertEqual(FSAppearance.allCases.map { $0.rawValue }, ["auto", "light", "dark"])
    }

    func testLaunchArgumentPicksTheSkin() {
        XCTAssertEqual(FSSkin.launchSkin(in: ["app", "-FSSkin", "iznik"]), .iznik)
        XCTAssertEqual(FSSkin.launchSkin(in: ["app", "-FSSkin", "MIHRAB"]), .mihrab)
        XCTAssertNil(FSSkin.launchSkin(in: ["app", "-FSSkin"]))
        XCTAssertNil(FSSkin.launchSkin(in: ["app", "-FSSkin", "other"]))
        XCTAssertNil(FSSkin.launchSkin(in: ["app"]))
        // The argument wins over the stored choice and the iPhone setting.
        XCTAssertEqual(
            FSSkin.effective(appearance: .dark, systemIsDark: true, arguments: ["-FSSkin", "iznik"]),
            .iznik
        )
        XCTAssertEqual(FSSkin.effective(appearance: .auto, systemIsDark: true, arguments: []), .mihrab)
        XCTAssertEqual(FSSkin.effective(appearance: .light, systemIsDark: true, arguments: []), .iznik)
    }

    func testAppearanceStoreRoundTrip() throws {
        let suite = "DesignSystemTests.appearance"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let store = FSAppearanceStore(defaults: defaults)
        XCTAssertEqual(store.appearance, .auto)
        store.setAppearance(.light)
        XCTAssertEqual(store.appearance, .light)
        defaults.set("nonsense", forKey: FSAppearance.storageKey)
        XCTAssertEqual(store.appearance, .auto)
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: - Scales and ornament layout

    func testRadiusAndPaddingScalesHaveThreeRisingSteps() {
        XCTAssertLessThan(FSRadius.small, FSRadius.medium)
        XCTAssertLessThan(FSRadius.medium, FSRadius.large)
        XCTAssertLessThan(FSCardPadding.compact, FSCardPadding.regular)
        XCTAssertLessThan(FSCardPadding.regular, FSCardPadding.roomy)
    }

    func testTileLayoutFillsTheWidthWithWholeTiles() {
        XCTAssertEqual(FSTileLayout.count(width: 390, target: 26), 15)
        XCTAssertEqual(FSTileLayout.tileWidth(width: 390, target: 26), 26, accuracy: 0.001)
        XCTAssertEqual(FSTileLayout.count(width: 10, target: 26), 1)
        XCTAssertEqual(FSTileLayout.count(width: 0, target: 26), 0)
        XCTAssertEqual(FSTileLayout.tileWidth(width: 0, target: 26), 0)
        XCTAssertEqual(FSTileLayout.count(width: 100, target: 0), 0)
    }

    func testDisplayFontNamesPerSkin() {
        XCTAssertEqual(FSFont.candidateNames(for: .mihrab).first, "CormorantGaramond-SemiBold")
        XCTAssertEqual(FSFont.candidateNames(for: .iznik).first, "ElMessiri-Bold")
    }
}
