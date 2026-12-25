import SwiftUI
import XCTest
@testable import FiveSkies

/// The still sky of wallpapers and share cards.
final class WorldStillTests: XCTestCase {
    func testTheNextTwoPrayersFollowRoundIntoTheNextDay() {
        XCTAssertEqual(WorldStill.coming(after: .fajr), [.dhuhr, .asr])
        XCTAssertEqual(WorldStill.coming(after: .maghrib), [.isha, .fajr])
        XCTAssertEqual(WorldStill.coming(after: .isha), [.fajr, .dhuhr])
    }

    func testTheAppsNameReadsOnTheLowestHorizon() {
        for prayer in Prayer.allCases {
            let sky = WorldSky.of(WorldStill.coming(after: prayer)[1])
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(WorldStill.footInk(for: prayer), sky.gradient.middle), 4.5, "\(prayer)")
        }
    }

    func testTheStarsAreTheSameEveryTimeAndInsideThePicture() {
        let size = CGSize(width: 430, height: 760)
        let stars = WorldStill.stars(in: size)
        XCTAssertEqual(stars, WorldStill.stars(in: size))
        XCTAssertTrue(stars.allSatisfy { $0.midX >= 0 && $0.midX <= size.width && $0.midY >= 0 && $0.midY <= size.height })
    }

    @MainActor
    func testAWallpaperRendersAtItsPixelSize() throws {
        let image = try XCTUnwrap(SkyImageRenderer.render(ThemeWallpaper.sunset.sky, pixels: ThemeWallpaper.pixelSize))
        XCTAssertEqual(image.size.width * image.scale, ThemeWallpaper.pixelSize.width)
        XCTAssertEqual(image.size.height * image.scale, ThemeWallpaper.pixelSize.height)
    }
}
