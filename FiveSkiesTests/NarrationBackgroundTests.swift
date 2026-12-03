import MediaPlayer
import XCTest
@testable import FiveSkies

// Background narration (FiveSkies/Narration/NarrationBackground*.swift): the lock screen text,
// who owns the remote commands, and the bridge with silent stand-ins for iOS.
// Every text is a placeholder. No story text and no religious text.

private func backgroundSegments(_ count: Int) -> [NarrationSegment] {
    (0..<count).map { NarrationSegment(id: "segment-\($0)", text: "Placeholder paragraph number \($0).") }
}

@MainActor
private final class RecordingSession: NarrationBackgroundSessionControlling {
    var onEvent: (@MainActor (NarrationBackgroundSessionEvent) -> Void)?
    var activateCount = 0
    var deactivateCount = 0
    var isObserving = false

    @discardableResult
    func activate() -> Bool {
        activateCount += 1
        return true
    }

    func deactivate(stillUnused: @escaping @MainActor () -> Bool) {
        deactivateCount += 1
    }

    func startObserving() {
        isObserving = true
    }

    func stopObserving() {
        isObserving = false
    }
}

@MainActor
private final class RecordingNowPlaying: NarrationBackgroundNowPlayingPublishing {
    var onCommand: (@MainActor (NarrationBackgroundCommand) -> Void)?
    var isConnected = false
    var connectCount = 0
    var disconnects: [[Bool]] = []
    var published: [NarrationBackgroundNowPlayingInfo] = []

    func connect() {
        isConnected = true
        connectCount += 1
    }

    func disconnect(keepsSharedCommands: Bool, keepsInfo: Bool) {
        isConnected = false
        disconnects.append([keepsSharedCommands, keepsInfo])
    }

    func publish(_ info: NarrationBackgroundNowPlayingInfo) {
        published.append(info)
    }
}

final class NarrationBackgroundNowPlayingTests: XCTestCase {
    func testInfoForAPartInTheMiddle() {
        let segments = backgroundSegments(4)
        let info = NarrationBackgroundNowPlayingInfo.make(
            title: "A title",
            segments: segments,
            index: 2,
            isPlaying: true,
            speed: .fast
        )
        let one = NarrationBackgroundTiming.seconds(for: segments[0].text)
        XCTAssertEqual(info?.title, "A title")
        XCTAssertEqual(info?.subtitle, "Five Skies narration")
        XCTAssertEqual(info?.segmentIndex, 2)
        XCTAssertEqual(info?.segmentCount, 4)
        XCTAssertEqual(info?.elapsed ?? -1, one * 2, accuracy: 0.001)
        XCTAssertEqual(info?.duration ?? -1, one * 4, accuracy: 0.001)
        XCTAssertEqual(info?.rate, NarrationSpeed.fast.multiplier)
        XCTAssertEqual(info?.defaultRate, NarrationSpeed.fast.multiplier)
    }

    func testPausedInfoHasRateZero() {
        let info = NarrationBackgroundNowPlayingInfo.make(
            title: "A title",
            segments: backgroundSegments(2),
            index: 0,
            isPlaying: false,
            speed: .slow
        )
        XCTAssertEqual(info?.rate, 0)
        XCTAssertEqual(info?.defaultRate, NarrationSpeed.slow.multiplier)
        XCTAssertEqual(info?.elapsed, 0)
    }

    func testInfoIsNilWithNothingToReadAndIndexIsKeptInRange() {
        XCTAssertNil(NarrationBackgroundNowPlayingInfo.make(
            title: "A title", segments: [], index: 0, isPlaying: true, speed: .normal
        ))
        let high = NarrationBackgroundNowPlayingInfo.make(
            title: "A title", segments: backgroundSegments(3), index: 9, isPlaying: true, speed: .normal
        )
        XCTAssertEqual(high?.segmentIndex, 2)
        let low = NarrationBackgroundNowPlayingInfo.make(
            title: "A title", segments: backgroundSegments(3), index: -4, isPlaying: true, speed: .normal
        )
        XCTAssertEqual(low?.segmentIndex, 0)
    }

    func testDictionaryCarriesTitleSubtitlePositionAndRate() throws {
        let info = try XCTUnwrap(NarrationBackgroundNowPlayingInfo.make(
            title: "A title",
            segments: backgroundSegments(3),
            index: 1,
            isPlaying: true,
            speed: .normal
        ))
        let values = info.dictionary
        XCTAssertEqual(values[MPMediaItemPropertyTitle] as? String, "A title")
        XCTAssertEqual(values[MPMediaItemPropertyArtist] as? String, "Five Skies narration")
        XCTAssertEqual(values[MPMediaItemPropertyAlbumTitle] as? String, "Five Skies")
        XCTAssertEqual(values[MPNowPlayingInfoPropertyPlaybackQueueIndex] as? Int, 1)
        XCTAssertEqual(values[MPNowPlayingInfoPropertyPlaybackQueueCount] as? Int, 3)
        XCTAssertEqual(values[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double, info.elapsed)
        XCTAssertEqual(values[MPMediaItemPropertyPlaybackDuration] as? Double, info.duration)
        XCTAssertEqual(values[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1)
        XCTAssertEqual(values[MPNowPlayingInfoPropertyDefaultPlaybackRate] as? Double, 1)
    }

    func testReadingTimeEstimate() {
        XCTAssertEqual(NarrationBackgroundTiming.wordCount("one two  three\nfour"), 4)
        XCTAssertEqual(NarrationBackgroundTiming.wordCount(""), 0)
        // Ten words at 2.5 a second, plus the pause.
        let ten = "a b c d e f g h i j"
        XCTAssertEqual(NarrationBackgroundTiming.seconds(for: ten), 4.5, accuracy: 0.001)
        // Never shorter than the minimum.
        XCTAssertEqual(NarrationBackgroundTiming.seconds(for: "a"), 1.5, accuracy: 0.001)
    }

    func testTitles() {
        let story = [
            NarrationSegment(id: NarrationText.storyTitleID, text: "Placeholder story", kind: .heading),
            NarrationSegment(id: "other", text: "Placeholder paragraph.")
        ]
        let storySource = NarrationText.storySourceID(collection: "lessons", story: "sample")
        XCTAssertEqual(NarrationBackgroundTitle.title(source: storySource, segments: story), "Placeholder story")
        XCTAssertEqual(NarrationBackgroundTitle.title(source: storySource, segments: []), "Story")

        let hadith = NarrationText.hadithSourceID(collection: "bukhari", number: "12", urn: 5)
        XCTAssertEqual(
            NarrationBackgroundTitle.title(source: hadith, segments: []),
            "\(HadithCatalog.fallbackTitle("bukhari")) 12"
        )
        let noNumber = NarrationText.hadithSourceID(collection: "muslim", number: nil, urn: nil)
        XCTAssertEqual(
            NarrationBackgroundTitle.title(source: noNumber, segments: []),
            HadithCatalog.fallbackTitle("muslim")
        )

        let quran = NarrationBackgroundTitle.quranSourceID(surah: 2, ayah: 30)
        XCTAssertEqual(NarrationBackgroundTitle.title(source: quran, segments: []), "Surah 2, ayah 30")

        XCTAssertEqual(NarrationBackgroundTitle.title(source: nil, segments: []), "Narration")
        XCTAssertEqual(NarrationBackgroundTitle.title(source: "something", segments: []), "Narration")
        XCTAssertEqual(NarrationBackgroundTitle.title(source: hadith, segments: [], given: "Given"), "Given")
        XCTAssertEqual(NarrationBackgroundTitle.title(source: storySource, segments: story, given: ""), "Placeholder story")
    }

    func testPreviousButtonTarget() {
        XCTAssertEqual(NarrationBackgroundPrevious.target(index: 4, secondsIntoSegment: 10), 4)
        XCTAssertEqual(NarrationBackgroundPrevious.target(index: 4, secondsIntoSegment: 1), 3)
        XCTAssertEqual(NarrationBackgroundPrevious.target(index: 4, secondsIntoSegment: nil), 4)
        XCTAssertEqual(NarrationBackgroundPrevious.target(index: 0, secondsIntoSegment: 1), 0)
        XCTAssertEqual(NarrationBackgroundPrevious.target(index: 0, secondsIntoSegment: 10), 0)
    }
}

final class NarrationBackgroundOwnershipTests: XCTestCase {
    func testWhoeverIsPlayingOwnsTheCommands() {
        XCTAssertEqual(NarrationBackgroundOwnership.owner(narrationActive: true, recitationLoaded: false), .narration)
        XCTAssertEqual(NarrationBackgroundOwnership.owner(narrationActive: true, recitationLoaded: true), .narration)
        XCTAssertEqual(NarrationBackgroundOwnership.owner(narrationActive: false, recitationLoaded: true), .recitation)
        XCTAssertEqual(NarrationBackgroundOwnership.owner(narrationActive: false, recitationLoaded: false), .nobody)
    }

    func testNarrationClosesALoadedRecitationBeforeTakingOver() {
        XCTAssertTrue(NarrationBackgroundOwnership.closesRecitation(recitationLoaded: true))
        XCTAssertFalse(NarrationBackgroundOwnership.closesRecitation(recitationLoaded: false))
    }

    func testReleaseLeavesTheRecitationsThingsAlone() {
        let handedOver = NarrationBackgroundOwnership.release(recitationLoaded: true)
        XCTAssertTrue(handedOver.keepsSharedCommands)
        XCTAssertTrue(handedOver.keepsInfo)
        XCTAssertFalse(handedOver.deactivatesSession)

        let ended = NarrationBackgroundOwnership.release(recitationLoaded: false)
        XCTAssertFalse(ended.keepsSharedCommands)
        XCTAssertFalse(ended.keepsInfo)
        XCTAssertTrue(ended.deactivatesSession)
    }

    func testCommandsOnlyCountForTheOwner() {
        for command in NarrationBackgroundCommand.allCases {
            XCTAssertTrue(NarrationBackgroundOwnership.accepts(command, owner: .narration))
            XCTAssertFalse(NarrationBackgroundOwnership.accepts(command, owner: .recitation))
            XCTAssertFalse(NarrationBackgroundOwnership.accepts(command, owner: .nobody))
        }
    }

    func testInterruptionRules() {
        XCTAssertTrue(NarrationBackgroundInterruption.wasReading(isPlaying: true, secondsSincePause: nil))
        XCTAssertTrue(NarrationBackgroundInterruption.wasReading(isPlaying: false, secondsSincePause: 0.1))
        XCTAssertFalse(NarrationBackgroundInterruption.wasReading(isPlaying: false, secondsSincePause: 30))
        XCTAssertFalse(NarrationBackgroundInterruption.wasReading(isPlaying: false, secondsSincePause: nil))

        XCTAssertTrue(NarrationBackgroundInterruption.resumes(systemSaysResume: true, wasReading: true, isPaused: true))
        XCTAssertFalse(NarrationBackgroundInterruption.resumes(systemSaysResume: false, wasReading: true, isPaused: true))
        XCTAssertFalse(NarrationBackgroundInterruption.resumes(systemSaysResume: true, wasReading: false, isPaused: true))
        XCTAssertFalse(NarrationBackgroundInterruption.resumes(systemSaysResume: true, wasReading: true, isPaused: false))
    }
}

final class NarrationBackgroundBridgeTests: XCTestCase {
    private static let suiteName = "NarrationBackgroundBridgeTests"

    @MainActor
    private final class Harness {
        let player: NarrationPlayer
        let engine: SilentNarrationEngine
        let session: RecordingSession
        let nowPlaying: RecordingNowPlaying
        var clock: TimeInterval = 100
        var bridge: NarrationBackgroundBridge?

        init(suiteName: String) {
            let defaults = UserDefaults(suiteName: suiteName)!
            defaults.removePersistentDomain(forName: suiteName)
            let silent = SilentNarrationEngine()
            engine = silent
            session = RecordingSession()
            nowPlaying = RecordingNowPlaying()
            player = NarrationPlayer(
                engine: silent,
                defaults: defaults,
                voiceSource: {
                    [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice", language: "en-US", quality: .basic)]
                },
                preferredLanguages: { ["en-US"] }
            )
        }

        func connect() -> NarrationBackgroundBridge {
            let made = NarrationBackgroundBridge(
                player: player,
                session: session,
                nowPlaying: nowPlaying,
                uptime: { [weak self] in self?.clock ?? 0 }
            )
            bridge = made
            return made
        }
    }

    @MainActor
    private func makeRecitation() -> ListenPlayer {
        let suiteName = "NarrationBackgroundBridgeTests.recitation"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return ListenPlayer(engine: SimulatedEngine(defaultDuration: 300), defaults: defaults)
    }

    private func recitationItem() -> NowPlayingItem {
        let reciter = Reciter(id: 7, name: "Test Reciter", style: nil)
        let audio = ChapterAudio(
            reciterID: 7,
            chapter: 1,
            url: URL(string: "https://example.com/audio/1.mp3")!,
            durationSeconds: 300
        )
        return NowPlayingItem(reciter: reciter, chapter: 1, chapterName: "Chapter 1", audio: audio)
    }

    @MainActor
    func testPlayingTakesTheSessionAndCommandsAndStoppingGivesThemBack() {
        let h = Harness(suiteName: Self.suiteName)
        let bridge = h.connect()
        XCTAssertEqual(bridge.owner, .nobody)
        XCTAssertEqual(h.session.activateCount, 0)

        h.player.play(source: "one", segments: backgroundSegments(3))
        XCTAssertEqual(bridge.owner, .narration)
        XCTAssertEqual(h.session.activateCount, 1)
        XCTAssertTrue(h.session.isObserving)
        XCTAssertTrue(h.nowPlaying.isConnected)

        h.player.stop()
        XCTAssertEqual(bridge.owner, .nobody)
        XCTAssertFalse(h.session.isObserving)
        XCTAssertFalse(h.nowPlaying.isConnected)
        XCTAssertEqual(h.nowPlaying.disconnects, [[false, false]])
        XCTAssertEqual(h.session.deactivateCount, 1)
    }

    @MainActor
    func testLockScreenTextFollowsThePart() async {
        let h = Harness(suiteName: Self.suiteName)
        _ = h.connect()
        h.player.play(source: "one", segments: backgroundSegments(3))
        for _ in 0..<200 where h.nowPlaying.published.isEmpty {
            await Task.yield()
        }
        XCTAssertEqual(h.nowPlaying.published.last?.segmentIndex, 0)
        XCTAssertEqual(h.nowPlaying.published.last?.segmentCount, 3)
        XCTAssertEqual(h.nowPlaying.published.last?.rate, NarrationSpeed.normal.multiplier)

        h.engine.finish()
        for _ in 0..<200 where h.nowPlaying.published.last?.segmentIndex != 1 {
            await Task.yield()
        }
        XCTAssertEqual(h.nowPlaying.published.last?.segmentIndex, 1)

        h.player.pause()
        for _ in 0..<200 where h.nowPlaying.published.last?.rate != 0 {
            await Task.yield()
        }
        XCTAssertEqual(h.nowPlaying.published.last?.rate, 0)
    }

    @MainActor
    func testRemoteCommandsDriveThePlayer() {
        let h = Harness(suiteName: Self.suiteName)
        let bridge = h.connect()
        h.player.play(source: "one", segments: backgroundSegments(4))

        bridge.perform(.pause)
        XCTAssertEqual(h.player.state, .paused)
        bridge.perform(.play)
        XCTAssertEqual(h.player.state, .playing)
        bridge.perform(.toggle)
        XCTAssertEqual(h.player.state, .paused)
        bridge.perform(.toggle)
        XCTAssertEqual(h.player.state, .playing)

        bridge.perform(.next)
        XCTAssertEqual(h.player.index, 1)
        bridge.perform(.next)
        XCTAssertEqual(h.player.index, 2)

        // Well into the part: the previous button reads it again.
        h.clock += 60
        bridge.perform(.previous)
        XCTAssertEqual(h.player.index, 2)
        XCTAssertEqual(h.player.state, .playing)
        // Pressed again at once: the part before.
        h.clock += 1
        bridge.perform(.previous)
        XCTAssertEqual(h.player.index, 1)

        bridge.perform(.stop)
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(bridge.owner, .nobody)

        // Nothing happens once narration has ended.
        bridge.perform(.play)
        XCTAssertEqual(h.player.state, .idle)
    }

    @MainActor
    func testPhoneCallPausesAndResumesWhenTheSystemSaysSo() {
        let h = Harness(suiteName: Self.suiteName)
        _ = h.connect()
        h.player.play(source: "one", segments: backgroundSegments(2))

        h.session.onEvent?(.interruptionBegan)
        XCTAssertEqual(h.player.state, .paused)
        h.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(h.player.state, .playing)

        h.session.onEvent?(.interruptionBegan)
        XCTAssertEqual(h.player.state, .paused)
        h.session.onEvent?(.interruptionEnded(shouldResume: false))
        XCTAssertEqual(h.player.state, .paused)
    }

    @MainActor
    func testInterruptionWhilePausedByTheListenerDoesNotResume() {
        let h = Harness(suiteName: Self.suiteName)
        _ = h.connect()
        h.player.play(source: "one", segments: backgroundSegments(2))
        h.player.pause()
        h.clock += 30

        h.session.onEvent?(.interruptionBegan)
        h.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(h.player.state, .paused)
    }

    @MainActor
    func testUnpluggingHeadphonesPauses() {
        let h = Harness(suiteName: Self.suiteName)
        _ = h.connect()
        h.player.play(source: "one", segments: backgroundSegments(2))
        h.session.onEvent?(.outputDeviceRemoved)
        XCTAssertEqual(h.player.state, .paused)
    }

    @MainActor
    func testNarrationClosesAPausedRecitation() {
        let h = Harness(suiteName: Self.suiteName)
        let bridge = h.connect()
        let recitation = makeRecitation()
        h.player.attach(recitation: recitation)
        bridge.attach(recitation: recitation)
        recitation.play(recitationItem())
        XCTAssertEqual(recitation.state, .playing)

        h.player.play(source: "one", segments: backgroundSegments(2))
        XCTAssertEqual(recitation.state, .idle)
        XCTAssertNil(recitation.item)
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(bridge.owner, .narration)
    }

    @MainActor
    func testRecitationStartingTakesOverWithoutLosingItsCommands() async {
        let h = Harness(suiteName: Self.suiteName)
        let bridge = h.connect()
        let recitation = makeRecitation()
        h.player.attach(recitation: recitation)
        bridge.attach(recitation: recitation)
        h.player.play(source: "one", segments: backgroundSegments(2))

        recitation.play(recitationItem())
        for _ in 0..<200 where h.player.state != .idle {
            await Task.yield()
        }
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(recitation.state, .playing)
        XCTAssertEqual(bridge.owner, .recitation)
        XCTAssertEqual(h.nowPlaying.disconnects, [[true, true]])
        XCTAssertEqual(h.session.deactivateCount, 0, "The recitation is using the audio session: do not give it back")
    }
}
