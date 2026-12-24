import SwiftUI
import XCTest
@testable import FiveSkies

/// The You tab (wall, shelves, words), the ground of plain pages and the pictures on Themes. Pure
/// logic and values only.
final class YouLookTests: XCTestCase {
    private var calculator: StreakCalculator {
        StreakCalculator(timeZone: TimeZone(secondsFromGMT: 0) ?? .current)
    }

    private func makeHistory(_ days: [String: Set<Prayer>], pauses: [TrackerPause] = []) -> TrackerHistory {
        TrackerHistory(days: days, pauses: pauses, calculator: calculator, locale: Locale(identifier: "en_US"))
    }

    private func date(_ key: String) throws -> Date {
        try XCTUnwrap(calculator.date(fromKey: key))
    }

    // MARK: - The wall

    func testTheWallHasOnePlaceForEachDayInWeeksOfSeven() throws {
        let history = makeHistory([:])
        for key in ["2026-02-01", "2026-12-01", "2027-02-01", "2024-02-01"] {
            let month = history.month(startingAt: try date(key))
            let weeks = YouWallLayout.weeks(of: month)
            XCTAssertTrue(weeks.allSatisfy { $0.count == 7 }, key)
            XCTAssertEqual(weeks.flatMap { $0 }.compactMap { $0 }, Array(month.dates.indices), key)
            XCTAssertEqual(weeks.first?.firstIndex { $0 != nil }, month.leadingBlanks, key)
        }
        // December 2026 starts on a Tuesday: two empty places in a week that starts on Sunday.
        XCTAssertEqual(history.month(startingAt: try date("2026-12-01")).leadingBlanks, 2)
    }

    func testOnlyAClearSidewaysDragTurnsTheMonth() {
        XCTAssertEqual(YouWallLayout.turn(for: CGSize(width: 90, height: 10)), 1, "To the right: an earlier month")
        XCTAssertEqual(YouWallLayout.turn(for: CGSize(width: -90, height: 10)), -1)
        XCTAssertEqual(YouWallLayout.turn(for: CGSize(width: 40, height: 0)), 0, "Too short")
        XCTAssertEqual(YouWallLayout.turn(for: CGSize(width: 90, height: 80)), 0, "Scrolling")
        XCTAssertEqual(YouWallLayout.turn(for: CGSize(width: 0, height: 300)), 0)
    }

    func testADayIsReadOutTheSameWayEverywhere() throws {
        let pause = TrackerPause(reason: .travel, startKey: "2026-12-10", endKey: "2026-12-26")
        let history = makeHistory(
            ["2026-12-05": [.fajr, .isha], "2026-12-06": Set(Prayer.allCases), "2026-12-11": [.asr]],
            pauses: [pause]
        )
        let today = try date("2026-12-20")
        func spoken(_ key: String, isToday: Bool = false) throws -> String {
            TrackerDayText.spoken(name: key, status: history.status(for: try date(key), today: today), isToday: isToday)
        }
        XCTAssertEqual(try spoken("2026-12-04"), "2026-12-04, not started")
        XCTAssertEqual(try spoken("2026-12-05"), "2026-12-05, 2 of 5 marked")
        XCTAssertEqual(try spoken("2026-12-06"), "2026-12-06, all five marked")
        XCTAssertEqual(try spoken("2026-12-07"), "2026-12-07, not marked")
        XCTAssertEqual(try spoken("2026-12-11"), "2026-12-11, paused, 1 of 5 marked")
        XCTAssertEqual(try spoken("2026-12-20", isToday: true), "2026-12-20, today, paused")
        XCTAssertEqual(try spoken("2026-12-25"), "2026-12-25, pause planned")
        XCTAssertEqual(try spoken("2026-12-28"), "2026-12-28, upcoming")
        XCTAssertEqual(
            TrackerDayText.spoken(name: "A", status: history.status(for: try date("2026-12-06"), today: today), hasFast: true),
            "A, all five marked, fast logged"
        )
    }

    func testTheReadingPlaceIsNamed() {
        let reading = ContinueEntry(kind: .reading, sura: 2, ayah: 45, reciterName: nil, date: Date())
        let listening = ContinueEntry(kind: .listening, sura: 36, ayah: nil, reciterName: "Reciter One", date: Date())
        XCTAssertEqual(YouText.place(for: reading, suraName: "Al-Baqara"), "Reading: Al-Baqara, ayah 45")
        XCTAssertEqual(YouText.place(for: reading, suraName: nil), "Reading: Surah 2, ayah 45")
        XCTAssertEqual(YouText.place(for: listening, suraName: nil), "Listening: Surah 36")
    }

    // MARK: - The shelves

    /// Voice Control hears the name that is seen, VoiceOver says the full one.
    func testAShelfNameIsPartOfTheFullName() {
        for tool in MoreTool.allCases {
            XCTAssertTrue(tool.title.lowercased().contains(tool.shortTitle.lowercased()), tool.rawValue)
            XCTAssertLessThanOrEqual(tool.shortTitle.count, tool.title.count)
        }
    }

    func testTheHorizonsStandWhereTheShelvesAreAndScrollWithThem() {
        let stage = WorldStage(width: 393, height: 852, topInset: 103, bottomInset: 83, phase: .dhuhr, isDayGround: true)
        let shot = WorldShot.you(stage, shelves: (first: 533, second: 713))
        XCTAssertEqual(shot.numbers.top(3), 533)
        XCTAssertEqual(shot.numbers.top(4), 713)
        let scrolled = shot.applyingScroll(200, to: shot.numbers)
        XCTAssertEqual(scrolled.top(3), 333)
        XCTAssertEqual(scrolled.top(4), 513)
        XCTAssertEqual(scrolled.top(2), shot.numbers.top(2), "The night above stays")
        XCTAssertEqual(scrolled[WorldNumbers.Slot.lantern], 0)
    }

    func testWordsReadOnTheShelves() {
        let stage = WorldStage(width: 393, height: 852, topInset: 103, bottomInset: 83, phase: .isha, isDayGround: false)
        let numbers = WorldShot.you(stage, shelves: (first: 533, second: 713)).numbers
        func color(_ band: Int, _ stop: Int) -> UInt32 {
            let base = band * WorldNumbers.bandStride + 3 + stop * 3
            return (0..<3).reduce(UInt32(0)) { ($0 << 8) | UInt32((numbers[base + $1] * 255).rounded()) }
        }
        for band in [3, 4] {
            for stop in 0..<3 {
                // White on the dark capsules (`FSColor.onSkyFill`).
                let capsule = FSContrast.blend(0x140A28, over: color(band, stop), opacity: 0.36)
                XCTAssertGreaterThanOrEqual(FSContrast.ratio(0xFFFFFF, capsule), 4.5, "\(band) \(stop)")
            }
            // The title of a shelf, on its upper part.
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(0xFFFFFF, color(band, 0)), 4.5)
        }
        // The rows stand on the blue: small words at 90 percent white (`FSColor.onSkySecondary`).
        for stop in 0..<3 {
            let words = FSContrast.blend(0xFFFFFF, over: color(4, stop), opacity: 0.9)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(words, color(4, stop)), 4.5, "\(stop)")
        }
    }

    // MARK: - The ground of plain pages

    func testAPageThatIsAlwaysLightNeverShowsANightSky() {
        for phase in Prayer.allCases {
            XCTAssertTrue(WorldSky.isDay(FSGroundSky.hour(phase: phase, isDark: false)), phase.rawValue)
            XCTAssertFalse(WorldSky.isDay(FSGroundSky.hour(phase: phase, isDark: true)), phase.rawValue)
        }
        XCTAssertEqual(FSGroundSky.hour(phase: .asr, isDark: false), .asr)
        XCTAssertEqual(FSGroundSky.hour(phase: .maghrib, isDark: true), .maghrib)
    }

    /// Titles, back buttons and lists all pass over the strip.
    func testEveryInkReadsOnTheStripOfSky() {
        for skin in FSSkin.allCases {
            let palette = skin.palette
            let inks = [palette.text, palette.secondary, palette.accent, palette.accentSmallText, palette.error, palette.done]
            for phase in Prayer.allCases {
                let wash = FSGroundSky.wash(phase: phase, isDark: skin.isDark)
                for surface in [wash.top, wash.foot] {
                    for ink in inks {
                        XCTAssertGreaterThanOrEqual(
                            FSContrast.ratio(ink, surface), FSContrast.minimumForText, "\(skin.rawValue) \(phase.rawValue)"
                        )
                    }
                }
            }
        }
    }

    func testTheHorizonStaysAboveTheTitle() {
        // The title starts right under the bar.
        XCTAssertEqual(FSGroundSky.foot(topInset: 103), 89)
        XCTAssertLessThan(FSGroundSky.foot(topInset: 64), 64)
        XCTAssertEqual(FSGroundSky.foot(topInset: 0), 0, "No strip on a sheet without a bar")
        let frame = CGRect(x: 0, y: 0, width: 393, height: 111)
        let strip = FSHorizonSky(bend: 22).path(in: frame)
        XCTAssertTrue(strip.contains(CGPoint(x: 393.0 / 2, y: 86)))
        XCTAssertFalse(strip.contains(CGPoint(x: 393.0 / 2, y: 92)), "Highest in the middle")
        XCTAssertTrue(strip.contains(CGPoint(x: 3, y: 104)), "Lower at the sides")
    }

    // MARK: - Themes

    func testThePicturesShowTheDayAndTheNight() {
        let day = ThemePreview.numbers(for: .iznik), night = ThemePreview.numbers(for: .mihrab)
        XCTAssertNotEqual(day, night)
        XCTAssertEqual(day[WorldNumbers.Slot.sunBand], 1, "Midday")
        XCTAssertEqual(night[WorldNumbers.Slot.sunBand], 4, "Night")
        XCTAssertGreaterThan(night[WorldNumbers.Slot.moon], 0)
        XCTAssertEqual(day[WorldNumbers.Slot.lantern], 0)
    }

    func testTheWordsArePlain() {
        let texts = [
            ThemeText.appearanceNote, ThemeText.skyNote, ThemeText.wallpaperNote,
            YouText.lead(isPaused: true), YouText.lead(isPaused: false),
            YouText.hint(hasTracked: true), YouText.hint(hasTracked: false)
        ]
        for text in texts {
            XCTAssertFalse(text.contains("\u{2014}"), text)
            for judging in ["missed", "should", "must"] {
                XCTAssertFalse(text.lowercased().contains(judging), text)
            }
        }
    }
}
