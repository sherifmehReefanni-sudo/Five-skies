import XCTest
@testable import FiveSkies

// The recitation never stalls, never plays an ayah's end twice and never skips a surah.
// Silent engine, made-up timings, placeholder English.

private struct ReliabilityTimings: SurahTimingProviding {
    func timings(reciterID: Int, chapter: Int) async -> SurahTimings? {
        let bounds: [Double] = [0, 12, 40, 300]
        return SurahTimings(reciterID: reciterID, chapter: chapter, ayahs: (1..<bounds.count).map {
            AyahTiming(ayah: $0, start: bounds[$0 - 1], end: bounds[$0], words: [])
        })
    }
}

private struct ReliabilityMeanings: AyahMeaningProviding {
    /// Never answers, like a store that hangs.
    var hangs = false

    func meaning(chapter: Int, ayah: Int) async -> AyahMeaning? {
        if hangs { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        return AyahMeaning(text: "Placeholder meaning number \(ayah).", source: "Test Translation")
    }
}

private final class ReliabilityQueue: ListenQueueResolving, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [Int] = []

    var requested: [Int] { lock.withLock { asked } }

    func item(chapter: Int, reciter: Reciter) async throws -> NowPlayingItem {
        lock.withLock { asked.append(chapter) }
        return reliabilityItem(chapter)
    }
}

private func reliabilityItem(_ chapter: Int) -> NowPlayingItem {
    NowPlayingItem(
        reciter: Reciter(id: 7, name: "Test Reciter", style: nil),
        chapter: chapter,
        chapterName: "Chapter \(chapter)",
        audio: ChapterAudio(
            reciterID: 7,
            chapter: chapter,
            url: URL(string: "https://example.com/audio/\(chapter).mp3")!,
            durationSeconds: 300
        )
    )
}

@MainActor
final class ListenReliabilityTests: XCTestCase {
    private static let suiteName = "ListenReliabilityTests"
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: Self.suiteName)
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private func make(
        hangs: Bool = false,
        readsMeaning: Bool = true
    ) -> (player: ListenPlayer, engine: SimulatedEngine, speaker: SimulatedMeaningSpeaker) {
        let engine = SimulatedEngine(defaultDuration: 300)
        let speaker = SimulatedMeaningSpeaker()
        let player = ListenPlayer(engine: engine, speaker: speaker, defaults: defaults)
        player.timingProvider = ReliabilityTimings()
        player.meaningProvider = ReliabilityMeanings(hangs: hangs)
        player.modes.readsMeaning = readsMeaning
        return (player, engine, speaker)
    }

    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testAnAyahNoticedLateIsReadOnceAndTheNextOneStartsWhole() async {
        let (player, engine, speaker) = make()
        player.play(reliabilityItem(1))
        await player.timingsLoadFinished()
        await player.meaningLookupFinished()

        // The report comes a quarter of a second into ayah 2.
        engine.tick(by: 12.2)
        XCTAssertEqual(speaker.spoken.count, 1)
        XCTAssertEqual(engine.position, 12, accuracy: 0.001)
        speaker.finish()
        XCTAssertTrue(engine.isPlaying)

        // The jump lands a hair early, still inside ayah 1: that is not ayah 1 ending again.
        engine.onEvent?(.progress(position: 11.95, duration: 300))
        engine.onEvent?(.progress(position: 12.05, duration: 300))
        XCTAssertEqual(speaker.spoken.count, 1)
        XCTAssertEqual(player.currentAyah, 2)
        XCTAssertTrue(engine.isPlaying)
    }

    func testAMeaningThatNeverArrivesDoesNotStopTheRecitation() async {
        let (player, engine, speaker) = make(hangs: true)
        player.meaningLookupLimit = 0.05
        player.play(reliabilityItem(1))
        await player.timingsLoadFinished()
        engine.tick(by: 12)
        XCTAssertFalse(engine.isPlaying)
        await wait { engine.isPlaying }
        XCTAssertTrue(engine.isPlaying)
        XCTAssertEqual(speaker.spoken, [])
        player.stop()
    }

    func testAVoiceThatNeverEndsDoesNotStopTheRecitation() async {
        let (player, engine, speaker) = make()
        player.meaningReadLimit = { _ in 0.05 }
        player.play(reliabilityItem(1))
        await player.timingsLoadFinished()
        await player.meaningLookupFinished()
        engine.tick(by: 12)
        XCTAssertEqual(speaker.spoken.count, 1)
        await wait { engine.isPlaying }
        XCTAssertTrue(engine.isPlaying)
        XCTAssertNil(player.speakingMeaning)
        XCTAssertFalse(speaker.isSpeaking)
    }

    func testALateEndReportDoesNotSkipASurah() async {
        let (player, engine, _) = make(readsMeaning: false)
        let queue = ReliabilityQueue()
        player.queueResolver = queue
        player.modes.surahEnd = .playNext
        player.play(reliabilityItem(1))
        engine.tick(by: 300)
        engine.onEvent?(.ended)
        engine.onEvent?(.ended)
        await player.queueLookupFinished()
        XCTAssertEqual(queue.requested, [2])
        XCTAssertEqual(player.item?.chapter, 2)
    }

    func testNextSurahKeepsTheSpotOfTheOneLeft() async {
        let (player, engine, _) = make(readsMeaning: false)
        XCTAssertFalse(player.hasNextSurah)
        player.play(reliabilityItem(1))
        XCTAssertFalse(player.hasNextSurah, "Nothing can look the next one up yet")
        let queue = ReliabilityQueue()
        player.queueResolver = queue
        XCTAssertTrue(player.hasNextSurah)
        engine.tick(by: 100)

        player.nextSurah()
        XCTAssertFalse(engine.isPlaying)
        XCTAssertEqual(player.state, .loading)
        await player.queueLookupFinished()
        XCTAssertEqual(player.item?.chapter, 2)
        XCTAssertEqual(player.position, 0)
        XCTAssertEqual(player.state, .playing)
        XCTAssertEqual(player.savedPosition(reciterID: 7, chapter: 1), 100)

        player.play(reliabilityItem(114))
        XCTAssertFalse(player.hasNextSurah)
    }

    func testRestoredPlayModesReplaceTheOnesInMemory() async throws {
        let (player, _, _) = make(readsMeaning: false)
        var restored = PlayModes()
        restored.ayahRepeat = 5
        restored.surahEnd = .playNext
        defaults.set(try JSONEncoder().encode(restored), forKey: ListenPlayer.modesKey)
        XCTAssertNotEqual(player.modes, restored)
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        await wait { player.modes == restored }
        XCTAssertEqual(player.modes, restored)
    }

    func testARestoredReadingSpeedReplacesTheOneInMemory() async {
        let narrator = NarrationPlayer(engine: SilentNarrationEngine(), defaults: defaults, voiceSource: { [] })
        XCTAssertEqual(narrator.speed, .normal)
        defaults.set(NarrationSpeed.fast.rawValue, forKey: NarrationSpeed.key)
        NotificationCenter.default.post(name: .fiveSkiesBackupRestored, object: nil)
        await wait { narrator.speed == .fast }
        XCTAssertEqual(narrator.speed, .fast)
    }
}
