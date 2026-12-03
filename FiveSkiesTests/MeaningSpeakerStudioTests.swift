import XCTest
@testable import FiveSkies

// The Quran meaning reader with the studio voice: who reads, the fallback to the Apple voice,
// and the completion being called exactly once. All text is placeholder English. No sound.

/// A stand-in for the studio engine: silent, and it can be told to finish or to fail.
/// `lateFinish()` and `lateFailure()` call back even after a stop, like a badly behaved engine.
@MainActor
private final class MeaningFakeStudioEngine: StudioVoiceSpeechEngine {
    var onFinish: (@MainActor () -> Void)?
    var onFailure: (@MainActor () -> Void)?
    var hasVoice = true
    private(set) var spoken: [NarrationSegment] = []
    private(set) var voiceIdentifiers: [String?] = []
    private(set) var speeds: [NarrationSpeed] = []
    private(set) var stopCount = 0
    private(set) var releaseCount = 0
    private(set) var isSpeaking = false

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        guard hasVoice else { return false }
        spoken.append(segment)
        voiceIdentifiers.append(voiceIdentifier)
        speeds.append(speed)
        isSpeaking = true
        return true
    }

    func pause() {}
    func resume() {}

    func stop() {
        stopCount += 1
        isSpeaking = false
    }

    func releaseSession() { releaseCount += 1 }

    func finish() {
        guard isSpeaking else { return }
        isSpeaking = false
        onFinish?()
    }

    func fail() {
        guard isSpeaking else { return }
        isSpeaking = false
        onFailure?()
    }

    func lateFinish() { onFinish?() }
    func lateFailure() { onFailure?() }
}

private final class MeaningThrowingSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    func audio(for text: String, speed: Float) async throws -> Data {
        throw StudioVoiceEngineError.emptyAudio
    }

    func unload() async {}
}

/// Counts what it was asked to make and can be told to fail. Returns one byte of "sound".
private final class MeaningCountingSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    private let lock = NSLock()
    private var texts: [String] = []
    private var unloads = 0
    private let fails: Bool

    init(fails: Bool = false) {
        self.fails = fails
    }

    var madeTexts: [String] {
        lock.lock()
        defer { lock.unlock() }
        return texts
    }

    var unloadCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return unloads
    }

    func audio(for text: String, speed: Float) async throws -> Data {
        record(text)
        if fails { throw StudioVoiceEngineError.emptyAudio }
        return Data([0])
    }

    func unload() async {
        recordUnload()
    }

    private func record(_ text: String) {
        lock.lock()
        texts.append(text)
        lock.unlock()
    }

    private func recordUnload() {
        lock.lock()
        unloads += 1
        lock.unlock()
    }
}

@MainActor
private final class MeaningHarness {
    let apple: SimulatedMeaningSpeaker
    let studio: MeaningFakeStudioEngine
    let flags: MeaningFlags
    let speaker: StudioMeaningSpeaker

    init(wantsStudio: Bool = true, isWarm: Bool = true, stallLimit: TimeInterval? = nil) {
        let apple = SimulatedMeaningSpeaker()
        let studio = MeaningFakeStudioEngine()
        let flags = MeaningFlags()
        flags.wantsStudio = wantsStudio
        flags.isWarm = isWarm
        self.apple = apple
        self.studio = studio
        self.flags = flags
        self.speaker = StudioMeaningSpeaker(
            apple: apple,
            studio: studio,
            wantsStudio: { flags.wantsStudio },
            isWarm: { flags.isWarm },
            warmUp: { flags.warmUps += 1 },
            stallLimit: { _ in stallLimit }
        )
    }
}

@MainActor
private final class MeaningFlags {
    var wantsStudio = true
    var isWarm = true
    var warmUps = 0
}

final class MeaningSpeakerStudioTests: XCTestCase {
    private let text = "A placeholder meaning for the voice. It has two sentences."

    private func arabicLetter() -> String {
        var view = String.UnicodeScalarView()
        if let scalar = Unicode.Scalar(UInt32(0x0627)) {
            view.append(scalar)
        }
        return String(view)
    }

    // MARK: - Completion exactly once

    @MainActor
    func testTheStudioVoiceReadsAndTheCompletionIsCalledOnce() {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak(text) { done += 1 }

        XCTAssertEqual(harness.studio.spoken.map(\.text), [text])
        XCTAssertEqual(harness.studio.spoken.map(\.kind), [.paragraph])
        XCTAssertEqual(harness.studio.voiceIdentifiers, [StudioVoice.voiceIdentifier])
        XCTAssertEqual(harness.studio.speeds, [.normal])
        XCTAssertTrue(harness.apple.spoken.isEmpty)
        XCTAssertEqual(done, 0)

        harness.studio.finish()
        XCTAssertEqual(done, 1)

        // Endings that arrive again are dropped.
        harness.studio.lateFinish()
        harness.studio.lateFailure()
        harness.apple.finish()
        XCTAssertEqual(done, 1)
        XCTAssertEqual(harness.speaker.fallbackCount, 0)
        XCTAssertEqual(harness.flags.warmUps, 0)
    }

    @MainActor
    func testAStudioFailureFallsBackToTheAppleVoiceAndCompletesOnce() {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak(text) { done += 1 }

        harness.studio.fail()
        XCTAssertEqual(done, 0)
        XCTAssertEqual(harness.speaker.fallbackCount, 1)
        XCTAssertEqual(harness.apple.spoken, [text])

        // The studio engine can no longer end this reading.
        harness.studio.lateFinish()
        harness.studio.lateFailure()
        XCTAssertEqual(done, 0)
        XCTAssertEqual(harness.apple.spoken, [text])

        harness.apple.finish()
        XCTAssertEqual(done, 1)
        harness.apple.finish()
        XCTAssertEqual(done, 1)
    }

    @MainActor
    func testWhenTheStudioEngineRefusesTheAppleVoiceReads() {
        let harness = MeaningHarness()
        harness.studio.hasVoice = false
        var done = 0
        harness.speaker.speak(text) { done += 1 }

        XCTAssertTrue(harness.studio.spoken.isEmpty)
        XCTAssertEqual(harness.apple.spoken, [text])
        harness.apple.finish()
        XCTAssertEqual(done, 1)
    }

    @MainActor
    func testStopSilencesBothVoicesAndNoCompletionComesLater() {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak(text) { done += 1 }
        let stopsBefore = harness.studio.stopCount
        harness.speaker.stop()

        XCTAssertGreaterThan(harness.studio.stopCount, stopsBefore)
        XCTAssertFalse(harness.studio.isSpeaking)
        harness.studio.lateFinish()
        harness.studio.lateFailure()
        harness.apple.finish()
        XCTAssertEqual(done, 0)
        XCTAssertTrue(harness.apple.spoken.isEmpty)
        XCTAssertEqual(harness.speaker.fallbackCount, 0)
    }

    @MainActor
    func testStopDuringTheAppleFallbackDropsItsCompletion() {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak(text) { done += 1 }
        harness.studio.fail()
        XCTAssertTrue(harness.apple.isSpeaking)

        harness.speaker.stop()
        XCTAssertFalse(harness.apple.isSpeaking)
        harness.apple.finish()
        XCTAssertEqual(done, 0)
    }

    @MainActor
    func testANewReadingReplacesTheOldOneAndOnlyTheNewCompletionIsCalled() {
        let harness = MeaningHarness()
        var first = 0
        var second = 0
        harness.speaker.speak(text) { first += 1 }
        harness.speaker.speak("Another placeholder meaning.") { second += 1 }

        XCTAssertEqual(harness.studio.spoken.count, 2)
        harness.studio.finish()
        XCTAssertEqual(first, 0)
        XCTAssertEqual(second, 1)
    }

    @MainActor
    func testTextWithNothingToReadCompletesOnceWithoutAnyVoice() async {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak("...") { done += 1 }
        for _ in 0..<200 where done == 0 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(done, 1)
        XCTAssertTrue(harness.studio.spoken.isEmpty)
        XCTAssertTrue(harness.apple.spoken.isEmpty)
    }

    @MainActor
    func testTextWithNothingToReadDoesNotCompleteAfterStop() async {
        let harness = MeaningHarness()
        var done = 0
        harness.speaker.speak("...") { done += 1 }
        harness.speaker.stop()
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(done, 0)
    }

    // MARK: - Who reads

    @MainActor
    func testWithoutTheStudioChoiceTheAppleVoiceReads() {
        let harness = MeaningHarness(wantsStudio: false)
        var done = 0
        harness.speaker.speak(text) { done += 1 }

        XCTAssertTrue(harness.studio.spoken.isEmpty)
        XCTAssertEqual(harness.apple.spoken, [text])
        XCTAssertEqual(harness.flags.warmUps, 0)
        harness.apple.finish()
        XCTAssertEqual(done, 1)
    }

    @MainActor
    func testWhileTheModelIsNotLoadedTheAppleVoiceReadsAndTheModelStartsLoading() {
        let harness = MeaningHarness(isWarm: false)
        var done = 0
        harness.speaker.speak(text) { done += 1 }

        XCTAssertTrue(harness.studio.spoken.isEmpty)
        XCTAssertEqual(harness.apple.spoken, [text])
        XCTAssertEqual(harness.flags.warmUps, 1)
        XCTAssertEqual(harness.speaker.warmUpCount, 1)
        harness.apple.finish()
        XCTAssertEqual(done, 1)

        // Loaded now: the next meaning is read by the studio voice.
        harness.flags.isWarm = true
        harness.speaker.speak(text) { done += 1 }
        XCTAssertEqual(harness.studio.spoken.count, 1)
        XCTAssertEqual(harness.apple.spoken.count, 1)
        XCTAssertEqual(harness.flags.warmUps, 1)
        harness.studio.finish()
        XCTAssertEqual(done, 2)
    }

    @MainActor
    func testAStuckStudioVoiceGivesWayToTheAppleVoice() async {
        let harness = MeaningHarness(stallLimit: 0.05)
        var done = 0
        harness.speaker.speak(text) { done += 1 }
        for _ in 0..<300 where harness.apple.spoken.isEmpty {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(harness.apple.spoken, [text])
        XCTAssertFalse(harness.studio.isSpeaking)
        XCTAssertEqual(harness.speaker.fallbackCount, 1)
        XCTAssertEqual(done, 0)
        harness.apple.finish()
        XCTAssertEqual(done, 1)
    }

    @MainActor
    func testTheStallWatchIsDroppedWhenTheReadingEnds() async {
        let harness = MeaningHarness(stallLimit: 0.05)
        var done = 0
        harness.speaker.speak(text) { done += 1 }
        harness.studio.finish()
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(done, 1)
        XCTAssertTrue(harness.apple.spoken.isEmpty)
        XCTAssertEqual(harness.speaker.fallbackCount, 0)
    }

    /// The real studio engine with a model that always fails: the Apple voice takes over.
    @MainActor
    func testARealEngineErrorFallsBackAndCompletesOnce() async {
        let apple = SimulatedMeaningSpeaker()
        let engine = StudioVoiceEngine(
            synthesizer: MeaningThrowingSynthesizer(),
            isInstalled: { true },
            managesAudioSession: false
        )
        let speaker = StudioMeaningSpeaker(
            apple: apple,
            studio: engine,
            wantsStudio: { true },
            isWarm: { true },
            warmUp: {},
            stallLimit: { _ in nil }
        )
        var done = 0
        speaker.speak(text) { done += 1 }
        for _ in 0..<300 where apple.spoken.isEmpty {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(apple.spoken, [text])
        XCTAssertEqual(speaker.fallbackCount, 1)
        XCTAssertFalse(engine.isBusy)
        XCTAssertEqual(done, 0)
        apple.finish()
        XCTAssertEqual(done, 1)
    }

    // MARK: - Decision rule

    func testTheStudioVoiceIsUsedOnlyWhenChosenAndReady() {
        XCTAssertTrue(StudioVoice.isChosenAndReady(saved: StudioVoice.voiceIdentifier, isReady: true))
        XCTAssertFalse(StudioVoice.isChosenAndReady(saved: StudioVoice.voiceIdentifier, isReady: false))
        XCTAssertFalse(StudioVoice.isChosenAndReady(saved: "com.example.voice", isReady: true))
        XCTAssertFalse(StudioVoice.isChosenAndReady(saved: nil, isReady: true))
        XCTAssertFalse(StudioVoice.isChosenAndReady(saved: nil, isReady: false))
    }

    @MainActor
    func testTheNarratorUsesTheSameRule() {
        let suite = "MeaningSpeakerStudioTests.rule"
        guard let defaults = UserDefaults(suiteName: suite) else {
            XCTFail("No defaults")
            return
        }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        var ready = false
        let player = NarrationPlayer(
            engine: SilentNarrationEngine(),
            defaults: defaults,
            voiceSource: { [] },
            preferredLanguages: { ["en-US"] },
            studioIsReady: { ready }
        )
        XCTAssertFalse(player.usesStudioVoice)
        player.selectVoice(StudioVoice.voiceIdentifier)
        XCTAssertEqual(
            player.usesStudioVoice,
            StudioVoice.isChosenAndReady(saved: player.savedVoiceID, isReady: ready)
        )
        XCTAssertFalse(player.usesStudioVoice)
        ready = true
        XCTAssertTrue(player.usesStudioVoice)
        XCTAssertEqual(
            player.usesStudioVoice,
            StudioVoice.isChosenAndReady(saved: player.savedVoiceID, isReady: ready)
        )
    }

    // MARK: - Status line

    func testTheStatusLineNamesTheVoice() {
        XCTAssertEqual(
            ListenMeaningText.voiceStatus(usesStudio: true, appleVoiceName: "Example"),
            "Voice: Studio voice"
        )
        XCTAssertEqual(
            ListenMeaningText.voiceStatus(usesStudio: false, appleVoiceName: "Example"),
            "Voice: Example"
        )
        XCTAssertEqual(
            ListenMeaningText.voiceStatus(usesStudio: false, appleVoiceName: nil),
            "Voice: none installed"
        )
        XCTAssertEqual(
            ListenMeaningText.voiceStatus(usesStudio: false, appleVoiceName: ""),
            "Voice: none installed"
        )
    }

    func testTheStallLimitGrowsWithTheText() {
        let short = ListenMeaningText.studioStallLimit(for: "Short.")
        let long = ListenMeaningText.studioStallLimit(for: String(repeating: "word ", count: 200))
        XCTAssertGreaterThanOrEqual(short, 20)
        XCTAssertGreaterThan(long, short)
    }

    // MARK: - Sentences and the speech string

    func testALongMeaningIsCutIntoSentencesInOrder() {
        let sentences = (1...6).map { "This is placeholder sentence number \($0) of a long meaning for the voice." }
        let long = sentences.joined(separator: " ")
        let pieces = StudioVoiceQueue.pieces(long)

        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertTrue(pieces.allSatisfy { $0.count <= StudioVoiceQueue.maxPieceLength })
        // Nothing is lost or reordered: the pieces joined give the text back.
        XCTAssertEqual(pieces.joined(separator: " "), long)
    }

    @MainActor
    func testALongMeaningIsOneSegmentAndOneCompletion() {
        let harness = MeaningHarness()
        let long = (1...6).map { "This is placeholder sentence number \($0) of a long meaning." }.joined(separator: " ")
        var done = 0
        harness.speaker.speak(long) { done += 1 }

        XCTAssertEqual(harness.studio.spoken.count, 1)
        XCTAssertEqual(harness.studio.spoken.first?.text, long)
        harness.studio.finish()
        XCTAssertEqual(done, 1)
    }

    func testTheSpeechStringDropsArabicScriptOnly() {
        let mixed = "A placeholder " + arabicLetter() + "meaning."
        let spoken = NarrationText.speechString(mixed)
        XCTAssertEqual(spoken, "A placeholder meaning.")
        XCTAssertTrue(ListenMeaningText.isSpeakable(spoken))
        XCTAssertEqual(NarrationText.speechString("Plain placeholder."), "Plain placeholder.")
    }

    // MARK: - Warm-up

    func testTheModelIsWarmAfterASoundAndColdAfterUnload() async throws {
        let base = MeaningCountingSynthesizer()
        let warm = StudioVoiceWarmSynthesizer(base: base, phrase: "Placeholder warm up.")
        XCTAssertFalse(warm.isWarm)

        _ = try await warm.audio(for: "Placeholder.", speed: 1)
        XCTAssertTrue(warm.isWarm)

        await warm.unload()
        XCTAssertFalse(warm.isWarm)
        XCTAssertEqual(base.unloadCount, 1)
    }

    func testWarmUpMakesTheNeutralPhraseOnce() async {
        let base = MeaningCountingSynthesizer()
        let warm = StudioVoiceWarmSynthesizer(base: base, phrase: "Placeholder warm up.")
        warm.warmUp()
        for _ in 0..<300 where !warm.isWarm {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(warm.isWarm)
        XCTAssertEqual(base.madeTexts, ["Placeholder warm up."])

        // Already warm: nothing more is made.
        warm.warmUp()
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(base.madeTexts.count, 1)
    }

    func testWarmUpStopsTryingAfterRepeatedFailures() async {
        let base = MeaningCountingSynthesizer(fails: true)
        let warm = StudioVoiceWarmSynthesizer(base: base, phrase: "Placeholder warm up.")
        for round in 1...(StudioVoice.failureLimit + 2) {
            warm.warmUp()
            let expected = min(round, StudioVoice.failureLimit)
            for _ in 0..<300 where base.madeTexts.count < expected {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            // Let the failed attempt be recorded before the next one starts.
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertFalse(warm.isWarm)
        XCTAssertEqual(base.madeTexts.count, StudioVoice.failureLimit)
    }
}
