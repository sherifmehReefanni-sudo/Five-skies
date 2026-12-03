import XCTest
@testable import FiveSkies

/// Round D4: pronunciation practice. Pure rules plus the session with fake data and a silent player.
/// Test strings are built from code points; no Arabic in source, no network, no audio.
final class PronounceTests: XCTestCase {
    // MARK: - Synthetic stored text

    private static func scalar(_ value: UInt32) -> String {
        String(UnicodeScalar(value)!)
    }

    /// Letter, mark, letter: a three scalar word.
    private static func word(_ first: UInt32, _ second: UInt32) -> String {
        scalar(first) + scalar(0x064E) + scalar(second)
    }

    /// Three words separated by spaces.
    private static let threeWords = word(0x0628, 0x0627) + " " + word(0x0645, 0x0646) + " " + word(0x0644, 0x0647)

    private static func ayah(sura: Int = 1, number: Int = 2) -> Ayah {
        Ayah(sura: sura, number: number, text: threeWords)
    }

    /// Ayah from 10 to 16 seconds, words at 10-11, 12-13.5 and 14-16.
    private static func timing(ayah: Int = 2, positions: [Int] = [1, 2, 3]) -> AyahTiming {
        let slots: [(Double, Double)] = [(10, 11), (12, 13.5), (14, 16)]
        let words = positions.enumerated().map { index, position in
            WordTiming(position: position, start: slots[index % 3].0, end: slots[index % 3].1)
        }
        return AyahTiming(ayah: ayah, start: 10, end: 16, words: words)
    }

    private func plan(reciterID: Int = 7, timing: AyahTiming? = PronounceTests.timing(), ayah: Ayah = PronounceTests.ayah()) -> PracticePlan? {
        PracticePlan(text: FollowAlongText(ayah: ayah), timing: timing, reciterID: reciterID)
    }

    // MARK: - Plan

    func testPlanHasWordSpansWhenTheAyahLinesUp() throws {
        let built = try XCTUnwrap(plan())
        XCTAssertEqual(built.wordCount, 3)
        XCTAssertNil(built.fallback)
        XCTAssertEqual(built.ayahSpan, PracticeSpan(start: 10, end: 16))
        XCTAssertEqual(built.span(for: .ayah), PracticeSpan(start: 10, end: 16))
    }

    func testWordSpanIsPaddedButStaysInsideTheAyah() throws {
        let built = try XCTUnwrap(plan())
        let pad = PracticePlan.clipPadding
        // Word 1 starts where the ayah starts, so only its end gets room.
        XCTAssertEqual(built.span(for: .word(1)), PracticeSpan(start: 10, end: 11 + pad))
        XCTAssertEqual(built.span(for: .word(2)), PracticeSpan(start: 12 - pad, end: 13.5 + pad))
        // Word 3 ends where the ayah ends.
        XCTAssertEqual(built.span(for: .word(3)), PracticeSpan(start: 14 - pad, end: 16))
        XCTAssertNil(built.span(for: .word(0)))
        XCTAssertNil(built.span(for: .word(4)))
    }

    func testPhraseSpanRunsFromFirstWordToLast() throws {
        let built = try XCTUnwrap(plan())
        let pad = PracticePlan.clipPadding
        XCTAssertEqual(built.span(for: .phrase(2...3)), PracticeSpan(start: 12 - pad, end: 16))
        XCTAssertEqual(built.span(for: .phrase(1...3)), PracticeSpan(start: 10, end: 16))
        XCTAssertNil(built.span(for: .phrase(2...4)))
    }

    func testPlanFallsBackWhenWordCountsDiffer() throws {
        let built = try XCTUnwrap(plan(timing: Self.timing(positions: [1, 2])))
        XCTAssertFalse(built.hasWords)
        XCTAssertEqual(built.fallback, .countMismatch)
        XCTAssertEqual(built.span(for: .ayah), PracticeSpan(start: 10, end: 16))
        XCTAssertNil(built.span(for: .word(1)))
    }

    func testPlanFallsBackWhenWordNumbersHaveAGap() throws {
        let built = try XCTUnwrap(plan(timing: Self.timing(positions: [1, 2, 4])))
        XCTAssertFalse(built.hasWords)
        XCTAssertEqual(built.fallback, .positionGap)
    }

    func testPlanIsAyahOnlyForAyahLevelReciters() throws {
        let reciter = try XCTUnwrap(ReciterHighlight.ayahLevelOnly.first)
        let built = try XCTUnwrap(plan(reciterID: reciter))
        XCTAssertFalse(built.hasWords)
        XCTAssertEqual(built.fallback, .reciterAyahLevel)
    }

    func testPlanIsAyahOnlyForTheFixedAyahList() throws {
        let ref = try XCTUnwrap(ReciterHighlight.ayahLevelAyahs.first)
        let listed = Self.ayah(sura: ref.sura, number: ref.aya)
        let built = try XCTUnwrap(plan(timing: Self.timing(ayah: ref.aya), ayah: listed))
        XCTAssertFalse(built.hasWords)
    }

    func testNoPlanWithoutATimingOrWithABadOne() {
        XCTAssertNil(plan(timing: nil))
        XCTAssertNil(plan(timing: AyahTiming(ayah: 2, start: 5, end: 5, words: [])))
        XCTAssertNil(plan(timing: AyahTiming(ayah: 2, start: .nan, end: 5, words: [])))
    }

    func testAWordHeardTwiceUsesItsFirstTime() throws {
        let repeated = AyahTiming(ayah: 2, start: 10, end: 20, words: [
            WordTiming(position: 1, start: 10, end: 11),
            WordTiming(position: 2, start: 12, end: 13),
            WordTiming(position: 1, start: 13, end: 14),
            WordTiming(position: 2, start: 14, end: 15),
            WordTiming(position: 3, start: 16, end: 18),
        ])
        let built = try XCTUnwrap(plan(timing: repeated))
        XCTAssertEqual(built.wordSpans, [
            PracticeSpan(start: 10, end: 11),
            PracticeSpan(start: 12, end: 13),
            PracticeSpan(start: 16, end: 18),
        ])
    }

    func testWordWithAnUnusableTimeMakesThePlanFallBack() throws {
        let broken = AyahTiming(ayah: 2, start: 10, end: 16, words: [
            WordTiming(position: 1, start: 10, end: 11),
            WordTiming(position: 2, start: 13, end: 13),
            WordTiming(position: 3, start: 14, end: 16),
        ])
        let built = try XCTUnwrap(plan(timing: broken))
        XCTAssertFalse(built.hasWords)
        XCTAssertEqual(built.fallback, .noWordTimings)
    }

    func testWordAtTime() throws {
        let built = try XCTUnwrap(plan())
        XCTAssertEqual(built.word(at: 10), 1)
        XCTAssertEqual(built.word(at: 10.99), 1)
        XCTAssertNil(built.word(at: 11.5))
        XCTAssertEqual(built.word(at: 12.2), 2)
        XCTAssertEqual(built.word(at: 15.9), 3)
        XCTAssertNil(built.word(at: 16))
        XCTAssertNil(built.word(at: .nan))
    }

    // MARK: - Selection

    func testSelectionStartsOnTheWholeAyah() {
        let selection = PracticeSelection()
        XCTAssertEqual(selection.scope(wordCount: 3), .ayah)
        XCTAssertEqual(selection.summary(wordCount: 3), "The whole ayah")
        XCTAssertFalse(selection.includes(1, wordCount: 3))
    }

    func testTappingAWordMovesToOneWord() {
        var selection = PracticeSelection()
        selection.tap(2, wordCount: 3)
        XCTAssertEqual(selection.mode, .word)
        XCTAssertEqual(selection.scope(wordCount: 3), .word(2))
        XCTAssertTrue(selection.includes(2, wordCount: 3))
        XCTAssertEqual(selection.summary(wordCount: 3), "Word 2 of 3")
        selection.tap(9, wordCount: 3)
        XCTAssertEqual(selection.scope(wordCount: 3), .word(2))
    }

    func testStepStopsAtBothEnds() {
        var selection = PracticeSelection()
        XCTAssertTrue(selection.step(by: 1, wordCount: 3))
        XCTAssertEqual(selection.scope(wordCount: 3), .word(2))
        XCTAssertTrue(selection.step(by: 1, wordCount: 3))
        XCTAssertFalse(selection.step(by: 1, wordCount: 3))
        XCTAssertEqual(selection.scope(wordCount: 3), .word(3))
        XCTAssertTrue(selection.step(by: -5, wordCount: 3))
        XCTAssertEqual(selection.scope(wordCount: 3), .word(1))
        XCTAssertFalse(selection.step(by: -1, wordCount: 3))
        XCTAssertFalse(selection.step(by: 1, wordCount: 0))
    }

    func testPhraseNeedsTwoTapsAndAcceptsEitherOrder() {
        var selection = PracticeSelection()
        selection.mode = .phrase
        XCTAssertNil(selection.scope(wordCount: 5))
        XCTAssertEqual(selection.summary(wordCount: 5), "Tap the first word, then the last")
        selection.tap(4, wordCount: 5)
        XCTAssertNil(selection.scope(wordCount: 5))
        XCTAssertTrue(selection.includes(4, wordCount: 5))
        XCTAssertEqual(selection.summary(wordCount: 5), "Now tap the last word")
        selection.tap(2, wordCount: 5)
        XCTAssertEqual(selection.scope(wordCount: 5), .phrase(2...4))
        XCTAssertTrue(selection.includes(3, wordCount: 5))
        XCTAssertFalse(selection.includes(5, wordCount: 5))
        XCTAssertEqual(selection.summary(wordCount: 5), "Words 2 to 4")
        // A third tap starts a new phrase.
        selection.tap(5, wordCount: 5)
        XCTAssertNil(selection.scope(wordCount: 5))
        XCTAssertEqual(selection.phraseStart, 5)
    }

    func testOneWordModeWithNoWordsHasNoScope() {
        var selection = PracticeSelection()
        selection.mode = .word
        XCTAssertNil(selection.scope(wordCount: 0))
    }

    // MARK: - Small rules

    func testRatesAreSlowToNormalOnly() {
        XCTAssertEqual(PracticeRate.choices, [0.5, 0.75, 1])
        XCTAssertEqual(PracticeRate.nearest(0.1), 0.5)
        XCTAssertEqual(PracticeRate.nearest(0.7), 0.75)
        XCTAssertEqual(PracticeRate.nearest(3), 1)
        XCTAssertEqual(PracticeRate.nearest(.nan), 1)
        XCTAssertEqual(PracticeRate.choices.map(PracticeRate.label), ["0.5x", "0.75x", "1x"])
    }

    func testMicrophoneLineMustBePresentAndNotBlank() {
        XCTAssertFalse(MicrophoneUsage.isDeclared(in: nil))
        XCTAssertFalse(MicrophoneUsage.isDeclared(in: [:]))
        XCTAssertFalse(MicrophoneUsage.isDeclared(in: [MicrophoneUsage.infoKey: "  "]))
        XCTAssertFalse(MicrophoneUsage.isDeclared(in: [MicrophoneUsage.infoKey: 3]))
        XCTAssertTrue(MicrophoneUsage.isDeclared(in: [MicrophoneUsage.infoKey: "Used to record your practice."]))
    }

    func testRecordingsLiveInOneTempFolderAndAreRemoved() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("pronounce-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let files = PracticeRecordingFiles(base: base)
        XCTAssertEqual(files.count(), 0)
        files.removeAll()
        let first = try files.newFileURL()
        let second = try files.newFileURL()
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(first.deletingLastPathComponent().lastPathComponent, PracticeRecordingFiles.folderName)
        XCTAssertEqual(first.pathExtension, PracticeRecordingFiles.fileExtension)
        try Data([1, 2, 3]).write(to: first)
        try Data([4]).write(to: second)
        XCTAssertEqual(files.count(), 2)
        files.removeAll()
        XCTAssertEqual(files.count(), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.folder.path))
    }

    func testCompareOrderIsReciterThenMine() {
        XCTAssertEqual(CompareStep.next(after: .reciter), .mine)
        XCTAssertNil(CompareStep.next(after: .mine))
    }

    func testLastAyahIsClampedToRealNumbers() {
        let counts = [7, 286, 200]
        XCTAssertTrue(PronounceLastAyah.clamped(sura: 2, ayah: 255, suraCounts: counts) == (sura: 2, ayah: 255))
        XCTAssertTrue(PronounceLastAyah.clamped(sura: 1, ayah: 99, suraCounts: counts) == (sura: 1, ayah: 7))
        XCTAssertTrue(PronounceLastAyah.clamped(sura: 0, ayah: 0, suraCounts: counts) == (sura: 1, ayah: 1))
        XCTAssertTrue(PronounceLastAyah.clamped(sura: 500, ayah: 1, suraCounts: counts) == (sura: 3, ayah: 1))
        XCTAssertTrue(PronounceLastAyah.clamped(sura: 4, ayah: 4, suraCounts: []) == (sura: 1, ayah: 1))
    }

    func testReciterChoice() {
        let list = FakeListenCatalog.sampleReciters
        // Reciter 1 is ayah level only; 2 and 3 are measured as word by word.
        XCTAssertEqual(PronounceReciterChoice.pick(savedID: 1, in: list)?.id, 1)
        XCTAssertEqual(PronounceReciterChoice.pick(savedID: nil, in: list)?.id, 2)
        XCTAssertEqual(PronounceReciterChoice.pick(savedID: 99, in: list)?.id, 2)
        XCTAssertNil(PronounceReciterChoice.pick(savedID: nil, in: []))
        XCTAssertEqual(PronounceReciterChoice.pickWordByWord(savedID: 1, in: list)?.id, 2)
        XCTAssertEqual(PronounceReciterChoice.pickWordByWord(savedID: 3, in: list)?.id, 3)
        let unmeasured = [Reciter(id: 9_999, name: "Reciter Nine", style: nil)]
        XCTAssertEqual(PronounceReciterChoice.pick(savedID: nil, in: unmeasured)?.id, 9_999)
        XCTAssertNil(PronounceReciterChoice.pickWordByWord(savedID: nil, in: unmeasured))
    }

    func testClipRuleOnlyFillsInForWordsWithoutARecording() {
        let withAudio = AyahWordRow(position: 1, arabic: nil, meaning: nil, transliteration: nil, audioURL: URL(string: "https://example.com/a.mp3"))
        let without = AyahWordRow(position: 2, arabic: nil, meaning: nil, transliteration: nil, audioURL: nil)
        XCTAssertFalse(AyahWordClipRule.needsClips(aligned: true, rows: [withAudio]))
        XCTAssertTrue(AyahWordClipRule.needsClips(aligned: true, rows: [withAudio, without]))
        XCTAssertFalse(AyahWordClipRule.needsClips(aligned: false, rows: [without]))

        XCTAssertTrue(AyahWordClipRule.offersClip(hasWordRecording: false, sheetAligned: true, planWordCount: 3, position: 2))
        XCTAssertFalse(AyahWordClipRule.offersClip(hasWordRecording: true, sheetAligned: true, planWordCount: 3, position: 2))
        XCTAssertFalse(AyahWordClipRule.offersClip(hasWordRecording: false, sheetAligned: false, planWordCount: 3, position: 2))
        XCTAssertFalse(AyahWordClipRule.offersClip(hasWordRecording: false, sheetAligned: true, planWordCount: 0, position: 2))
        XCTAssertFalse(AyahWordClipRule.offersClip(hasWordRecording: false, sheetAligned: true, planWordCount: 3, position: 4))
    }

    func testInterfaceTextAvoidsClaimsAndCredits() {
        XCTAssertEqual(PronounceText.credit(reciterName: "Reciter One"), "Reciter One \u{00B7} Quran Foundation")
        XCTAssertNil(PronounceText.reasonLine(nil))
        XCTAssertEqual(PronounceText.reasonLine(.countMismatch), PronounceText.ayahOnlyLine)
        XCTAssertEqual(PronounceCardModel.learn.title, PronounceText.title)
        XCTAssertEqual(PronounceCardModel.learn.identifier, "learnPronounce")
    }

    // MARK: - Session (fake catalog, fake timings, silent player)

    @MainActor
    private func makeSession(
        savedReciter: Int? = nil,
        withTimings: Bool = true,
        wordClipsOnly: Bool = false
    ) -> (session: PronounceSession, pauses: PauseCounter) {
        let suite = "PronounceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        if let savedReciter {
            defaults.set(savedReciter, forKey: QuranListenModel.reciterKey)
        }
        let pauses = PauseCounter()
        let timings: (any SurahTimingProviding)? = withTimings
            ? FakeSurahTimingProvider(wordCounts: { _ in [3, 3] })
            : nil
        let session = PronounceSession(
            ayah: Self.ayah(sura: 1, number: 2),
            catalog: FakeListenCatalog(),
            timingProvider: timings,
            defaults: defaults,
            player: PronouncePlayer(isSilent: true),
            wantsWordClipsOnly: wordClipsOnly,
            pauseRecitation: { pauses.count += 1 }
        )
        return (session: session, pauses: pauses)
    }

    @MainActor
    func testSessionLoadsAWordByWordReciterAndPlaysATappedWord() async {
        let made = makeSession()
        let session = made.session
        await session.load()
        XCTAssertEqual(session.loadState, .ready)
        XCTAssertEqual(session.reciter?.id, 2)
        XCTAssertEqual(session.wordCount, 3)
        XCTAssertTrue(session.canPlay)
        XCTAssertEqual(session.credit, "Reciter Two \u{00B7} Quran Foundation")

        session.tapWord(2)
        XCTAssertEqual(session.selection.scope(wordCount: 3), .word(2))
        XCTAssertTrue(session.player.isActive)
        XCTAssertEqual(session.player.phase, .playing)
        XCTAssertEqual(made.pauses.count, 1)
        XCTAssertEqual(session.playingWord(at: session.player.position + 0.2, isPlaying: true), 2)
        XCTAssertNil(session.playingWord(at: session.player.position + 0.2, isPlaying: false))

        session.player.simulateEnd()
        XCTAssertFalse(session.player.isActive)
        XCTAssertEqual(session.player.phase, .ready)
    }

    @MainActor
    func testSessionStepAndToggle() async {
        let session = makeSession().session
        await session.load()
        session.step(by: 1)
        XCTAssertEqual(session.selection.scope(wordCount: 3), .word(2))
        XCTAssertTrue(session.player.isActive)
        session.toggle()
        XCTAssertFalse(session.player.isActive)
        session.toggle()
        XCTAssertTrue(session.player.isActive)
        session.close()
        XCTAssertEqual(session.player.phase, .idle)
    }

    @MainActor
    func testSavedAyahLevelReciterGivesTheWholeAyahOnly() async {
        let session = makeSession(savedReciter: 1).session
        await session.load()
        XCTAssertEqual(session.loadState, .ready)
        XCTAssertEqual(session.reciter?.id, 1)
        XCTAssertFalse(session.hasWords)
        session.setMode(.word)
        XCTAssertEqual(session.selection.mode, .ayah)
        session.tapWord(1)
        XCTAssertFalse(session.player.isActive)
        session.play()
        XCTAssertTrue(session.player.isActive)
    }

    @MainActor
    func testWordClipSessionSkipsAnAyahLevelReciter() async {
        let session = makeSession(savedReciter: 1, wordClipsOnly: true).session
        await session.load()
        XCTAssertEqual(session.reciter?.id, 2)
        XCTAssertTrue(session.hasWords)
        session.playWordOnce(3)
        XCTAssertTrue(session.player.isActive)
        // The listener's own choice is untouched.
        XCTAssertEqual(session.selection, PracticeSelection())
        session.playWordOnce(9)
    }

    @MainActor
    func testSessionWithoutTimingsSaysItNeedsAConnection() async {
        let session = makeSession(withTimings: false).session
        await session.load()
        XCTAssertEqual(session.loadState, .unavailable(PronounceText.needsConnectionLine))
        XCTAssertFalse(session.canPlay)
        session.play()
        XCTAssertFalse(session.player.isActive)
    }

    @MainActor
    func testRepeatSwitchAndSpeedReachThePlayer() async {
        let session = makeSession().session
        await session.load()
        session.setRate(0.6)
        XCTAssertEqual(session.rate, 0.5)
        session.setLoops(true)
        session.play()
        session.player.simulateEnd()
        // Repeating: still active during the quiet moment before the next round.
        XCTAssertTrue(session.player.isActive)
        session.stop()
        XCTAssertFalse(session.player.isActive)
    }

    @MainActor
    func testRecorderIsHiddenWithoutTheMicrophoneLine() {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("pronounce-tests-\(UUID().uuidString)", isDirectory: true)
        let recorder = PronounceRecorder(files: PracticeRecordingFiles(base: base), isAvailable: false, usesAudioSession: false)
        XCTAssertFalse(recorder.isAvailable)
        recorder.startRecording {}
        XCTAssertEqual(recorder.phase, .idle)
        XCTAssertFalse(recorder.hasRecording)
        recorder.beginCompare()
        XCTAssertNil(recorder.compareStep)
        recorder.reciterFinished()
        recorder.playMine()
        XCTAssertEqual(recorder.phase, .idle)
        recorder.tearDown()
    }
}

/// Counts calls to the "pause the recitation" hook.
final class PauseCounter: @unchecked Sendable {
    var count = 0
}
