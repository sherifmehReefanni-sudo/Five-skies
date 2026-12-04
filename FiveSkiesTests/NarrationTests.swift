import XCTest
@testable import FiveSkies

// English narration on the device (FiveSkies/Narration), with the silent SilentNarrationEngine.
// Voices are made-up descriptors and every text is a placeholder. No story text and no religious text.
// Arabic script is only ever built from code points at run time.

private func voice(
    _ identifier: String,
    _ language: String,
    _ quality: NarrationVoiceQuality
) -> NarrationVoiceDescriptor {
    NarrationVoiceDescriptor(identifier: identifier, name: "Voice \(identifier)", language: language, quality: quality)
}

private func narrationScalars(_ values: [UInt32]) -> String {
    var view = String.UnicodeScalarView()
    for value in values {
        if let scalar = Unicode.Scalar(value) {
            view.append(scalar)
        }
    }
    return String(view)
}

private func placeholderSegments(_ count: Int) -> [NarrationSegment] {
    (0..<count).map { NarrationSegment(id: "segment-\($0)", text: "Placeholder paragraph number \($0).") }
}

final class NarrationVoiceTests: XCTestCase {
    func testQualityOrder() {
        XCTAssertTrue(NarrationVoiceQuality.basic < .enhanced)
        XCTAssertTrue(NarrationVoiceQuality.enhanced < .premium)
    }

    func testOrderedPutsPremiumFirstThenEnhancedThenBasic() {
        let voices = [
            voice("a.basic", "en-US", .basic),
            voice("b.enhanced", "en-US", .enhanced),
            voice("c.premium", "en-GB", .premium),
            voice("d.other", "fr-FR", .premium),
        ]
        let ordered = NarrationVoiceRanking.ordered(voices, preferred: ["en-US"])
        XCTAssertEqual(ordered.map(\.identifier), ["c.premium", "b.enhanced", "a.basic"])
    }

    func testOrderedBreaksTiesByTheListenersDialectThenAmericanThenName() {
        let voices = [
            voice("z.us", "en-US", .enhanced),
            voice("y.au", "en-AU", .enhanced),
            voice("x.gb", "en-GB", .enhanced),
            voice("w.gb", "en-GB", .enhanced),
        ]
        let ordered = NarrationVoiceRanking.ordered(voices, preferred: ["en-GB", "fr-FR"])
        XCTAssertEqual(ordered.map(\.identifier), ["w.gb", "x.gb", "z.us", "y.au"])
    }

    func testBestIsTheFirstOfTheOrder() {
        let voices = [
            voice("a.basic", "en-US", .basic),
            voice("b.premium", "en-IE", .premium),
            voice("c.enhanced", "en-US", .enhanced),
        ]
        let best = NarrationVoiceRanking.best(voices, preferred: ["en-US"])
        XCTAssertEqual(best?.identifier, "b.premium")
        XCTAssertEqual(best, NarrationVoiceRanking.ordered(voices, preferred: ["en-US"]).first)
    }

    func testBestLeavesOutVoicesThatAreNotEnglish() {
        let voices = [
            voice("a.basic", "en-US", .basic),
            voice("b.enhanced", "en-US", .enhanced),
            voice("c.french", "fr-FR", .premium),
        ]
        XCTAssertEqual(NarrationVoiceRanking.best(voices, preferred: [])?.identifier, "b.enhanced")
    }

    func testBestIsNilWithoutAnEnglishVoice() {
        XCTAssertNil(NarrationVoiceRanking.best([], preferred: ["en-US"]))
        XCTAssertNil(NarrationVoiceRanking.best([voice("c.french", "fr-FR", .premium)], preferred: []))
    }

    // MARK: - The stored voice: a voice chosen in an older build becomes the Five Skies voice

    private func freshDefaults(_ suiteName: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    func testASavedAppleVoiceIsMigratedToTheFiveSkiesVoice() {
        let suiteName = "NarrationVoiceTests.migration"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("com.apple.voice.enhanced.en-US.Example", forKey: NarrationVoice.savedKey)
        XCTAssertTrue(NarrationVoice.migrateSavedChoice(in: defaults))
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
        XCTAssertFalse(NarrationVoice.migrateSavedChoice(in: defaults), "Nothing left to rewrite")
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
    }

    func testNothingStoredStaysNothingStoredAndTheVoiceIsStillTheFiveSkiesVoice() {
        let suiteName = "NarrationVoiceTests.empty"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertFalse(NarrationVoice.migrateSavedChoice(in: defaults))
        XCTAssertNil(defaults.object(forKey: NarrationVoice.savedKey))
        XCTAssertEqual(NarrationVoice.savedIdentifier(in: defaults), StudioVoice.voiceIdentifier)
        XCTAssertNil(defaults.object(forKey: NarrationVoice.savedKey), "Reading writes nothing when nothing was stored")
    }

    func testOddStoredValuesAreReadWithoutACrash() {
        let suiteName = "NarrationVoiceTests.odd"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("", forKey: NarrationVoice.savedKey)
        XCTAssertEqual(NarrationVoice.savedIdentifier(in: defaults), StudioVoice.voiceIdentifier)
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)

        defaults.set(42, forKey: NarrationVoice.savedKey)
        XCTAssertEqual(NarrationVoice.savedIdentifier(in: defaults), StudioVoice.voiceIdentifier)
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)

        defaults.set(Data([1, 2, 3]), forKey: NarrationVoice.savedKey)
        XCTAssertEqual(NarrationVoice.savedIdentifier(in: defaults), StudioVoice.voiceIdentifier)
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
    }

    func testTheStoredFiveSkiesVoiceIsLeftAlone() {
        let suiteName = "NarrationVoiceTests.studio"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(StudioVoice.voiceIdentifier, forKey: NarrationVoice.savedKey)
        XCTAssertFalse(NarrationVoice.migrateSavedChoice(in: defaults))
        XCTAssertEqual(NarrationVoice.savedIdentifier(in: defaults), StudioVoice.voiceIdentifier)
    }

    @MainActor
    func testTheNarratorMigratesWhenItStartsAndWhenVoicesAreReadAgain() {
        let suiteName = "NarrationVoiceTests.player"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("a.basic", forKey: NarrationVoice.savedKey)
        let engine = SilentNarrationEngine()
        let player = NarrationPlayer(
            engine: engine,
            defaults: defaults,
            voiceSource: { [voice("a.basic", "en-US", .basic), voice("b.enhanced", "en-US", .enhanced)] },
            preferredLanguages: { ["en-US"] }
        )
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
        // The old choice no longer steers the iPhone voice: the best one reads.
        player.play(source: "one", segments: placeholderSegments(1))
        XCTAssertEqual(engine.spoken.last?.voiceIdentifier, "b.enhanced")

        // A backup made by an older build is restored while the app runs.
        defaults.set("a.basic", forKey: NarrationVoice.savedKey)
        player.refreshVoices()
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
    }

    // MARK: - The one-time offer to download the voice

    func testTheOfferNeedsTheVoiceInTheBuildNotDownloadedAndNotSeen() {
        XCTAssertTrue(NarrationVoiceOffer.shouldOffer(isOffered: true, state: .notInstalled, seen: false))
        XCTAssertFalse(NarrationVoiceOffer.shouldOffer(isOffered: false, state: .notInstalled, seen: false))
        XCTAssertFalse(NarrationVoiceOffer.shouldOffer(isOffered: true, state: .notInstalled, seen: true))
        XCTAssertFalse(NarrationVoiceOffer.shouldOffer(isOffered: true, state: .downloading(progress: 0.2), seen: false))
        XCTAssertFalse(NarrationVoiceOffer.shouldOffer(isOffered: true, state: .ready, seen: false))
        XCTAssertFalse(NarrationVoiceOffer.shouldOffer(isOffered: true, state: .failed(message: "x"), seen: false))
    }

    func testTheOfferIsMadeOnceAndNotAgainAfterNotNow() {
        let suiteName = "NarrationVoiceTests.offer"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertFalse(NarrationVoiceOffer.wasSeen(in: defaults))
        XCTAssertTrue(NarrationVoiceOffer.take(isOffered: true, state: .notInstalled, defaults: defaults))
        XCTAssertTrue(NarrationVoiceOffer.wasSeen(in: defaults))
        // "Not now" (or a swipe) leaves the voice not downloaded: no second offer.
        XCTAssertFalse(NarrationVoiceOffer.take(isOffered: true, state: .notInstalled, defaults: defaults))
        XCTAssertFalse(NarrationVoiceOffer.take(isOffered: true, state: .notInstalled, defaults: defaults))
    }

    func testAnOfferThatIsNotDueDoesNotUseUpTheOneOffer() {
        let suiteName = "NarrationVoiceTests.offerNotDue"
        let defaults = freshDefaults(suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertFalse(NarrationVoiceOffer.take(isOffered: false, state: .notInstalled, defaults: defaults))
        XCTAssertFalse(NarrationVoiceOffer.take(isOffered: true, state: .ready, defaults: defaults))
        XCTAssertFalse(NarrationVoiceOffer.take(isOffered: true, state: .downloading(progress: 0.5), defaults: defaults))
        XCTAssertFalse(NarrationVoiceOffer.wasSeen(in: defaults))
        // The voice was deleted later: the offer is still there, once.
        XCTAssertTrue(NarrationVoiceOffer.take(isOffered: true, state: .notInstalled, defaults: defaults))
    }

    // MARK: - The line shown while the iPhone's voice reads

    func testTheFallbackLineShowsUntilTheVoiceIsReadyOrWhenItCannotRun() {
        // Not downloaded, downloading or failed: the store says "not ready".
        XCTAssertTrue(NarrationFallback.showsLine(isOffered: true, isReady: false, fellBack: false))
        // Downloaded and reading.
        XCTAssertFalse(NarrationFallback.showsLine(isOffered: true, isReady: true, fellBack: false))
        // Downloaded, but the iPhone voice had to take over.
        XCTAssertTrue(NarrationFallback.showsLine(isOffered: true, isReady: true, fellBack: true))
        // A build without the voice: the iPhone voice reads and nothing is promised.
        XCTAssertFalse(NarrationFallback.showsLine(isOffered: false, isReady: false, fellBack: false))
        XCTAssertFalse(NarrationFallback.showsLine(isOffered: false, isReady: true, fellBack: true))
    }

    func testTheGetTheVoiceLinkShowsOnlyWhenThereIsSomethingToGet() {
        XCTAssertTrue(NarrationFallback.showsGetLink(state: .notInstalled))
        XCTAssertTrue(NarrationFallback.showsGetLink(state: .failed(message: "x")))
        XCTAssertFalse(NarrationFallback.showsGetLink(state: .downloading(progress: 0.3)))
        XCTAssertFalse(NarrationFallback.showsGetLink(state: .ready))
    }

    func testCopyHasNoLongDashesAndSaysWhatWasAskedFor() {
        let copy = [
            NarrationVoiceOffer.title, NarrationVoiceOffer.lead, NarrationVoiceOffer.untilReady,
            NarrationVoiceOffer.download, NarrationVoiceOffer.notNow, NarrationVoiceOffer.sizeLine(megabytes: 200),
            NarrationFallback.line, NarrationFallback.getVoice,
            NarrationPlayer.sampleSentence, NarrationPlayer.noVoiceMessage,
        ]
        for line in copy {
            XCTAssertFalse(line.isEmpty)
            XCTAssertFalse(line.unicodeScalars.contains { $0.value == 0x2014 || $0.value == 0x2013 }, line)
        }
        XCTAssertEqual(NarrationVoiceOffer.title, "Download the Five Skies voice")
        XCTAssertEqual(NarrationVoiceOffer.download, "Download")
        XCTAssertEqual(NarrationVoiceOffer.notNow, "Not now")
        XCTAssertTrue(NarrationVoiceOffer.sizeLine(megabytes: 200).contains("200 MB"))
        XCTAssertEqual(
            NarrationFallback.line,
            "Reading with your iPhone's voice until the Five Skies voice is ready."
        )
        XCTAssertEqual(NarrationFallback.getVoice, "Get the voice")
    }
}

final class NarrationTextTests: XCTestCase {
    func testSpeedValuesAndCycle() {
        XCTAssertEqual(NarrationSpeed.slow.multiplier, 0.8, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.normal.multiplier, 1.0, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.fast.multiplier, 1.2, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.slow.next, .normal)
        XCTAssertEqual(NarrationSpeed.normal.next, .fast)
        XCTAssertEqual(NarrationSpeed.fast.next, .slow)
        XCTAssertEqual(NarrationSpeed.allCases.map(\.label), ["0.8x", "1x", "1.2x"])
    }

    func testRateIsRelativeToTheBaseAndStaysInsideTheLimits() {
        XCTAssertEqual(NarrationSpeed.normal.rate(base: 0.45, minimum: 0, maximum: 1), 0.45, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.slow.rate(base: 0.45, minimum: 0, maximum: 1), 0.36, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.fast.rate(base: 0.45, minimum: 0, maximum: 1), 0.54, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.fast.rate(base: 0.9, minimum: 0, maximum: 1), 1, accuracy: 0.0001)
        XCTAssertEqual(NarrationSpeed.slow.rate(base: 0.1, minimum: 0.2, maximum: 1), 0.2, accuracy: 0.0001)
    }

    func testSpeechStringKeepsEnglishAsItIs() {
        let text = "Placeholder sentence, with (punctuation) and 3 numbers."
        XCTAssertEqual(NarrationText.speechString(text), text)
        XCTAssertTrue(NarrationText.isSpeakable(text))
    }

    func testSpeechStringLeavesOutArabicScriptOnly() {
        // One scalar from Arabic Presentation Forms-A and two from the Arabic block.
        let arabic = narrationScalars([0xFDFA, 0x0627, 0x0644])
        let text = "Placeholder start \(arabic) placeholder end."
        let spoken = NarrationText.speechString(text)
        XCTAssertFalse(ListenMeaningText.containsArabicScript(spoken))
        XCTAssertTrue(spoken.hasPrefix("Placeholder start "))
        XCTAssertTrue(spoken.hasSuffix(" placeholder end."))
        XCTAssertTrue(NarrationText.isSpeakable(text))
        XCTAssertFalse(NarrationText.isSpeakable(arabic), "Arabic alone is never read")
        XCTAssertFalse(NarrationText.isSpeakable("  ...  "))
    }

    func testStorySegmentsReadTitleHeadingsAndParagraphsInOrder() {
        let arabic = narrationScalars([0x0627, 0x0644])
        let story = Story(
            id: "sample",
            title: "Placeholder title",
            subtitle: "Placeholder subtitle",
            minutes: 3,
            sections: [
                StorySection(heading: "Placeholder heading one", paragraphs: [
                    StoryParagraph(text: "Placeholder paragraph A.", refs: []),
                    StoryParagraph(text: arabic, refs: []),
                    StoryParagraph(text: "Placeholder paragraph C.", refs: []),
                ]),
                StorySection(heading: nil, paragraphs: [
                    StoryParagraph(text: "Placeholder paragraph D.", refs: []),
                ]),
            ]
        )
        let segments = NarrationText.storySegments(story)
        XCTAssertEqual(segments.map(\.text), [
            "Placeholder title",
            "Placeholder heading one",
            "Placeholder paragraph A.",
            "Placeholder paragraph C.",
            "Placeholder paragraph D.",
        ])
        XCTAssertEqual(segments.map(\.kind), [.heading, .heading, .paragraph, .paragraph, .paragraph])
        XCTAssertEqual(segments.map(\.id), [
            NarrationText.storyTitleID,
            NarrationText.storyHeadingID(section: 0),
            NarrationText.storyParagraphID(section: 0, paragraph: 0),
            NarrationText.storyParagraphID(section: 0, paragraph: 2),
            NarrationText.storyParagraphID(section: 1, paragraph: 0),
        ])
        XCTAssertEqual(Set(segments.map(\.id)).count, segments.count)
    }

    func testHisnReadsOnlyTheTranslationRole() {
        let html = #"<span class="transliteration">Sample transliteration line.</span>"#
            + #"<span class="translation">Sample translation line.</span>"#
            + #"<span class="reference_label">Reference:</span>"#
        let segments = NarrationText.hadithSegments(englishHTML: html, isHisn: true)
        XCTAssertEqual(segments.map(\.text), ["Sample translation line."])
        XCTAssertEqual(NarrationText.spokenRoles(isHisn: true), [.translation])
    }

    func testHisnWithoutATranslationBlockReadsNothing() {
        let html = #"<p>Plain placeholder line.</p><span class="transliteration">Sample transliteration line.</span>"#
        XCTAssertTrue(NarrationText.hadithSegments(englishHTML: html, isHisn: true).isEmpty)
    }

    func testOtherCollectionsReadTheEnglishBodyParagraphs() {
        let html = "<p>Placeholder paragraph one.</p><p>Placeholder paragraph two.</p>"
        let segments = NarrationText.hadithSegments(englishHTML: html, isHisn: false)
        XCTAssertEqual(segments.map(\.text), ["Placeholder paragraph one.", "Placeholder paragraph two."])
        XCTAssertEqual(segments.map(\.text), HadithMarkup.paragraphs(html).map(\.plainText), "Read exactly as parsed for the screen")
        XCTAssertEqual(Set(segments.map(\.id)).count, 2)
    }

    func testHadithSegmentsLeaveOutFootnoteNumbersAndEmptyInput() {
        let html = "<p>Placeholder words<sup>7</sup> go on.</p>"
        let segments = NarrationText.hadithSegments(englishHTML: html, isHisn: false)
        XCTAssertEqual(segments.count, 1)
        XCTAssertFalse(segments.first?.text.contains("7") ?? true)
        XCTAssertTrue(segments.first?.text.hasPrefix("Placeholder words") ?? false)
        XCTAssertTrue(NarrationText.hadithSegments(englishHTML: nil, isHisn: false).isEmpty)
        XCTAssertTrue(NarrationText.hadithSegments(englishHTML: "", isHisn: true).isEmpty)
    }

    func testSourceIDsTellContentApart() {
        XCTAssertNotEqual(
            NarrationText.storySourceID(collection: "one", story: "a"),
            NarrationText.storySourceID(collection: "one", story: "b")
        )
        XCTAssertNotEqual(
            NarrationText.hadithSourceID(collection: "sample", number: "1", urn: 10),
            NarrationText.hadithSourceID(collection: "sample", number: "2", urn: 20)
        )
        XCTAssertEqual(NarrationText.hadithSourceID(collection: "sample", number: nil, urn: nil), "hadith:sample/-/-")
    }

    func testTheSampleSentenceIsPlainEnglish() {
        XCTAssertEqual(NarrationPlayer.sampleSentence, "This is how this voice sounds.")
        XCTAssertTrue(ListenMeaningText.isSpeakable(NarrationPlayer.sampleSentence))
    }
}

final class NarrationPlayerTests: XCTestCase {
    private static let suiteName = "NarrationPlayerTests"

    private struct Harness {
        let player: NarrationPlayer
        let engine: SilentNarrationEngine
        let defaults: UserDefaults
    }

    @MainActor
    private func makeHarness(
        voices: [NarrationVoiceDescriptor] = [voice("a.basic", "en-US", .basic), voice("b.enhanced", "en-US", .enhanced)]
    ) -> Harness {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        let engine = SilentNarrationEngine()
        let player = NarrationPlayer(
            engine: engine,
            defaults: defaults,
            voiceSource: { voices },
            preferredLanguages: { ["en-US"] }
        )
        return Harness(player: player, engine: engine, defaults: defaults)
    }

    @MainActor
    func testPlayReadsSegmentsInOrderThenGoesIdle() {
        let h = makeHarness()
        let segments = placeholderSegments(3)
        h.player.play(source: "one", segments: segments)
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertTrue(h.player.isActive(for: "one"))
        XCTAssertFalse(h.player.isActive(for: "two"))
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-0")
        XCTAssertNil(h.player.currentSegmentID(for: "two"))
        XCTAssertEqual(h.player.progressText, "1 of 3")

        h.engine.finish()
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-1")
        h.engine.finish()
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-2")
        h.engine.finish()

        XCTAssertEqual(h.player.state, .idle)
        XCTAssertNil(h.player.sourceID)
        XCTAssertTrue(h.player.segments.isEmpty)
        XCTAssertEqual(h.engine.spoken.map(\.segment), segments)
        XCTAssertEqual(h.engine.releaseCount, 1, "The session is given back at the end")
    }

    @MainActor
    func testWithoutTheFiveSkiesVoiceItSpeaksWithTheBestIPhoneVoice() {
        let h = makeHarness()
        XCTAssertEqual(h.player.fallbackVoice?.identifier, "b.enhanced")
        XCTAssertFalse(h.player.usesStudioVoice)
        XCTAssertFalse(h.player.studioHasFallenBack)
        h.player.play(source: "one", segments: placeholderSegments(2))
        XCTAssertEqual(h.engine.spoken.last?.voiceIdentifier, "b.enhanced")
        h.engine.finish()
        XCTAssertEqual(h.engine.spoken.last?.voiceIdentifier, "b.enhanced")
    }

    @MainActor
    func testPauseAndResume() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.pause()
        XCTAssertEqual(h.player.state, .paused)
        XCTAssertTrue(h.engine.isPaused)
        XCTAssertTrue(h.player.isActive(for: "one"))

        h.player.resume()
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertFalse(h.engine.isPaused)
        XCTAssertEqual(h.engine.spoken.count, 1, "Resume carries on, it does not read the segment again")

        h.player.togglePlayPause()
        XCTAssertEqual(h.player.state, .paused)
        h.player.togglePlayPause()
        XCTAssertEqual(h.player.state, .playing)
    }

    @MainActor
    func testSkipMovesOnAndEndsOnTheLastSegment() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.skip()
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-1")
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.engine.spoken.map(\.segment.id), ["segment-0", "segment-1"])
        h.player.skip()
        XCTAssertEqual(h.player.state, .idle)
    }

    @MainActor
    func testSkipWhilePausedStartsPlayingTheNextSegment() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(3))
        h.player.pause()
        h.player.skip()
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-1")
    }

    @MainActor
    func testStop() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.stop(ifSource: "two")
        XCTAssertEqual(h.player.state, .playing, "Another screen going away does not stop this one")
        h.player.stop(ifSource: "one")
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertFalse(h.engine.isSpeaking)
        h.engine.finish()
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(h.engine.spoken.count, 1)
    }

    @MainActor
    func testSpeedIsSavedAndReadsTheSegmentAgain() {
        let h = makeHarness()
        XCTAssertEqual(h.player.speed, .normal)
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.cycleSpeed()
        XCTAssertEqual(h.player.speed, .fast)
        XCTAssertEqual(h.engine.spoken.count, 2)
        XCTAssertEqual(h.engine.spoken.last?.speed, .fast)
        XCTAssertEqual(h.engine.spoken.last?.segment.id, "segment-0")
        XCTAssertEqual(NarrationSpeed.saved(in: h.defaults), .fast)

        let second = NarrationPlayer(engine: SilentNarrationEngine(), defaults: h.defaults, voiceSource: { [] })
        XCTAssertEqual(second.speed, .fast)
    }

    @MainActor
    func testSpeedChangeWhilePausedAppliesOnResume() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.pause()
        h.player.setSpeed(.slow)
        XCTAssertEqual(h.engine.spoken.count, 1)
        h.player.resume()
        XCTAssertEqual(h.engine.spoken.count, 2)
        XCTAssertEqual(h.engine.spoken.last?.speed, .slow)
        XCTAssertEqual(h.engine.spoken.last?.segment.id, "segment-0")
    }

    @MainActor
    func testANewSourceReplacesTheOldOne() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.play(source: "two", segments: placeholderSegments(1))
        XCTAssertTrue(h.player.isActive(for: "two"))
        XCTAssertFalse(h.player.isActive(for: "one"))
        XCTAssertEqual(h.player.progressText, "1 of 1")
    }

    @MainActor
    func testNothingToReadStaysIdle() {
        let h = makeHarness()
        h.player.play(source: "one", segments: [])
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertTrue(h.engine.spoken.isEmpty)
    }

    @MainActor
    func testNoVoiceShowsANoticeAndStaysIdle() {
        let h = makeHarness(voices: [])
        h.engine.hasVoice = false
        h.player.play(source: "one", segments: placeholderSegments(2))
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(h.player.notice, NarrationPlayer.noVoiceMessage)
        XCTAssertNil(h.player.fallbackVoice)
    }

    @MainActor
    func testSegmentsTheVoiceCannotReadAreSkipped() {
        let h = makeHarness()
        let arabic = narrationScalars([0x0627, 0x0644])
        let segments = [
            NarrationSegment(id: "x", text: arabic),
            NarrationSegment(id: "y", text: "Placeholder paragraph."),
        ]
        h.player.play(source: "one", segments: segments)
        XCTAssertEqual(h.engine.spoken.map(\.segment.id), ["y"])
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "y")

        h.player.play(source: "two", segments: [NarrationSegment(id: "x", text: arabic)])
        XCTAssertEqual(h.player.state, .idle)
    }

    @MainActor
    func testInterruptionPausesAndResumeReadsTheSegmentAgain() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.engine.finish()
        h.player.interrupted()
        XCTAssertEqual(h.player.state, .paused)
        XCTAssertFalse(h.engine.isSpeaking)
        h.player.resume()
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.engine.spoken.map(\.segment.id), ["segment-0", "segment-1", "segment-1"])
    }

    @MainActor
    func testSamplePausesNarrationAndUsesTheNeutralSentence() {
        let h = makeHarness()
        h.player.play(source: "one", segments: placeholderSegments(2))
        h.player.playSample(voiceIdentifier: "a.basic")
        XCTAssertEqual(h.player.state, .paused)
        XCTAssertTrue(h.player.isActive(for: "one"), "The control bar stays while a sample plays")
        XCTAssertEqual(h.player.samplingVoiceID, "a.basic")
        XCTAssertEqual(h.engine.spoken.last?.segment.text, NarrationPlayer.sampleSentence)
        XCTAssertEqual(h.engine.spoken.last?.voiceIdentifier, "a.basic")
        XCTAssertEqual(h.engine.spoken.last?.speed, .normal)

        h.engine.finish()
        XCTAssertNil(h.player.samplingVoiceID)
        XCTAssertEqual(h.player.state, .paused)

        h.player.resume()
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.engine.spoken.last?.segment.id, "segment-0")
    }

    @MainActor
    func testSampleWhileIdleEndsIdleAndGivesTheSessionBack() {
        let h = makeHarness()
        h.player.playSample(voiceIdentifier: "b.enhanced")
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(h.player.samplingVoiceID, "b.enhanced")
        h.engine.finish()
        XCTAssertNil(h.player.samplingVoiceID)
        XCTAssertEqual(h.engine.releaseCount, 1)

        h.player.playSample(voiceIdentifier: "a.basic")
        h.player.stopSample()
        XCTAssertNil(h.player.samplingVoiceID)
        XCTAssertFalse(h.engine.isSpeaking)
    }

    @MainActor
    func testRefreshVoicesPicksUpADownloadedVoice() {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        var installed = [voice("a.basic", "en-US", .basic)]
        let player = NarrationPlayer(
            engine: SilentNarrationEngine(),
            defaults: defaults,
            voiceSource: { installed },
            preferredLanguages: { ["en-US"] }
        )
        XCTAssertEqual(player.fallbackVoice?.identifier, "a.basic")
        installed.append(voice("b.premium", "en-US", .premium))
        player.refreshVoices()
        XCTAssertEqual(player.fallbackVoice?.identifier, "b.premium")
        XCTAssertEqual(player.voices.map(\.identifier), ["b.premium", "a.basic"])
    }

    // MARK: - With the Quran recitation

    @MainActor
    private func makeRecitation() -> ListenPlayer {
        let suiteName = "NarrationPlayerTests.recitation"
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
    func testStartingNarrationPausesTheRecitation() {
        let h = makeHarness()
        let recitation = makeRecitation()
        h.player.attach(recitation: recitation)
        recitation.play(recitationItem())
        XCTAssertEqual(recitation.state, .playing)

        h.player.play(source: "one", segments: placeholderSegments(2))
        XCTAssertEqual(recitation.state, .paused)
        XCTAssertEqual(h.player.state, .playing)
    }

    @MainActor
    func testStartingTheRecitationStopsNarration() async {
        let h = makeHarness()
        let recitation = makeRecitation()
        h.player.attach(recitation: recitation)
        h.player.play(source: "one", segments: placeholderSegments(2))
        XCTAssertEqual(h.player.state, .playing)

        recitation.play(recitationItem())
        for _ in 0..<200 where h.player.state != .idle {
            await Task.yield()
        }
        XCTAssertEqual(h.player.state, .idle)
        XCTAssertEqual(recitation.state, .playing)
        XCTAssertEqual(h.engine.releaseCount, 0, "The recitation is using the audio session: do not give it back")
    }
}
