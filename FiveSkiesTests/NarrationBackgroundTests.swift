import MediaPlayer
import XCTest
@testable import FiveSkies

// Background narration (FiveSkies/Narration/NarrationBackground*.swift): the lock screen text,
// and the bridge to the audio coordinator with silent stand-ins for iOS.
// Every text is a placeholder. No story text and no religious text.

private func backgroundSegments(_ count: Int) -> [NarrationSegment] {
    (0..<count).map { NarrationSegment(id: "segment-\($0)", text: "Placeholder paragraph number \($0).") }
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

@MainActor
final class NarrationBackgroundBridgeTests: XCTestCase {
    private static let suiteName = "NarrationBackgroundBridgeTests"

    @MainActor
    private final class Harness {
        let player: NarrationPlayer
        let engine = SilentNarrationEngine()
        let stage = AudioStage()
        var clock: TimeInterval = 100
        private(set) var bridge: NarrationBackgroundBridge?

        init(suiteName: String) {
            let defaults = UserDefaults(suiteName: suiteName)!
            defaults.removePersistentDomain(forName: suiteName)
            player = NarrationPlayer(
                engine: engine,
                defaults: defaults,
                voiceSource: {
                    [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice", language: "en-US", quality: .basic)]
                },
                preferredLanguages: { ["en-US"] }
            )
            bridge = NarrationBackgroundBridge(
                player: player,
                coordinator: stage.coordinator,
                uptime: { [weak self] in self?.clock ?? 0 }
            )
        }

        var shown: NarrationBackgroundNowPlayingInfo? {
            stage.lockScreen.shown as? NarrationBackgroundNowPlayingInfo
        }

        /// A lock screen button.
        func press(_ command: AudioCommand) {
            stage.lockScreen.onCommand?(command)
        }
    }

    func testPlayingTakesTheSoundAndStoppingGivesItBack() {
        let h = Harness(suiteName: Self.suiteName)
        XCTAssertNil(h.stage.coordinator.current)
        XCTAssertEqual(h.stage.session.setups, [])

        h.player.play(source: "one", segments: backgroundSegments(3))
        XCTAssertEqual(h.stage.coordinator.current, .narration)
        XCTAssertEqual(h.stage.session.setups, [.spoken])
        XCTAssertEqual(h.stage.lockScreen.controls, .narration)

        h.player.stop()
        XCTAssertNil(h.stage.coordinator.current)
        XCTAssertNil(h.stage.lockScreen.controls)
        XCTAssertEqual(h.stage.session.deactivateCount, 1)
    }

    func testASampleTakesTheSoundOnlyWhileItIsHeard() {
        let h = Harness(suiteName: Self.suiteName)
        h.player.playSample(voiceIdentifier: "a.basic")
        XCTAssertEqual(h.stage.coordinator.current, .narration)
        h.engine.finish()
        XCTAssertNil(h.stage.coordinator.current)
    }

    func testDuringAPhoneCallNothingIsReadAndNothingIsHeld() {
        let h = Harness(suiteName: Self.suiteName)
        h.stage.session.allows = false
        h.player.play(source: "one", segments: backgroundSegments(2))
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(h.player.notice, NarrationPlayer.soundBusyMessage)
        XCTAssertNil(h.stage.coordinator.current)
    }

    func testLockScreenTextFollowsThePart() async {
        let h = Harness(suiteName: Self.suiteName)
        h.player.play(source: "one", segments: backgroundSegments(3))
        for _ in 0..<200 where h.shown == nil {
            await Task.yield()
        }
        XCTAssertEqual(h.shown?.segmentIndex, 0)
        XCTAssertEqual(h.shown?.segmentCount, 3)
        XCTAssertEqual(h.shown?.rate, NarrationSpeed.normal.multiplier)

        h.engine.finish()
        for _ in 0..<200 where h.shown?.segmentIndex != 1 {
            await Task.yield()
        }
        XCTAssertEqual(h.shown?.segmentIndex, 1)

        h.player.pause()
        for _ in 0..<200 where h.shown?.rate != 0 {
            await Task.yield()
        }
        XCTAssertEqual(h.shown?.rate, 0)
    }

    func testRemoteCommandsDriveThePlayer() {
        let h = Harness(suiteName: Self.suiteName)
        h.player.play(source: "one", segments: backgroundSegments(4))

        h.press(.pause)
        XCTAssertEqual(h.player.state, .paused)
        h.press(.play)
        XCTAssertEqual(h.player.state, .playing)
        h.press(.toggle)
        XCTAssertEqual(h.player.state, .paused)
        h.press(.toggle)
        XCTAssertEqual(h.player.state, .playing)

        h.press(.next)
        XCTAssertEqual(h.player.index, 1)
        h.press(.next)
        XCTAssertEqual(h.player.index, 2)

        // Well into the part: the previous button reads it again.
        h.clock += 60
        h.press(.previous)
        XCTAssertEqual(h.player.index, 2)
        XCTAssertEqual(h.player.state, .playing)
        // Pressed again at once: the part before.
        h.clock += 1
        h.press(.previous)
        XCTAssertEqual(h.player.index, 1)

        h.press(.stop)
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertNil(h.stage.coordinator.current)

        // Nothing happens once narration has ended.
        h.press(.play)
        XCTAssertEqual(h.player.state, .idle)
    }

    func testPhoneCallPausesAndResumesWhenTheSystemSaysSo() {
        let h = Harness(suiteName: Self.suiteName)
        h.player.play(source: "one", segments: backgroundSegments(2))

        h.stage.session.onEvent?(.interruptionBegan)
        XCTAssertEqual(h.player.state, .paused)
        h.stage.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(h.player.state, .playing)

        h.stage.session.onEvent?(.interruptionBegan)
        h.stage.session.onEvent?(.interruptionEnded(shouldResume: false))
        XCTAssertEqual(h.player.state, .paused)
    }

    func testInterruptionWhilePausedByTheListenerDoesNotResume() {
        let h = Harness(suiteName: Self.suiteName)
        h.player.play(source: "one", segments: backgroundSegments(2))
        h.player.pause()
        h.stage.session.onEvent?(.interruptionBegan)
        h.stage.session.onEvent?(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(h.player.state, .paused)
    }

    func testUnpluggingHeadphonesPauses() {
        let h = Harness(suiteName: Self.suiteName)
        h.player.play(source: "one", segments: backgroundSegments(2))
        h.stage.session.onEvent?(.outputDeviceRemoved)
        XCTAssertEqual(h.player.state, .paused)
    }
}
