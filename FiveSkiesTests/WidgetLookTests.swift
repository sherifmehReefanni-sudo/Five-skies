import XCTest
@testable import FiveSkies

/// What the Home Screen widgets show, and that all of it fits on every iPhone and at every text size.
final class WidgetLookTests: XCTestCase {
    /// The widget sizes of iPhones from 320 to 440 points wide.
    private let sizes: [(WidgetLook.Kind, Double, Double)] = [
        (.small, 141, 141), (.small, 148, 148), (.small, 155, 155), (.small, 158, 158), (.small, 170, 170), (.small, 176, 176),
        (.medium, 292, 141), (.medium, 321, 148), (.medium, 329, 155), (.medium, 338, 158), (.medium, 364, 170), (.medium, 372, 176),
        (.large, 292, 311), (.large, 321, 324), (.large, 329, 345), (.large, 338, 354), (.large, 364, 382), (.large, 372, 390)
    ]
    private let textFactors: [Double] = [0.8, 1, 1.12, 1.24, 1.35, 1.65, 2.4, 3.1]

    private func day() throws -> PrayerDay {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 15)))
        func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
        return PrayerDay(
            fajr: at(5.5), sunrise: at(7), dhuhr: at(12.25), asr: at(15.5), maghrib: at(18), isha: at(19.25), tomorrowFajr: at(29.5))
    }

    private func entry(at date: Date, isFallback: Bool = false) throws -> PrayerWidgetEntry {
        let day = try day()
        let rows = PrayerWidgetTimeline.rows(for: day)
        return PrayerWidgetEntry(
            date: date,
            timeZone: try XCTUnwrap(TimeZone(identifier: "UTC")),
            isFallback: isFallback,
            rows: rows,
            next: day.nextPrayer(after: date),
            previousStart: Prayer.allCases.map { day.time(of: $0) }.last { $0 <= date } ?? day.fajr,
            phase: day.skyPhase(at: date),
            currentPeriodName: day.currentPeriodName(at: date),
            current: PrayerWidgetTimeline.currentPrayer(in: rows, at: date)
        )
    }

    /// One moment in each prayer, and one in the morning.
    private func entries() throws -> [PrayerWidgetEntry] {
        let day = try day()
        let moments = Prayer.allCases.map { day.time(of: $0).addingTimeInterval(600) } + [day.sunrise.addingTimeInterval(600)]
        return try moments.flatMap { [try entry(at: $0), try entry(at: $0, isFallback: true)] }
    }

    private func everyLook(_ check: (WidgetLook, String) -> Void) throws {
        for entry in try entries() {
            for (kind, width, height) in sizes {
                for factor in textFactors {
                    let look = WidgetLook(entry: entry, kind: kind, width: width, height: height, textFactor: factor)
                    let name = look.scene.horizons[look.scene.open].prayer.displayName
                    check(look, "\(kind) \(width) x \(height), \(name), text \(factor)\(entry.isFallback ? ", no place" : "")")
                }
            }
        }
    }

    // MARK: - What is shown

    func testTheOpenPrayerIsTheOneWhoseTimeItIsNotTheSky() throws {
        let day = try day()
        let evening = try entry(at: day.maghrib.addingTimeInterval(-20 * 60))
        XCTAssertEqual(evening.phase, .maghrib, "the sky has already turned")
        for kind in WidgetLook.Kind.allCases {
            let scene = WidgetLook(entry: evening, kind: kind, width: 170, height: 170, textFactor: 1).scene
            XCTAssertEqual(scene.horizons[scene.open].prayer, .asr, "\(kind)")
            XCTAssertTrue(scene.isNow)
        }
    }

    func testInTheMorningTheNextPrayerIsOpenAndSaidToComeStill() throws {
        let scene = WidgetScene(entry: try entry(at: try day().sunrise.addingTimeInterval(60)), coming: 1)
        XCTAssertEqual(scene.horizons.map(\.prayer), [.dhuhr, .asr])
        XCTAssertFalse(scene.isNow)
        let all = WidgetScene(entry: try entry(at: try day().sunrise.addingTimeInterval(60)))
        XCTAssertEqual(all.open, 1)
    }

    func testAfterIshaTheNextHorizonIsTomorrowsFajr() throws {
        let day = try day()
        let scene = WidgetScene(entry: try entry(at: day.isha.addingTimeInterval(60)), coming: 2)
        XCTAssertEqual(scene.horizons.map(\.prayer), [.isha, .fajr])
        XCTAssertEqual(scene.horizons.last?.time, day.tomorrowFajr)
        XCTAssertNil(scene.horizons.last?.end)
    }

    func testTheNextHorizonIsAlwaysTheOneTheCountdownRunsTo() throws {
        for entry in try entries() {
            let scene = WidgetScene(entry: entry, coming: 1)
            let index = scene.isNow ? 1 : 0
            XCTAssertEqual(scene.horizons[index].time, entry.next.time)
            XCTAssertEqual(scene.horizons[index].prayer, entry.next.prayer)
        }
    }

    func testMediumAndLargeShowTheWholeDayAndLargeTextShowsFewer() throws {
        let entry = try entry(at: try day().dhuhr.addingTimeInterval(60))
        for kind in [WidgetLook.Kind.medium, .large] {
            let usual = WidgetLook(entry: entry, kind: kind, width: 338, height: kind == .medium ? 158 : 354, textFactor: 1)
            XCTAssertEqual(usual.scene.horizons.map(\.prayer), Prayer.allCases)
            XCTAssertTrue(usual.rowsShowEnd, "\(kind)")
            let large = WidgetLook(entry: entry, kind: kind, width: 338, height: kind == .medium ? 158 : 354, textFactor: 2)
            XCTAssertGreaterThan(large.rowTimeSize, usual.rowTimeSize * 1.2)
            if kind == .medium {
                XCTAssertEqual(large.scene.horizons.map(\.prayer), [.dhuhr, .asr, .maghrib])
            }
        }
    }

    func testLargerTextNeverMakesTheTimesSmaller() throws {
        for entry in try entries() {
            for (kind, width, height) in sizes {
                let looks = textFactors.map { WidgetLook(entry: entry, kind: kind, width: width, height: height, textFactor: $0) }
                for (small, large) in zip(looks, looks.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(large.timeSize, small.timeSize, "\(kind) \(width)")
                    XCTAssertGreaterThanOrEqual(large.rowTimeSize, small.rowTimeSize - 0.5, "\(kind) \(width)")
                }
            }
        }
    }

    func testMadeUpTimesAreMarked() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let entry = PrayerWidgetEntry.placeholder(at: try day().dhuhr, timeZone: zone)
        XCTAssertFalse(entry.hasTimes)
        XCTAssertEqual(PrayerWidgetText.inline(entry), PrayerWidgetText.noTimes)
        let real = try XCTUnwrap(PrayerWidgetTimeline.entry(at: try day().dhuhr, config: .fallback))
        XCTAssertTrue(real.hasTimes)
    }

    func testTheCountdownIsAlwaysShown() throws {
        try everyLook { look, name in
            if look.kind != .small || !look.scene.isNow {
                XCTAssertTrue(look.lines.contains(.countdown), name)
            }
        }
    }

    // MARK: - That it fits

    func testEverythingFits() throws {
        try everyLook { look, name in
            // The words of a horizon end above the highest point of the next one, and in the widget.
            for index in look.scene.horizons.indices {
                let end = index + 1 < look.tops.count ? look.tops[index + 1] : look.height
                let isOpen = index == look.scene.open
                XCTAssertLessThanOrEqual(look.wordTops[index] + look.wordHeights[index], end + 0.01, name)
                if !isOpen, look.kind != .small {
                    XCTAssertGreaterThanOrEqual(look.wordHeights[index], look.rowNameSize * 1.1, name)
                }
            }
            XCTAssertLessThanOrEqual(look.openWordsEnd, look.wordTops[look.scene.open] + look.wordHeights[look.scene.open] + 0.01, name)
            // Side by side: the longest name and time.
            let row = WidgetLook.widestName * look.rowNameSize + WidgetLook.widestTime * look.rowTimeSize
            XCTAssertLessThanOrEqual(row + 6, look.room + 0.01, name)
            XCTAssertLessThanOrEqual(WidgetLook.widestName * look.nameSize, look.room + 0.01, name)
            // Readable.
            XCTAssertGreaterThanOrEqual(look.nameSize, 21, name)
            XCTAssertGreaterThanOrEqual(look.timeSize, 11.9, name)
            XCTAssertGreaterThanOrEqual(look.lineSize, 9.5, name)
            XCTAssertGreaterThanOrEqual(look.rowTimeSize, 10.5, name)
        }
    }

    func testTheSunAndStarsStayClearOfTheWords() throws {
        try everyLook { look, name in
            if let sun = look.sun {
                for area in look.wordAreas(look.scene.open) {
                    let x = min(max(sun.x, area.left), area.right), y = min(max(sun.y, area.top), area.bottom)
                    XCTAssertGreaterThanOrEqual(hypot(sun.x - x, sun.y - y), sun.radius - 0.01, name)
                }
            }
            for index in look.scene.horizons.indices {
                for star in look.stars(index) {
                    XCTAssertFalse(look.wordAreas(index).contains { $0.holds(star) }, name)
                }
            }
        }
    }

    /// 4.5 to 1 for every word, worked out on the bare sky at the lowest line of each horizon.
    func testWordsReadOnTheirSky() throws {
        try everyLook { look, name in
            for (index, horizon) in look.scene.horizons.enumerated() {
                let sky = WorldSky.of(horizon.prayer)
                let foot = index == look.scene.open ? look.openWordsEnd : look.wordTops[index] + look.wordHeights[index]
                for y in [look.wordTops[index], foot] {
                    let share = min(1, (y - look.tops[index]) / look.gradientHeight(index))
                    let ground = share < 0.5
                        ? FSContrast.blend(sky.gradient.middle, over: sky.gradient.top, opacity: share * 2)
                        : FSContrast.blend(sky.gradient.bottom, over: sky.gradient.middle, opacity: share * 2 - 1)
                    XCTAssertGreaterThanOrEqual(FSContrast.ratio(sky.ink, ground), 4.5, "\(horizon.prayer.displayName) in \(name)")
                }
            }
        }
    }

    /// The font both the app and the widgets name. The extension lists the same file.
    func testTheDisplayFontHasTheFamilyTheWidgetsLookFor() {
        XCTAssertTrue(WidgetFont.isLoaded)
    }

    /// Makkah's times are never shown on a Home Screen widget as if they were the person's own.
    func testMakkahTimesAreAlwaysLabelled() throws {
        let midnight = try day().dhuhr.addingTimeInterval(-12.25 * 3600)
        for hour in 0..<24 {
            let entry = try entry(at: midnight.addingTimeInterval(Double(hour) * 3600 + 600), isFallback: true)
            for factor in textFactors {
                for side in [141.0, 148, 155, 158, 170] {
                    let look = WidgetLook(entry: entry, kind: .small, width: side, height: side, textFactor: factor)
                    XCTAssertTrue(look.lines.contains(.place), "\(side), text \(factor), hour \(hour)")
                }
            }
        }
    }
}
