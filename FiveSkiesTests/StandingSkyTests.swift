import XCTest
@testable import FiveSkies

/// The skies of the welcome and of the adhan player: words that can be read, a sun clear of them, and
/// the next sky at the foot.
final class StandingSkyTests: XCTestCase {
    /// iPhone SE, 13 mini, 15 and 17 Pro Max: width, height, safe area at the top and at the bottom.
    private let phones: [(width: Double, height: Double, top: Double, bottom: Double)] = [
        (375, 667, 20, 0), (375, 812, 50, 34), (393, 852, 59, 34), (440, 956, 62, 34)
    ]

    /// Every prayer on every phone, from few words to more than fit, with a small and a tall foot.
    private func eachCase(_ check: (StandingSky, WorldStage, String) -> Void) {
        for phone in phones {
            let stage = WorldStage(
                width: phone.width, height: phone.height, topInset: phone.top, bottomInset: phone.bottom,
                phase: .isha, isDayGround: false)
            for prayer in Prayer.allCases {
                for foot in [92.0, 180] {
                    let footTop = phone.height - phone.bottom - foot
                    for words in [phone.top + 160, phone.top + 300, footTop - 90, footTop] {
                        for sun in [StandingSky.Sun.aside, .middle] {
                            let sky = StandingSky(prayer: prayer, wordsBottom: words, footTop: footTop, sun: sun)
                            check(sky, stage, "\(prayer) \(sun) on \(phone.height), words to \(words), foot \(foot)")
                        }
                    }
                }
            }
        }
    }

    private func index(_ prayer: Prayer) -> Int { Prayer.allCases.firstIndex(of: prayer) ?? 0 }

    func testTheSunNeverTouchesTheWords() {
        eachCase { sky, stage, name in
            let light = sky.light(on: stage)
            // A breath makes it a little larger.
            let radius = light.radius * (1 + 0.05 * AdhanBreath.depth)
            XCTAssertGreaterThan(light.y - radius, sky.wordsBottom + 8, name)
            XCTAssertGreaterThan(light.x - radius, 0, name)
            XCTAssertLessThan(light.x + radius, stage.width, name)
        }
    }

    func testTheWordsCanBeReadDownToTheirLastLine() {
        eachCase { sky, stage, name in
            let shot = sky.shot(on: stage)
            let band = index(sky.prayer), colors = WorldSky.of(sky.prayer)
            let top = shot.numbers.top(band), height = Double(shot.numbers[WorldNumbers.bandHeight(band)])
            for line in [stage.topInset + 50, sky.wordsBottom] {
                let ground = StandingSky.color(of: colors.gradient, at: (line - top) / height)
                XCTAssertGreaterThanOrEqual(FSContrast.ratio(colors.ink, ground), FSContrast.minimumForText, name)
            }
        }
    }

    func testTheChoicesOfTheWelcomeCanBeRead() {
        let sky = WorldSky.of(OnboardingPage.welcome.sky)
        let quiet = TodayLook.quietButton(on: sky)
        let ground = StandingSky.color(of: sky.gradient, at: StandingSky.readableShare(sky))
        XCTAssertGreaterThanOrEqual(
            FSContrast.ratio(sky.ink, FSContrast.blend(quiet.color, over: ground, opacity: quiet.opacity)), FSContrast.minimumForText)
    }

    func testTheButtonsStandOnTheNextSkyOfTheDay() {
        XCTAssertEqual(Prayer.allCases.map(StandingSky.next(after:)), [.dhuhr, .asr, .maghrib, .isha, .fajr])
        eachCase { sky, stage, name in
            let shot = sky.shot(on: stage)
            let open = index(sky.prayer)
            XCTAssertEqual(shot.numbers.top(open + 1), sky.footTop, accuracy: 0.01, name)
            for band in 0..<open {
                XCTAssertLessThanOrEqual(shot.numbers.top(band), 0, name)
            }
            for band in stride(from: open + 2, to: WorldNumbers.bandCount, by: 1) {
                XCTAssertGreaterThan(shot.numbers.top(band), stage.height, name)
            }
            XCTAssertEqual(shot.numbers[WorldNumbers.Slot.sunBand], Float(open), name)
            // The quiet button on that sky.
            let next = WorldSky.of(StandingSky.next(after: sky.prayer))
            let quiet = TodayLook.quietButton(on: next)
            let height = Double(shot.numbers[WorldNumbers.bandHeight(open + 1)])
            let button = (StandingSky.crest + 52) / height
            for share in [StandingSky.crest / height, button] {
                let ground = StandingSky.color(of: next.gradient, at: share)
                XCTAssertGreaterThanOrEqual(
                    FSContrast.ratio(next.ink, FSContrast.blend(quiet.color, over: ground, opacity: quiet.opacity)),
                    FSContrast.minimumForText, name)
            }
        }
    }

    func testTheClockIsReadableOnEverySky() {
        eachCase { sky, stage, name in
            let shot = sky.shot(on: stage)
            // The middle of the clock, at the side of the screen, where a horizon has fallen by half its bend.
            let clock = stage.topInset * 0.55
            let behind = (0..<WorldNumbers.bandCount).last { shot.numbers.top($0) + 11 <= clock } ?? 0
            let colors = WorldSky.of(Prayer.allCases[behind])
            let share = (clock - shot.numbers.top(behind)) / Double(shot.numbers[WorldNumbers.bandHeight(behind)])
            XCTAssertGreaterThanOrEqual(
                FSContrast.ratio(0xFFFFFF, StandingSky.color(of: colors.gradient, at: share)), FSContrast.minimumForText, name)
        }
    }

    func testASunThatHasNotRisenIsOutOfSight() {
        eachCase { sky, stage, name in
            var below = sky
            below.isUp = false
            let light = below.light(on: stage)
            XCTAssertGreaterThan(light.y - light.radius, sky.footTop, name)
        }
    }

    // MARK: - The breath of the adhan player

    func testTheBreathStartsAndEndsSoftly() {
        let breath = AdhanBreath()
        XCTAssertEqual(breath.pulse(at: 0, isOn: true, moves: true), 0)
        var last = 0.0, deepest = 0.0, now = 0.0
        func run(_ seconds: Double, isOn: Bool, moves: Bool = true) {
            for _ in 0..<Int(seconds * 15) {
                now += 1.0 / 15
                let pulse = breath.pulse(at: now, isOn: isOn, moves: moves)
                XCTAssertLessThan(abs(pulse - last), 0.12, "A jump at \(now)")
                last = pulse
                deepest = max(deepest, pulse)
            }
        }
        run(13, isOn: true)
        XCTAssertGreaterThan(deepest, 0.9 * AdhanBreath.depth)
        XCTAssertLessThanOrEqual(deepest, AdhanBreath.depth)
        let held = last
        run(5, isOn: true, moves: false)
        XCTAssertEqual(last, held, "Rests where it is while nothing may move")
        run(4, isOn: false)
        XCTAssertEqual(last, 0, accuracy: 0.01)
    }
}
