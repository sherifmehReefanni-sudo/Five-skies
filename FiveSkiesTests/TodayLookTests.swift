import SwiftUI
import XCTest
@testable import FiveSkies

/// Today's five horizons: where the words stand, what they say, and that they can be read.
final class TodayLookTests: XCTestCase {
    /// iPhone SE, 13 mini, 15 and 17 Pro Max: width, height, safe area at the top and with the tab bar.
    private let phones: [(width: Double, height: Double, top: Double, bottom: Double)] = [
        (375, 667, 20, 49), (375, 812, 50, 83), (393, 852, 59, 83), (440, 956, 62, 83)
    ]

    private func stage(_ phone: (width: Double, height: Double, top: Double, bottom: Double), day: Bool = false) -> WorldStage {
        WorldStage(width: phone.width, height: phone.height, topInset: phone.top, bottomInset: phone.bottom, phase: .dhuhr, isDayGround: day)
    }

    private func look(_ phone: (width: Double, height: Double, top: Double, bottom: Double), header: Double = 44) -> TodayLook {
        var look = TodayLook()
        look.nameSize = TodayLook.nameSize(factor: 1, width: phone.width, height: phone.height)
        look.headerHeight = header
        return look
    }

    /// About the third accessibility size: everything is stacked and tall.
    private func largeLook(_ phone: (width: Double, height: Double, top: Double, bottom: Double)) -> TodayLook {
        TodayLook(
            isStacked: true,
            nameSize: TodayLook.nameSize(factor: 1.7, width: phone.width, height: phone.height),
            textLine: 48,
            headerHeight: 210,
            detailHeight: 170,
            buttonsHeight: 150
        )
    }

    // MARK: - Layout

    func testOnATallPhoneTheHorizonsFillTheScreenAndTheGroundShowsAboveTheTabBar() {
        for phone in phones.dropFirst() {
            let look = look(phone)
            for open in Prayer.allCases {
                let layout = look.layout(on: stage(phone), open: open)
                XCTAssertEqual(layout.contentHeight, phone.height, accuracy: 0.01, "\(open) on \(phone.height)")
                let ground = TodayLook.groundTop(layout)
                XCTAssertEqual(ground, phone.height - phone.bottom - look.peek, accuracy: 0.01)
                XCTAssertGreaterThanOrEqual(look.peek, 44, "Its title is a button")
            }
        }
    }

    func testTheWordsOfEachHorizonEndBeforeTheNextOne() {
        for phone in phones {
            for look in [look(phone), look(phone, header: 150), largeLook(phone)] {
                for open in Prayer.allCases {
                    let layout = look.layout(on: stage(phone), open: open)
                    let ends = Array(layout.tops.dropFirst()) + [TodayLook.groundTop(layout)]
                    for (index, end) in ends.enumerated() {
                        let isOpen = index == TodayLook.index(of: open)
                        let words = isOpen
                            ? look.openWords + TodayLook.buttonGap + look.buttonsHeight
                            : TodayLook.crest + look.closedWords
                        XCTAssertLessThan(layout.contentTop(index) + words, end, "\(index) with \(open) open, \(phone.height)")
                    }
                }
            }
        }
    }

    func testTheOpenLineStaysClearOfTheSun() {
        for phone in phones {
            for look in [look(phone), largeLook(phone)] {
                for open in Prayer.allCases {
                    let layout = look.layout(on: stage(phone), open: open)
                    let shot = look.shot(on: stage(phone), open: open)
                    let sun = Double(shot.numbers[WorldNumbers.Slot.sunY] - shot.numbers[WorldNumbers.Slot.sunRadius])
                    let words = layout.contentTop(TodayLook.index(of: open)) + look.openWords
                    // On the smallest phone the sun may touch the height of the last line, beside its end.
                    XCTAssertGreaterThan(sun, words - (look.isStacked ? 0 : 12), "\(open) on \(phone.height)")
                }
            }
        }
    }

    func testTheLongestNameLeavesRoomForTheStar() {
        for phone in phones {
            for factor in [1.0, 1.3, 1.8] {
                let size = TodayLook.nameSize(factor: factor, width: phone.width, height: phone.height)
                // "Maghrib" is 3.66 times its size wide in El Messiri Bold.
                XCTAssertLessThanOrEqual(TodayLook.margin + size * 3.67, phone.width - TodayLook.starZone)
            }
        }
        XCTAssertEqual(TodayLook.nameSize(factor: 1, width: 393, height: 852), 60)
        XCTAssertEqual(TodayLook.nameSize(factor: 1, width: 375, height: 667), 52)
    }

    func testTheGroundFollowsIshaAndMatchesThePage() {
        for isDay in [true, false] {
            let stage = stage(phones[2], day: isDay)
            let look = look(phones[2])
            let shot = look.shot(on: stage, open: .asr)
            let top = TodayLook.groundTop(look.layout(on: stage, open: .asr))
            XCTAssertEqual(shot.numbers.top(5), top, accuracy: 0.01)
            XCTAssertEqual(shot.numbers[WorldNumbers.bandStars(5)], 0)
            XCTAssertTrue(shot.scrollingBands.contains(5), "It travels with the page")
        }
    }

    // MARK: - It can be read

    /// The colour of a horizon `down` points below its top, as the shader draws it.
    private func color(of shot: WorldShot, band: Int, colors: WorldGradient, down: Double) -> UInt32 {
        let height = Double(shot.numbers[WorldNumbers.bandHeight(band)])
        let share = min(1, max(0, down / height))
        return share < 0.5
            ? FSContrast.blend(colors.middle, over: colors.top, opacity: share * 2)
            : FSContrast.blend(colors.bottom, over: colors.middle, opacity: share * 2 - 1)
    }

    func testWordsReadOnEveryHorizon() {
        for phone in phones {
            for look in [look(phone), look(phone, header: 160), look(phone, header: 260), largeLook(phone)] {
                for open in Prayer.allCases {
                    let layout = look.layout(on: stage(phone), open: open)
                    let shot = look.shot(on: stage(phone), open: open)
                    for (index, prayer) in Prayer.allCases.enumerated() {
                        let sky = WorldSky.of(prayer)
                        let inner = layout.contentTop(index) - layout.tops[index]
                        let words = prayer == open ? look.openWords : TodayLook.crest + look.closedWords
                        let lowest = inner + words - (index == 0 ? TodayLook.crest : 0)
                        for down in [inner + 4, (inner + lowest) / 2, lowest] {
                            let ground = color(of: shot, band: index, colors: sky.gradient, down: down)
                            XCTAssertGreaterThanOrEqual(
                                FSContrast.ratio(sky.ink, ground), FSContrast.minimumForText,
                                "\(prayer) with \(open) open, \(down) down, \(phone.height), header \(look.headerHeight)")
                        }
                        guard prayer == open else { continue }
                        let quiet = TodayLook.quietButton(on: sky)
                        let behind = color(of: shot, band: index, colors: sky.gradient, down: lowest + TodayLook.buttonGap + look.buttonsHeight / 2)
                        XCTAssertGreaterThanOrEqual(
                            FSContrast.ratio(sky.ink, FSContrast.blend(quiet.color, over: behind, opacity: quiet.opacity)),
                            FSContrast.minimumForText, "Qibla on \(prayer), \(phone.height)")
                    }
                }
            }
        }
    }

    func testTheClockFollowsWhatIsBehindIt() {
        let look = look(phones[2])
        let layout = look.layout(on: stage(phones[2]), open: .dhuhr)
        XCTAssertTrue(TodayLook.clockIsLight(scroll: 0, layout: layout, isDayGround: true), "Fajr's sky is always on top")
        XCTAssertTrue(TodayLook.clockIsLight(scroll: layout.tops[1], layout: layout, isDayGround: true))
        XCTAssertFalse(TodayLook.clockIsLight(scroll: layout.tops[2], layout: layout, isDayGround: true), "Dark on Asr's amber")
        XCTAssertTrue(TodayLook.clockIsLight(scroll: layout.tops[4], layout: layout, isDayGround: true))
        let ground = TodayLook.groundTop(layout)
        XCTAssertFalse(TodayLook.clockIsLight(scroll: ground, layout: layout, isDayGround: true))
        XCTAssertTrue(TodayLook.clockIsLight(scroll: ground, layout: layout, isDayGround: false))
    }

    // MARK: - Swiping

    func testASidewaysSwipeOpensTheNeighbour() {
        XCTAssertEqual(TodayLook.swiped(from: .asr, across: -90, down: 10), .maghrib)
        XCTAssertEqual(TodayLook.swiped(from: .asr, across: 90, down: -10), .dhuhr)
        XCTAssertNil(TodayLook.swiped(from: .isha, across: -90, down: 0))
        XCTAssertNil(TodayLook.swiped(from: .fajr, across: 90, down: 0))
        XCTAssertNil(TodayLook.swiped(from: .asr, across: -40, down: 0), "Too short")
        XCTAssertNil(TodayLook.swiped(from: .asr, across: -90, down: 80), "That was a scroll")
    }

    // MARK: - Words

    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let components = DateComponents(year: 2026, month: 12, day: 3, hour: hour, minute: minute)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private var day: PrayerDay {
        PrayerDay(
            fajr: date(5), sunrise: date(6, 30), dhuhr: date(12), asr: date(15),
            maghrib: date(17), isha: date(19), tomorrowFajr: date(5).addingTimeInterval(86_400))
    }

    func testTheLineSaysWhatComesNext() {
        XCTAssertEqual(TodayWords.line(for: .maghrib, day: day, now: date(18, 5)), "Isha comes in 55 minutes.")
        XCTAssertEqual(TodayWords.line(for: .asr, day: day, now: date(15, 59)), "Maghrib comes in 1 hour 1 minute.")
        XCTAssertEqual(TodayWords.line(for: .isha, day: day, now: date(21)), "Fajr comes in 8 hours.")
        // After midnight the sky is still last night's Isha.
        XCTAssertEqual(TodayWords.line(for: .isha, day: day, now: date(2)), "Fajr comes in 3 hours.")
    }

    func testTheLineOfAnotherPrayerSaysWhenItComesOrBegan() {
        XCTAssertEqual(TodayWords.line(for: .isha, day: day, now: date(16)), "Comes in 3 hours.")
        XCTAssertEqual(TodayWords.line(for: .fajr, day: day, now: date(8, 10)), "Began 3 hours 10 minutes ago.")
        // Late morning opens Dhuhr's sky before its time.
        XCTAssertEqual(TodayWords.line(for: .dhuhr, day: day, now: date(9)), "Comes in 3 hours.")
        // Opened by hand before its time.
        XCTAssertEqual(TodayWords.line(for: .maghrib, day: day, now: date(16, 30)), "Comes in 30 minutes.")
    }

    /// The sky turns to evening 45 minutes early. The prayer that is open does not.
    func testLateAsrIsStillAsr() {
        XCTAssertEqual(day.skyPhase(at: date(16, 30)), .maghrib)
        XCTAssertEqual(day.currentPrayer(at: date(16, 30)), .asr)
    }

    /// Isha marked at twenty past midnight belongs to the evening that has just passed.
    func testAMarkAfterMidnightBelongsToTheEveningBefore() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let marked = day.trackedDate(at: date(0, 20), calendar: calendar)
        XCTAssertTrue(calendar.isDate(marked, inSameDayAs: date(0, 20).addingTimeInterval(-86_400)))
        XCTAssertEqual(day.trackedDate(at: date(5), calendar: calendar), date(5))
        XCTAssertEqual(day.trackedDate(at: date(23, 50), calendar: calendar), date(23, 50))
    }

    /// In a northern summer Isha can begin after midnight. The evening is one day all the same.
    func testMaghribAfterMidnightIsStillThatEvening() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let late = PrayerDay(
            fajr: day.fajr, sunrise: day.sunrise, dhuhr: day.dhuhr, asr: day.asr,
            maghrib: date(22), isha: date(24, 20), tomorrowFajr: date(27))
        for minute in [5, 15, 25] {
            let marked = late.markDate(for: .maghrib, at: date(24, minute), calendar: calendar)
            XCTAssertTrue(calendar.isDate(marked, inSameDayAs: date(22)))
        }
    }

    /// Makkah's times on a phone in New York: Makkah's evening is over by the afternoon, the phone's day is not.
    func testTimesFromFarAwayKeepThePhonesDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: -5 * 3600) ?? .current
        let far = PrayerDay(
            fajr: date(26, 49), sunrise: date(28), dhuhr: date(33), asr: date(36),
            maghrib: date(38, 45), isha: date(40), tomorrowFajr: date(50, 49))
        // 16:30 in New York, on the same date as the morning before it.
        let afternoon = date(21, 30)
        for prayer in Prayer.allCases {
            XCTAssertTrue(calendar.isDate(far.markDate(for: prayer, at: afternoon, calendar: calendar), inSameDayAs: afternoon))
        }
    }

    /// At twenty past midnight Isha is last evening's, and Fajr belongs to the day that has begun.
    func testAfterMidnightOnlyIshaIsLastEvenings() {
        XCTAssertEqual(day.markDate(for: .fajr, at: date(0, 20)), date(0, 20))
        XCTAssertEqual(day.markDate(for: .isha, at: date(0, 20)), day.trackedDate(at: date(0, 20)))
    }

    func testTheSunStaysOffTheButtons() {
        for phone in phones {
            for look in [look(phone), largeLook(phone)] {
                for open in Prayer.allCases {
                    let layout = look.layout(on: stage(phone), open: open)
                    let shot = look.shot(on: stage(phone), open: open)
                    let radius = Double(shot.numbers[WorldNumbers.Slot.sunRadius])
                    let top = Double(shot.numbers[WorldNumbers.Slot.sunY]) - radius
                    let buttons = layout.contentTop(TodayLook.index(of: open)) + look.openWords + TodayLook.buttonGap + look.buttonsHeight
                    let end = layout.contentTop(TodayLook.index(of: open)) + layout.openHeight
                    XCTAssertTrue(top >= buttons - 0.5 || top >= end - 0.66 * radius, "\(open) on \(phone.height)")
                }
            }
        }
    }

    func testTheSkyKnowsWhenItChangesNext() {
        for hour in 0..<24 {
            let now = date(hour, 7), next = day.skyChange(after: now)
            XCTAssertGreaterThan(next, now)
            XCTAssertEqual(day.skyPhase(at: next.addingTimeInterval(-1)), day.skyPhase(at: now))
        }
    }

    func testTheCountdownRoundsUpAndNeverSaysNothing() {
        XCTAssertEqual(TodayCountdown.words(from: date(5), to: date(5)), "1 minute")
        XCTAssertEqual(TodayCountdown.words(from: date(5), to: date(5).addingTimeInterval(61)), "2 minutes")
        XCTAssertEqual(TodayCountdown.words(from: date(5), to: date(6)), "1 hour")
    }

    func testVoiceOverHearsTimeStateAndAction() {
        XCTAssertEqual(
            TodayWords.spokenState(time: "3:24 PM", isNow: false, isNext: true, isPrayed: false),
            "3:24 PM, next prayer, not marked")
        XCTAssertEqual(
            TodayWords.spokenState(time: "12:21 PM", isNow: true, isNext: false, isPrayed: true),
            "12:21 PM, now, marked as prayed")
        XCTAssertEqual(TodayWords.markAction(.asr, isPrayed: false), "Mark Asr as prayed")
        XCTAssertEqual(TodayWords.markAction(.asr, isPrayed: true), "Unmark Asr as prayed")
        XCTAssertEqual(TodayWords.marked(3), "3 of 5 prayers marked")
    }

    func testTheDateIsTheOneOnTheDayView() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        for adjustment in -2...2 {
            let text = TodayWords.date(date(12), adjustment: adjustment, timeZone: zone)
            XCTAssertTrue(text.hasPrefix("Thursday "), "The weekday does not move with the Hijri date: \(text)")
            let hijri = text.dropFirst("Thursday ".count)
            XCTAssertTrue(DayHijriDate.text(for: date(12), adjustment: adjustment, timeZone: zone).hasPrefix(hijri), text)
        }
    }

    // MARK: - Coming back to a tab, and the older sky

    func testComingBackToATabIsQuickAndTheFirstTimeInPlace() {
        XCTAssertLessThanOrEqual(ArrivalRiseModifier.delay + ArrivalRiseModifier.duration, 0.5)
        XCTAssertTrue(EnvironmentValues().tabHasArrived)
    }

    /// The scrim of the older sky, still used by the Day view, Qibla, the welcome and the adhan player.
    func testDaySkiesGetAScrimAndNightSkiesDoNot() {
        XCTAssertGreaterThan(SkyLegibilityScrim.strength(for: .dhuhr), 0.3)
        XCTAssertGreaterThan(SkyLegibilityScrim.strength(for: .asr), 0.2)
        XCTAssertEqual(SkyLegibilityScrim.strength(for: .fajr), 0)
        XCTAssertEqual(SkyLegibilityScrim.strength(for: .maghrib), 0)
        XCTAssertEqual(SkyLegibilityScrim.strength(for: .isha), 0)
    }
}
