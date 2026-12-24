import SwiftUI
import XCTest
@testable import FiveSkies

/// The Quran tab, the reader and the playing bar on the living sky: what the ring says, where the sun
/// and the ground are, when the sun breathes, and that every word can be read.
final class QuranLookTests: XCTestCase {
    private func stage(_ phase: Prayer = .maghrib, day: Bool = false) -> WorldStage {
        WorldStage(width: 393, height: 852, topInset: 155, bottomInset: 83, phase: phase, isDayGround: day)
    }

    // MARK: - The ring

    func testWithoutAPlanTheRingShowsThePlaceAndSaysSo() {
        let ring = JuzRingProgress.make(nextPlanPage: nil, placeJuz: 15)
        XCTAssertEqual(ring.lit, 15)
        XCTAssertTrue(ring.label.contains("juz 15 of 30"), ring.label)
        XCTAssertTrue(ring.label.contains("not what you have read"), ring.label)
    }

    func testAPlanShowsOnlyJuzThatAreFinished() {
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: 1, placeJuz: 15).lit, 0, "A new plan has nothing read, wherever the reader is")
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: 21, placeJuz: nil).lit, 0, "Page 21 is still juz 1")
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: 22, placeJuz: nil).lit, 1)
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: 582, placeJuz: nil).lit, 29)
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: ReadingPlanMath.finishedPage, placeJuz: nil).lit, 30)
        XCTAssertEqual(JuzRingProgress.make(nextPlanPage: 22, placeJuz: 9).label, "1 of 30 juz read in your reading plan")
    }

    func testBeforeAnythingWasReadTheRingIsEmpty() {
        let ring = JuzRingProgress.make(nextPlanPage: nil, placeJuz: nil)
        XCTAssertEqual(ring.lit, 0)
        XCTAssertEqual(ring.label, "No reading place yet")
    }

    func testTheRingHasThirtyStrokesInsideItsFrame() {
        let side = QuranSkyLayout.ringRadius * 2 + QuranSkyLayout.ringLine
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        var moves = 0
        let path = JuzRingStrokes(strokes: 0..<JuzRingProgress.count).path(in: frame)
        path.forEach { element in
            if case .move = element { moves += 1 }
        }
        XCTAssertEqual(moves, 30)
        XCTAssertTrue(frame.contains(path.boundingRect))
        XCTAssertTrue(JuzRingStrokes(strokes: 0..<0).path(in: frame).isEmpty)
    }

    // MARK: - Sun and ground

    func testTheSunAndTheGroundStandWhereTheWordsAre() {
        let list = QuranSkyLayout.listShot(stage(), showsSun: true).numbers
        XCTAssertEqual(Double(list[WorldNumbers.Slot.sunY]), 155 + Double(QuranSkyLayout.sunY), accuracy: 0.01)
        XCTAssertEqual(Double(list[WorldNumbers.Slot.sunX]), 393 / 2, accuracy: 0.01)
        XCTAssertEqual(list.top(5), 155 + Double(QuranSkyLayout.groundTop), accuracy: 0.01)
        let reader = QuranSkyLayout.readerShot(stage()).numbers
        XCTAssertEqual(reader.top(5), 155 + Double(QuranSkyLayout.readerGroundTop), accuracy: 0.01)
        XCTAssertGreaterThan(QuranSkyLayout.ringRadius, QuranSkyLayout.sunRadius + QuranSkyLayout.ringLine)
    }

    func testSearchResultsStandOnTheGround() {
        let shot = QuranSkyLayout.listShot(stage(), showsSun: false).numbers
        // Also at the sides of the screen, where the horizon is lower.
        XCTAssertLessThanOrEqual(shot.top(5) + Double(QuranSkyLayout.bend), 155.01)
        XCTAssertLessThan(shot[WorldNumbers.Slot.sunY], 0, "No sun behind search results")
    }

    func testNothingMovesOrTwinklesBehindTheAyahs() {
        for phase in Prayer.allCases {
            for day in [true, false] {
                let shot = QuranSkyLayout.readerShot(stage(phase, day: day)).numbers
                XCTAssertEqual(shot[WorldNumbers.bandStars(5)], 0)
            }
        }
        XCTAssertGreaterThan(ReaderGround.start, QuranSkyLayout.readerGroundTop + QuranSkyLayout.bend)
        XCTAssertEqual(ReaderGround.stops(WorldSky.nightGround).map(\.location), ReaderGround.stops(WorldSky.nightGround).map(\.location).sorted())
    }

    // MARK: - The bar

    func testTheBarIsOverTheSkyOnlyWhileTheSkyIsBehindIt() {
        func over(_ offset: Double, clear: Bool) -> Bool {
            QuranSkyBarRule.isOverSky(offset: offset, groundTop: 268, titleDepth: 60, barIsClear: clear)
        }
        XCTAssertTrue(over(0, clear: false))
        XCTAssertTrue(over(-90, clear: false), "Pulling down keeps the sky")
        XCTAssertFalse(over(20, clear: false))
        XCTAssertTrue(over(300, clear: true))
        XCTAssertFalse(over(340, clear: true))
    }

    func testTheReaderShowsItsNameInTheBarOnlyAfterTheSun() {
        XCTAssertFalse(ReaderBarState.at(offset: 0).showsTitle)
        XCTAssertTrue(ReaderBarState.at(offset: 0).isOverSky)
        XCTAssertTrue(ReaderBarState.at(offset: 400).showsTitle)
        XCTAssertFalse(ReaderBarState.at(offset: 400).isOverSky)
    }

    // MARK: - The breath

    private var timings: SurahTimings {
        SurahTimings(reciterID: 7, chapter: 112, ayahs: [
            AyahTiming(ayah: 1, start: 0, end: 4, words: [
                WordTiming(position: 1, start: 0, end: 1),
                WordTiming(position: 2, start: 1, end: 3)
            ])
        ])
    }

    private func beat(
        reader: Int = 112, playing: Bool = true, word: Int? = 2, timed: Bool = true, rate: Float = 1
    ) -> ReaderBeat? {
        ReaderBreath.beat(
            readerChapter: reader, playingChapter: 112, isPlaying: playing, ayah: 1, word: word,
            timings: timed ? timings : nil, rate: rate
        )
    }

    func testTheSunBreathesOnlyWithRealWordTimings() {
        XCTAssertEqual(beat(), ReaderBeat(ayah: 1, word: 2, seconds: 2))
        XCTAssertEqual(beat(rate: 2)?.seconds, 1)
        XCTAssertNil(beat(timed: false), "Without timings the sun rests; it never pretends")
        XCTAssertNil(beat(playing: false))
        XCTAssertNil(beat(word: nil))
        XCTAssertNil(beat(word: 9))
        XCTAssertNil(beat(reader: 2), "Another surah is playing")
    }

    func testALongWordSwellsMoreAndNeverTooMuch() {
        XCTAssertLessThan(ReaderBreath.swell(0.3), ReaderBreath.swell(1.2))
        XCTAssertEqual(ReaderBreath.swell(30), 1)
        XCTAssertTrue(ReaderBreath.isInView(scroll: 0))
        XCTAssertFalse(ReaderBreath.isInView(scroll: 900))
    }

    // MARK: - The travelling name

    @MainActor
    func testTheNameTravelsOnlyToATopThatIsOnTheScreen() {
        let place = CGRect(x: 200, y: 600, width: 80, height: 50)
        XCTAssertTrue(SurahNameFlights.canFly(motion: true, ayah: nil, from: place))
        XCTAssertTrue(SurahNameFlights.canFly(motion: true, ayah: 1, from: place))
        XCTAssertFalse(SurahNameFlights.canFly(motion: true, ayah: 28, from: place), "The reader opens further down")
        XCTAssertFalse(SurahNameFlights.canFly(motion: false, ayah: nil, from: place))
        XCTAssertFalse(SurahNameFlights.canFly(motion: true, ayah: nil, from: nil))
    }

    @MainActor
    func testAFlightAlwaysEndsSoTheAyahsAreNeverLeftHidden() async {
        let sura = Sura(
            number: 3, arabicName: "placeholder", transliteratedName: "Name", englishName: "Meaning",
            revelation: .meccan, ayahCount: 5, firstAyahIndex: 0
        )
        let flights = SurahNameFlights()
        flights.takeOff(sura, ayah: nil, from: .row(3), motion: true)
        XCTAssertNil(flights.flight, "The place of the row is not known")

        flights.note(.row(3), at: CGRect(x: 200, y: 600, width: 80, height: 50))
        flights.takeOff(sura, ayah: nil, from: .row(3), motion: true)
        XCTAssertTrue(flights.isFlying(to: 3))
        XCTAssertFalse(flights.isFlying(to: 4))
        XCTAssertEqual(flights.flight?.name, sura.arabicName)
        flights.arrives(4, at: CGRect(x: 0, y: 0, width: 50, height: 50))
        XCTAssertNil(flights.destination, "Another surah's reader")
        // The reader never reports a place: it is shown all the same.
        try? await Task.sleep(for: .seconds(SurahNameFlights.longest + 0.5))
        XCTAssertFalse(flights.isFlying(to: 3))
    }

    func testTheNameStartsAndEndsExactlyInPlace() {
        let from = CGPoint(x: 300, y: 600), to = CGPoint(x: 196, y: 140)
        XCTAssertEqual(SurahNamePath.place(0, from: from, to: to), from)
        XCTAssertEqual(SurahNamePath.place(1, from: from, to: to), to)
        XCTAssertEqual(SurahNamePath.scale(0, start: 0.7), 0.7, accuracy: 0.001)
        XCTAssertEqual(SurahNamePath.scale(1, start: 0.7), 1, accuracy: 0.001)
    }

    // MARK: - Colours

    func testWordsOnEverySunCanBeRead() {
        for prayer in Prayer.allCases {
            let sky = WorldSky.of(prayer)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(QuranSkyInk.onSun(sky), sky.sun), 7, prayer.rawValue)
        }
        XCTAssertFalse(QuranSkyInk.isLight(WorldSky.of(.asr)))
        XCTAssertTrue(QuranSkyInk.isLight(WorldSky.of(.dhuhr)))
    }

    func testThePlayingBarCarriesWhiteWords() {
        for ground in [PlayingBarColors.start, PlayingBarColors.end] {
            let quiet = FSContrast.blend(0xFFFFFF, over: ground, opacity: 0.84)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(quiet, ground), FSContrast.minimumForText)
        }
        XCTAssertGreaterThanOrEqual(FSContrast.ratio(PlayingBarColors.ink, 0xFFFFFF), FSContrast.minimumForText)
    }

    /// Arabic is never smaller than 22 points, so the ratio for large text counts.
    func testTheRecitedWordStandsOutFromItsAyah() {
        for skin in FSSkin.allCases {
            let color = QuranPalette.recitedHex(isDay: !skin.isDark)
            let marked = FSContrast.blend(color, over: skin.palette.emphasisFill, opacity: 0.2)
            XCTAssertGreaterThanOrEqual(FSContrast.ratio(color, marked), 3, skin.rawValue)
            XCTAssertNotEqual(color, skin.palette.arabicText)
        }
    }

    func testTheWaveIsNeverDarkAndNeverTooLong() {
        XCTAssertEqual(QuranLevelMeter.litBars(of: 22, fraction: 0), 1)
        XCTAssertEqual(QuranLevelMeter.litBars(of: 22, fraction: 0.5), 11)
        XCTAssertEqual(QuranLevelMeter.litBars(of: 22, fraction: 1), 22)
        XCTAssertEqual(QuranLevelMeter.litBars(of: 6, fraction: 1.4), 6)
    }
}
