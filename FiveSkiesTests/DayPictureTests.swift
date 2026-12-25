import XCTest
@testable import FiveSkies

/// The picture of the day on the day page: the path of the sun with each time at its true place.
final class DayPictureTests: XCTestCase {
    private static let base = Date(timeIntervalSince1970: 1_800_000_000)

    private static func at(_ hours: Double) -> Date { base.addingTimeInterval(hours * 3600) }

    private static func day(_ hours: [Double]) -> PrayerDay {
        PrayerDay(
            fajr: at(hours[0]), sunrise: at(hours[1]), dhuhr: at(hours[2]), asr: at(hours[3]),
            maghrib: at(hours[4]), isha: at(hours[5]), tomorrowFajr: at(hours[0] + 24)
        )
    }

    private let makkah = DayPictureTests.day([5.82, 6.92, 12.35, 15.4, 17.75, 18.85])
    /// A short winter day, a long summer one, and one where the sun is up for an hour.
    private let far = [
        DayPictureTests.day([6.8, 9.25, 12.2, 13.6, 15.2, 17.8]),
        DayPictureTests.day([2.3, 5, 13.1, 17.6, 21.2, 23.9]),
        DayPictureTests.day([6.3, 11.3, 11.8, 12.1, 12.3, 17])
    ]
    private var days: [PrayerDay] { [makkah] + far }

    private let sizes: [Prayer: CGSize] = [
        .fajr: CGSize(width: 30, height: 18), .dhuhr: CGSize(width: 42, height: 18), .asr: CGSize(width: 24, height: 18),
        .maghrib: CGSize(width: 58, height: 18), .isha: CGSize(width: 28, height: 18)
    ]

    private func arc(_ day: PrayerDay, width: Double = 393) -> DayArc {
        DayArc(day: day, width: width, groundTop: DayLayout.skyHeight)
    }

    func testFromLeftToRightItIsATrueScaleOfTime() {
        for day in days {
            let arc = arc(day)
            XCTAssertEqual(arc.x(day.dhuhr), 393.0 / 2, accuracy: 0.001)
            let perHour = arc.x(day.dhuhr.addingTimeInterval(3600)) - arc.x(day.dhuhr)
            XCTAssertGreaterThan(perHour, 0)
            for prayer in Prayer.allCases {
                let hours = day.time(of: prayer).timeIntervalSince(day.dhuhr) / 3600
                XCTAssertEqual(arc.x(day.time(of: prayer)), 393.0 / 2 + hours * perHour, accuracy: 0.001)
            }
            XCTAssertGreaterThanOrEqual(arc.x(day.fajr), DayArc.margin)
            XCTAssertLessThanOrEqual(arc.x(day.isha), 393 - DayArc.margin)
        }
    }

    func testTheSunIsOnTheHorizonAtSunriseAndMaghribAndHighestAtDhuhr() {
        for day in days {
            let arc = arc(day)
            for edge in [day.sunrise, day.maghrib] {
                XCTAssertEqual(arc.y(edge), arc.horizon(atX: arc.x(edge)), accuracy: 0.01)
            }
            XCTAssertEqual(arc.y(day.dhuhr), DayLayout.skyHeight - DayArc.peak, accuracy: 0.01)
            XCTAssertGreaterThan(arc.y(day.fajr), arc.horizon(atX: arc.x(day.fajr)), "Fajr is before sunrise")
            XCTAssertGreaterThan(arc.y(day.isha), arc.horizon(atX: arc.x(day.isha)), "Isha is after sunset")
            XCTAssertLessThan(arc.y(day.asr), arc.horizon(atX: arc.x(day.asr)))
            XCTAssertLessThan(arc.y(day.isha), DayLayout.skyHeight + DayLayout.footHeight - 8)
        }
    }

    func testTheDotsRunFromFajrToIshaEvenly() {
        for day in days {
            let dots = arc(day).dots()
            XCTAssertGreaterThan(dots.count, 30)
            XCTAssertLessThan(dots.count, 120)
            for (dot, next) in zip(dots, dots.dropFirst()) {
                XCTAssertLessThan(dot.time, next.time)
                XCTAssertLessThan(hypot(next.x - dot.x, next.y - dot.y), 14)
            }
        }
    }

    func testNamesStayOnThePageAndNeverTouchTheSunOrEachOther() {
        for day in days {
            for width in [375.0, 393, 440] {
                let arc = arc(day, width: width)
                var moment = day.fajr
                while moment < day.isha {
                    let light = arc.light(at: moment)
                    let names = arc.names(sizes, light: light)
                    let boxes = Array(names.values)
                    for (index, box) in boxes.enumerated() {
                        XCTAssertGreaterThanOrEqual(box.minX, 9.99)
                        XCTAssertLessThanOrEqual(box.maxX, CGFloat(width) - 9.99)
                        XCTAssertGreaterThanOrEqual(box.minY, 0)
                        XCTAssertLessThanOrEqual(box.maxY, CGFloat(DayLayout.skyHeight + DayLayout.footHeight))
                        XCTAssertFalse(boxes.dropFirst(index + 1).contains { $0.intersects(box) })
                    }
                    for prayer in [Prayer.dhuhr, .asr, .maghrib] {
                        if let box = names[prayer] { XCTAssertFalse(light.touches(box)) }
                    }
                    moment.addTimeInterval(1200)
                }
            }
        }
        XCTAssertEqual(arc(makkah).names(sizes, light: arc(makkah).light(at: nil)).count, 5)
        // With the sun on Dhuhr's mark its name is left out: it would stand in the glow.
        XCTAssertEqual(Set(arc(makkah).names(sizes, light: arc(makkah).light(at: makkah.dhuhr)).keys), [.fajr, .asr, .maghrib, .isha])
    }

    /// The sun the background draws and the path in SwiftUI meet.
    func testTheBackgroundPutsTheSunOnThePath() {
        let stage = WorldStage(width: 393, height: 780, topInset: 56, bottomInset: 34, phase: .asr, isDayGround: true)
        let shot = DayLayout.shot(stage, headHeight: 110, day: makkah, moment: makkah.asr)
        let arc = arc(makkah)
        XCTAssertEqual(Double(shot.numbers[WorldNumbers.Slot.sunX]), arc.x(makkah.asr), accuracy: 0.01)
        XCTAssertEqual(Double(shot.numbers[WorldNumbers.Slot.sunY]), 56 + 110 + arc.y(makkah.asr), accuracy: 0.01)
        XCTAssertEqual(shot.numbers.top(5), 56 + 110 + DayLayout.skyHeight, accuracy: 0.01)
    }

    func testAtNightTheMoonRestsUnderThePathAndClearOfIt() {
        for day in days.prefix(3) {
            let arc = arc(day)
            let moon = arc.light(at: nil)
            XCTAssertFalse(arc.dots().contains { !$0.isBelow && moon.covers(x: $0.x, y: $0.y, reach: 4) })
            XCTAssertLessThan(moon.y + moon.radius, DayLayout.skyHeight)
        }
    }

    func testWithoutTimesThereIsNoSunAndALowSky() {
        let stage = WorldStage(width: 393, height: 780, topInset: 56, bottomInset: 34, phase: .dhuhr, isDayGround: true)
        let shot = DayLayout.shot(stage, headHeight: 110, day: nil, moment: nil)
        XCTAssertLessThan(shot.numbers[WorldNumbers.Slot.sunY], 0)
        XCTAssertEqual(shot.numbers.top(5), 56 + 110 + DayLayout.emptySkyHeight, accuracy: 0.01)
    }

    /// The names stand on the sky down to 40 points above the horizon.
    func testNamesReadOnEverySky() {
        for phase in Prayer.allCases {
            let stage = WorldStage(width: 393, height: 780, topInset: 56, bottomInset: 34, phase: phase, isDayGround: true)
            let shot = DayLayout.shot(stage, headHeight: 110, day: makkah, moment: makkah.dhuhr)
            for y in [60.0, 170, 56 + 110 + DayLayout.skyHeight - 25] {
                let color = SkyColorProbe.color(of: shot, phase: phase, y: y)
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(WorldSky.of(phase).ink, color), FSContrast.minimumForText, "\(phase) at \(y)")
            }
        }
    }
}
