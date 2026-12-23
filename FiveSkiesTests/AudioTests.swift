import Combine
import XCTest
@testable import FiveSkies

// One sound at a time (FiveSkies/Audio): the policy table, the coordinator with stand-ins for iOS,
// and the real players on top of it. No sound and no network. Every text is a placeholder.

@MainActor
final class RecordingAudioSession: AudioSessionControlling {
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)?
    /// False acts like iOS refusing the session, for example during a phone call.
    var allows = true
    private(set) var setups: [AudioSessionSetup] = []
    private(set) var deactivateCount = 0
    private(set) var isHolding = false
    private var stillUnused: (@MainActor () -> Bool)?

    func activate(_ setup: AudioSessionSetup) -> Bool {
        setups.append(setup)
        return allows
    }

    func deactivate(stillUnused: @escaping @MainActor () -> Bool) {
        deactivateCount += 1
        self.stillUnused = stillUnused
    }

    func setSilentHold(_ isOn: Bool) {
        isHolding = isOn
    }

    /// What the live session asks a moment later, before it lets go.
    var wouldLetGo: Bool { stillUnused?() ?? false }
}

@MainActor
final class RecordingLockScreen: AudioLockScreenControlling {
    var onCommand: (@MainActor (AudioCommand) -> Void)?
    private(set) var controls: AudioControls?
    private(set) var shown: AudioNowPlayingInfo?
    private(set) var connectCount = 0

    func connect(_ controls: AudioControls?) {
        self.controls = controls
        connectCount += 1
    }

    func show(_ info: AudioNowPlayingInfo?) {
        shown = info
    }

    var title: String? {
        (shown as? ListenNowPlayingInfo)?.title
            ?? (shown as? NarrationBackgroundNowPlayingInfo)?.title
            ?? (shown as? PlaceholderInfo)?.name
    }
}

/// A coordinator with recorders in place of iOS.
@MainActor
struct AudioStage {
    let session = RecordingAudioSession()
    let lockScreen = RecordingLockScreen()
    let coordinator: AudioCoordinator

    init() {
        coordinator = AudioCoordinator(session: session, lockScreen: lockScreen)
    }
}

private struct PlaceholderInfo: AudioNowPlayingInfo {
    let name: String
    var dictionary: [String: Any] { [:] }
}

@MainActor
private final class FakeClient: AudioClient {
    var audioSource: AudioSource
    private let coordinator: AudioCoordinator
    private(set) var log: [String] = []

    init(_ source: AudioSource, _ coordinator: AudioCoordinator) {
        audioSource = source
        self.coordinator = coordinator
    }

    func audioPause() { log.append("pause") }

    func audioStop() {
        log.append("stop")
        coordinator.end(self)
    }

    func audioInterruptionBegan() { log.append("began") }
    func audioInterruptionEnded(shouldResume: Bool) { log.append("ended \(shouldResume)") }
    func audioOutputRemoved() { log.append("removed") }
    func audioCommand(_ command: AudioCommand) { log.append("\(command)") }
}

// MARK: - Policy

final class AudioPolicyTests: XCTestCase {
    func testTheWholeTable() {
        // Columns: recitation, meaning, narration, word, practice, recording, adhan.
        let expected: [AudioSource: [AudioReaction]] = [
            .recitation: [.stop, .keep, .pause, .pause, .pause, .pause, .pause],
            .meaning: [.stop, .stop, .stop, .stop, .stop, .stop, .stop],
            .narration: [.stop, .stop, .stop, .pause, .pause, .stop, .stop],
            .word: [.stop, .stop, .stop, .stop, .stop, .stop, .stop],
            .practice: [.stop, .stop, .stop, .stop, .stop, .stop, .stop],
            .recording: [.stop, .stop, .stop, .stop, .stop, .stop, .stop],
            .adhan: [.stop, .stop, .stop, .stop, .stop, .stop, .stop],
        ]
        for current in AudioSource.allCases {
            let row = AudioSource.allCases.map { AudioPolicy.reaction(of: current, whenStarting: $0) }
            XCTAssertEqual(row, expected[current], "\(current)")
        }
    }

    func testOnlyAMeaningIsEverHeardAlongsideAnotherSound() {
        for current in AudioSource.allCases {
            for next in AudioSource.allCases where AudioPolicy.reaction(of: current, whenStarting: next) == .keep {
                XCTAssertEqual(current, .recitation)
                XCTAssertEqual(next, .meaning)
            }
        }
    }

    func testSessionAndLockScreenButtons() {
        XCTAssertEqual(AudioPolicy.sessionSetup(for: .recording), .recording)
        XCTAssertEqual(AudioPolicy.sessionSetup(for: .adhan), .playback)
        XCTAssertEqual(AudioPolicy.sessionSetup(for: .recitation), .spoken)
        XCTAssertEqual(AudioPolicy.controls(for: .recitation), .recitation)
        XCTAssertEqual(AudioPolicy.controls(for: .narration), .narration)
        for source in [AudioSource.word, .practice, .recording, .adhan] {
            XCTAssertNil(AudioPolicy.controls(for: source))
        }
    }
}

// MARK: - Coordinator

@MainActor
final class AudioCoordinatorTests: XCTestCase {
    func testAWordPausesTheRecitationWhichGetsTheLockScreenBack() {
        let stage = AudioStage()
        let recitation = FakeClient(.recitation, stage.coordinator)
        let word = FakeClient(.word, stage.coordinator)
        XCTAssertTrue(stage.coordinator.begin(recitation))
        stage.coordinator.publish(PlaceholderInfo(name: "recitation"), for: recitation)
        XCTAssertEqual(stage.lockScreen.controls, .recitation)
        XCTAssertEqual(stage.lockScreen.title, "recitation")

        XCTAssertTrue(stage.coordinator.begin(word))
        XCTAssertEqual(recitation.log, ["pause"])
        XCTAssertEqual(stage.coordinator.current, .word)
        XCTAssertNil(stage.lockScreen.controls, "No button may start something over the word")
        XCTAssertNil(stage.lockScreen.shown)

        stage.coordinator.end(word)
        XCTAssertNil(stage.coordinator.current)
        XCTAssertEqual(stage.lockScreen.controls, .recitation)
        XCTAssertEqual(stage.lockScreen.title, "recitation")
        XCTAssertEqual(recitation.log, ["pause"], "It never starts again by itself")
        XCTAssertTrue(stage.session.wouldLetGo)

        stage.lockScreen.onCommand?(.play)
        XCTAssertEqual(recitation.log, ["pause", "play"])
    }

    func testTheAdhanAndARecordingSilenceEverything() {
        for loud in [AudioSource.adhan, .recording] {
            for quiet in [AudioSource.recitation, .narration, .word, .practice] {
                let stage = AudioStage()
                let first = FakeClient(quiet, stage.coordinator)
                let second = FakeClient(loud, stage.coordinator)
                stage.coordinator.begin(first)
                stage.coordinator.begin(second)
                XCTAssertEqual(first.log, [quiet == .recitation ? "pause" : "stop"])
                XCTAssertTrue(stage.coordinator.isOwner(second))
                XCTAssertEqual(stage.session.setups.last, AudioPolicy.sessionSetup(for: loud))
                XCTAssertNil(stage.lockScreen.controls)
            }
        }
    }

    func testTheSessionIsLetGoOnlyWhenNothingTookItAgain() {
        let stage = AudioStage()
        let first = FakeClient(.word, stage.coordinator)
        let second = FakeClient(.word, stage.coordinator)
        stage.coordinator.begin(first)
        stage.coordinator.end(first)
        XCTAssertEqual(stage.session.deactivateCount, 1)
        stage.coordinator.begin(second)
        XCTAssertFalse(stage.session.wouldLetGo)
        // Ending again, or ending something that has already given way, changes nothing.
        stage.coordinator.end(first)
        XCTAssertTrue(stage.coordinator.isOwner(second))
        XCTAssertEqual(stage.session.deactivateCount, 1)
    }

    func testARefusedSessionIsReported() {
        let stage = AudioStage()
        stage.session.allows = false
        XCTAssertFalse(stage.coordinator.begin(FakeClient(.word, stage.coordinator)))
    }

    func testInterruptionsAndUnpluggedHeadphonesReachTheOwnerOnly() {
        let stage = AudioStage()
        let recitation = FakeClient(.recitation, stage.coordinator)
        let narration = FakeClient(.narration, stage.coordinator)
        stage.coordinator.begin(recitation)
        stage.coordinator.begin(narration)
        stage.session.onEvent?(.interruptionBegan)
        stage.session.onEvent?(.interruptionEnded(shouldResume: true))
        stage.session.onEvent?(.outputDeviceRemoved)
        XCTAssertEqual(narration.log, ["began", "ended true", "removed"])
        XCTAssertEqual(recitation.log, ["pause"])
    }

    func testAnInterruptedSoundDoesNotComeBackOverANewOne() {
        let stage = AudioStage()
        let recitation = FakeClient(.recitation, stage.coordinator)
        let adhan = FakeClient(.adhan, stage.coordinator)
        stage.coordinator.begin(recitation)
        stage.session.onEvent?(.interruptionBegan)
        stage.coordinator.begin(adhan)
        stage.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(recitation.log, ["began", "pause"])
        XCTAssertEqual(adhan.log, [])
    }

    func testAMeaningIsAdmittedOnlyDuringARecitation() {
        let stage = AudioStage()
        XCTAssertFalse(stage.coordinator.admits(.meaning))
        let narration = FakeClient(.narration, stage.coordinator)
        stage.coordinator.begin(narration)
        XCTAssertFalse(stage.coordinator.admits(.meaning))
        let recitation = FakeClient(.recitation, stage.coordinator)
        stage.coordinator.begin(recitation)
        XCTAssertTrue(stage.coordinator.admits(.meaning))
        XCTAssertFalse(stage.coordinator.admits(.word), "Only a guest is admitted")
    }

    func testOnlyTheOwnerHoldsTheAppAwake() {
        let stage = AudioStage()
        let recitation = FakeClient(.recitation, stage.coordinator)
        let word = FakeClient(.word, stage.coordinator)
        stage.coordinator.begin(recitation)
        stage.coordinator.holdThroughSilence(true, for: recitation)
        XCTAssertTrue(stage.session.isHolding)
        stage.coordinator.begin(word)
        XCTAssertFalse(stage.session.isHolding)
        stage.coordinator.holdThroughSilence(true, for: recitation)
        XCTAssertFalse(stage.session.isHolding)
    }

    func testOneClientCanGoFromPlayingToRecording() {
        let stage = AudioStage()
        let recorder = FakeClient(.practice, stage.coordinator)
        stage.coordinator.begin(recorder)
        recorder.audioSource = .recording
        stage.coordinator.begin(recorder)
        XCTAssertEqual(stage.session.setups, [.spoken, .recording])
        XCTAssertEqual(stage.coordinator.current, .recording)
        XCTAssertEqual(recorder.log, [])
    }
}

// MARK: - The real players together

@MainActor
final class AudioPlayersTogetherTests: XCTestCase {
    private static let suiteName = "AudioPlayersTogetherTests"

    private struct Players {
        let stage: AudioStage
        let recitation: ListenPlayer
        let narrator: NarrationPlayer
        let voice: SilentNarrationEngine
        let queue: NarrationQueue
        let practice: PronouncePlayer
        let bridge: NarrationBackgroundBridge
    }

    private func makePlayers() -> Players {
        let stage = AudioStage()
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        let voice = SilentNarrationEngine()
        let narrator = NarrationPlayer(
            engine: voice,
            defaults: defaults,
            voiceSource: {
                [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice", language: "en-US", quality: .basic)]
            },
            preferredLanguages: { ["en-US"] }
        )
        let bridge = NarrationBackgroundBridge(player: narrator, coordinator: stage.coordinator)
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: narrator))
        bridge.attach(queue: queue)
        return Players(
            stage: stage,
            recitation: ListenPlayer(
                engine: SimulatedEngine(defaultDuration: 300),
                system: LiveListenSystem(coordinator: stage.coordinator),
                defaults: defaults
            ),
            narrator: narrator,
            voice: voice,
            queue: queue,
            practice: PronouncePlayer(isSilent: true, coordinator: stage.coordinator),
            bridge: bridge
        )
    }

    private func surah(_ chapter: Int = 1) -> NowPlayingItem {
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

    private func parts(_ count: Int) -> [NarrationSegment] {
        (0..<count).map { NarrationSegment(id: "part-\($0)", text: "Placeholder paragraph number \($0).") }
    }

    private func item(_ id: String) -> NarrationQueueItem {
        let text = parts(1)
        return NarrationQueueItem(id: id, title: "Item \(id)") { text }
    }

    private func practise(_ player: PronouncePlayer) {
        player.load(url: URL(string: "https://example.com/audio/1.mp3")!)
        player.play(span: PracticeSpan(start: 1, end: 2), rate: 1, loops: false)
    }

    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testAPractisedWordPausesTheRecitationAndItCanGoOn() {
        let p = makePlayers()
        p.recitation.play(surah())
        practise(p.practice)
        XCTAssertEqual(p.recitation.state, .paused)
        XCTAssertNotNil(p.recitation.item)
        XCTAssertTrue(p.practice.isPlaying)

        p.recitation.resume()
        XCTAssertEqual(p.recitation.state, .playing)
        XCTAssertFalse(p.practice.isActive)
        XCTAssertEqual(p.stage.coordinator.current, .recitation)
    }

    func testAWordRecordingPausesTheRecitationAndGivesTheSoundBack() {
        let p = makePlayers()
        let word = AyahWordAudio(coordinator: p.stage.coordinator)
        // No such file: nothing is heard and nothing is fetched.
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-word.mp3")
        p.recitation.play(surah())
        word.play(position: 3, url: missing)
        XCTAssertEqual(word.playingPosition, 3)
        XCTAssertEqual(p.recitation.state, .paused)
        XCTAssertEqual(p.stage.coordinator.current, .word)

        // Tapped again: it stops, and the recitation waits for the listener.
        word.toggle(position: 3, url: missing)
        XCTAssertNil(word.playingPosition)
        XCTAssertNil(p.stage.coordinator.current)
        XCTAssertEqual(p.recitation.state, .paused)
        XCTAssertEqual(p.stage.lockScreen.title, "Chapter 1")

        // During a phone call it does not pretend to play.
        p.stage.session.allows = false
        word.play(position: 3, url: missing)
        XCTAssertNil(word.playingPosition)
        XCTAssertNil(p.stage.coordinator.current)
    }

    /// Offline, or a file that is gone: the word goes dark and the recitation gets the lock screen back.
    func testAWordThatCannotOpenGivesTheSoundBackByItself() async {
        let p = makePlayers()
        let word = AyahWordAudio(coordinator: p.stage.coordinator)
        p.recitation.play(surah())
        word.play(position: 3, url: FileManager.default.temporaryDirectory.appendingPathComponent("no-such-word.mp3"))
        for _ in 0..<1_000 where word.playingPosition != nil {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(word.playingPosition)
        XCTAssertNil(p.stage.coordinator.current)
        XCTAssertEqual(p.stage.lockScreen.controls, .recitation)
    }

    /// "The reciter, then me" ends when the reciter's part is cut off, so the listener's own take
    /// never plays later by itself.
    func testACutOffStretchIsNotAFinishedOne() {
        let p = makePlayers()
        var finished = 0
        var cutOff = 0
        p.practice.onFinished = { finished += 1 }
        p.practice.onCutOff = { cutOff += 1 }

        practise(p.practice)
        p.stage.session.onEvent?(.outputDeviceRemoved)
        XCTAssertFalse(p.practice.isActive)
        XCTAssertEqual([finished, cutOff], [0, 1])

        practise(p.practice)
        p.recitation.play(surah())
        XCTAssertEqual([finished, cutOff], [0, 2])

        practise(p.practice)
        p.practice.simulateEnd()
        p.practice.stop()
        XCTAssertEqual([finished, cutOff], [1, 2])
    }

    func testAPractisedWordPausesTheQueueAndItCanGoOn() async {
        let p = makePlayers()
        p.queue.start(id: "list", items: [item("a"), item("b")])
        await wait { p.queue.phase == .playing }
        practise(p.practice)
        XCTAssertEqual(p.narrator.state, .paused)
        XCTAssertEqual(p.queue.phase, .playing)
        p.practice.simulateEnd()
        p.narrator.resume()
        XCTAssertEqual(p.narrator.state, .playing)
        XCTAssertEqual(p.voice.spoken.count, 2, "The part is read again from its start")
    }

    func testNarrationPausesTheRecitationAndTheRecitationStopsTheQueue() async {
        let p = makePlayers()
        p.recitation.play(surah())
        p.queue.start(id: "list", items: [item("a"), item("b")])
        await wait { p.queue.phase == .playing }
        XCTAssertEqual(p.recitation.state, .paused)
        await wait { p.stage.lockScreen.title == "Item a" }
        XCTAssertEqual(p.stage.lockScreen.title, "Item a")

        p.recitation.resume()
        XCTAssertEqual(p.recitation.state, .playing)
        XCTAssertEqual(p.queue.phase, .idle)
        XCTAssertEqual(p.narrator.state, .idle)
        XCTAssertEqual(p.stage.lockScreen.title, "Chapter 1")
        XCTAssertEqual(p.stage.session.deactivateCount, 0, "The recitation is using the session")
    }

    func testTheQueueKeepsTheSoundBetweenTwoItemsAndGivesItBackAtTheEnd() async {
        let p = makePlayers()
        p.queue.start(id: "list", items: [item("a"), item("b")])
        await wait { p.queue.phase == .playing }
        p.voice.finish()
        XCTAssertEqual(p.stage.coordinator.current, .narration)
        XCTAssertTrue(p.stage.session.isHolding)
        await wait { p.queue.index == 1 && p.queue.phase == .playing }
        XCTAssertEqual(p.stage.session.deactivateCount, 0)
        p.voice.finish()
        await wait { p.queue.phase == .idle }
        XCTAssertNil(p.stage.coordinator.current)
        XCTAssertEqual(p.stage.session.deactivateCount, 1)
        XCTAssertNil(p.stage.lockScreen.controls)
    }

    func testUnplugAndStopAlsoWorkBetweenTwoItems() async {
        for ends in [true, false] {
            let p = makePlayers()
            let slow = NarrationQueueItem(id: "slow", title: "Slow") {
                try? await Task.sleep(nanoseconds: 300_000_000)
                return [NarrationSegment(id: "x", text: "Placeholder.")]
            }
            p.queue.start(id: "list", items: [item("a"), slow])
            await wait { p.queue.phase == .playing }
            p.voice.finish()
            await wait { p.queue.phase == .loading }
            if ends {
                p.stage.session.onEvent?(.outputDeviceRemoved)
            } else {
                p.stage.lockScreen.onCommand?(.stop)
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
            XCTAssertEqual(p.queue.phase, .idle)
            XCTAssertEqual(p.voice.spoken.count, 1, "The next item must not start through the loudspeaker")
            XCTAssertNil(p.stage.coordinator.current)
        }
    }

    func testClosingTheRecitationClearsTheLockScreen() {
        let p = makePlayers()
        p.recitation.play(surah())
        XCTAssertEqual(p.stage.lockScreen.title, "Chapter 1")
        p.recitation.stop()
        XCTAssertNil(p.stage.lockScreen.shown)
        XCTAssertNil(p.stage.lockScreen.controls)
        XCTAssertTrue(p.stage.session.wouldLetGo)
    }

    func testAPhoneCallPausesTheRecitationAndItGoesOn() {
        let p = makePlayers()
        p.recitation.play(surah())
        p.stage.session.onEvent?(.interruptionBegan)
        XCTAssertEqual(p.recitation.state, .paused)
        p.stage.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(p.recitation.state, .playing)
        p.stage.session.onEvent?(.outputDeviceRemoved)
        XCTAssertEqual(p.recitation.state, .paused)
    }
}

// MARK: - Mini player

@MainActor
final class MiniPlayerTests: XCTestCase {
    private static let suiteName = "MiniPlayerTests"

    private func surah(_ chapter: Int) -> NowPlayingItem {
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

    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    /// The bar over the tab bar is told only what to show: never the position, four times a second.
    func testTheModelPublishesOnlyWhenTheBarChanges() async {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        let engine = SimulatedEngine(defaultDuration: 300)
        let recitation = ListenPlayer(engine: engine, defaults: defaults)
        let voice = SilentNarrationEngine()
        let narrator = NarrationPlayer(
            engine: voice,
            defaults: defaults,
            voiceSource: {
                [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice", language: "en-US", quality: .basic)]
            },
            preferredLanguages: { ["en-US"] }
        )
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: narrator))
        let controls = AudioScreenControls()
        let model = MiniPlayerModel(recitation: recitation, queue: queue, narrator: narrator, controls: controls)
        var seen: [MiniPlayerContent] = []
        let watch = model.$shown.sink { seen.append($0) }

        recitation.play(surah(1))
        await wait { model.shown == .recitation }
        for _ in 0..<20 { engine.tick(by: 0.25) }
        try? await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(seen, [.nothing, .recitation])

        // A screen that starts the voice and brings its own controls: the bar goes, and no other
        // bar flashes up on the way.
        narrator.play(source: "one", segments: [NarrationSegment(id: "a", text: "Placeholder.")])
        controls.appeared(.narration(source: "one"))
        await wait { model.shown == .nothing }
        XCTAssertEqual(seen, [.nothing, .recitation, .nothing])

        controls.disappeared(.narration(source: "one"))
        await wait { model.shown == .narration }
        narrator.stop()
        await wait { model.shown == .recitation }
        recitation.stop()
        await wait { model.shown == .nothing }
        XCTAssertEqual(seen, [.nothing, .recitation, .nothing, .narration, .recitation, .nothing])
        watch.cancel()
    }

    func testATapGoesToTheAyahOrOpensThePlayerInThatSurahsReader() {
        let desk = MiniPlayerDesk()
        let navigator = QuranNavigator(route: AppRoute(tab: .learn))
        var asked = 0
        let watch = desk.playerRequested.sink { _ in asked += 1 }

        desk.open(surah(2), ayah: 5, navigator: navigator)
        XCTAssertEqual(navigator.pending, QuranReaderTarget(sura: 2, aya: 5))
        XCTAssertEqual(navigator.selectedTab, .quran)
        XCTAssertEqual(asked, 0)

        // A new reader of the same surah appears before the old one goes.
        let old = UUID(), new = UUID()
        navigator.pending = nil
        desk.readerAppeared(old, sura: 2)
        desk.readerAppeared(new, sura: 2)
        desk.readerDisappeared(old)
        desk.open(surah(2), ayah: 5, navigator: navigator)
        XCTAssertEqual(asked, 1)
        XCTAssertNil(navigator.pending)

        desk.open(surah(3), ayah: nil, navigator: navigator)
        XCTAssertEqual(asked, 1)
        XCTAssertEqual(navigator.pending, QuranReaderTarget(sura: 3, aya: nil))
        desk.readerDisappeared(new)
        XCTAssertFalse(desk.isReading(2))
        watch.cancel()
    }

    func testOneBarAtMostAndNoneWhereTheScreenHasItsOwn() {
        func shown(_ narration: Bool, _ ownNarration: Bool, _ recitation: Bool, _ ownRecitation: Bool) -> MiniPlayerContent {
            MiniPlayerContent.choose(
                narrationIsActive: narration,
                narrationHasOwnControls: ownNarration,
                recitationIsLoaded: recitation,
                recitationHasOwnControls: ownRecitation
            )
        }
        XCTAssertEqual(shown(false, false, false, false), .nothing)
        XCTAssertEqual(shown(false, false, true, false), .recitation)
        XCTAssertEqual(shown(false, false, true, true), .nothing)
        XCTAssertEqual(shown(true, false, false, false), .narration)
        XCTAssertEqual(shown(true, false, true, false), .narration)
        XCTAssertEqual(shown(true, true, true, false), .nothing)
    }

    func testControlsOnTheScreenAreCounted() {
        let controls = AudioScreenControls()
        let one = OwnAudioControls.narration(source: "one")
        XCTAssertFalse(controls.isOnScreen(one))
        controls.appeared(one)
        controls.appeared(one)
        controls.disappeared(one)
        XCTAssertTrue(controls.isOnScreen(one))
        XCTAssertFalse(controls.isOnScreen(.narration(source: "two")))
        XCTAssertFalse(controls.isOnScreen(.recitation))
        controls.disappeared(one)
        controls.disappeared(one)
        XCTAssertFalse(controls.isOnScreen(one))
        controls.appeared(one)
        XCTAssertTrue(controls.isOnScreen(one))
    }
}
