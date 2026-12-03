import XCTest
@testable import FiveSkies

// The hands-free queue (FiveSkies/Narration/NarrationQueue*.swift) with made-up items and a fake voice.
// Every text is a placeholder. No story text and no religious text.

@MainActor
private final class FakeQueueVoice: NarrationQueueVoice {
    var onFinished: (@MainActor (String) -> Void)?
    var onInterrupted: (@MainActor () -> Void)?
    private(set) var failureNotice: String?

    /// Set to make every `play` fail the way a phone without an English voice does.
    var missingVoiceNotice: String?
    private(set) var played: [String] = []
    private(set) var current: String?
    private(set) var stopCount = 0

    func play(source: String, segments: [NarrationSegment]) -> Bool {
        failureNotice = nil
        if let missingVoiceNotice {
            failureNotice = missingVoiceNotice
            return false
        }
        played.append(source)
        current = source
        return true
    }

    func stop() {
        stopCount += 1
        current = nil
    }

    /// Ends the current item as if the voice had read it to its end.
    func finish() {
        guard let source = current else { return }
        current = nil
        onFinished?(source)
    }

    /// Ends the current item as if something else took the voice.
    func interrupt() {
        current = nil
        onInterrupted?()
    }
}

/// Counts how often items were asked for their text and which ones were heard to the end.
@MainActor
private final class QueueLog {
    var loads: [String] = []
    var finished: [String] = []
    var moreCalls = 0
}

@MainActor
private func placeholderItem(_ id: String, log: QueueLog, empty: Bool = false) -> NarrationQueueItem {
    NarrationQueueItem(id: id, title: "Item \(id)", onFinished: { log.finished.append(id) }) {
        log.loads.append(id)
        if empty { return [] }
        return [NarrationSegment(id: "segment-\(id)", text: "Placeholder text for item \(id).")]
    }
}

@MainActor
private func placeholderItems(_ ids: [String], log: QueueLog) -> [NarrationQueueItem] {
    ids.map { placeholderItem($0, log: log) }
}

@MainActor private func source(_ item: String, queue: String = "list") -> String {
    NarrationQueue.sourceID(queue: queue, item: item)
}

final class NarrationQueueTests: XCTestCase {
    @MainActor
    func testPlaysEveryItemInOrderThenStops() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log))
        await queue.settle()
        XCTAssertEqual(queue.phase, .playing)
        XCTAssertTrue(queue.isActive(for: "list"))
        XCTAssertFalse(queue.isActive(for: "other"))
        XCTAssertEqual(queue.currentItem?.id, "a")
        XCTAssertEqual(queue.upNextTitle, "Item b")
        XCTAssertEqual(queue.positionText, "1 of 3")

        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "c")
        XCTAssertNil(queue.upNextTitle)
        XCTAssertFalse(queue.hasNext)
        voice.finish()
        await queue.settle()

        XCTAssertEqual(queue.phase, .idle)
        XCTAssertNil(queue.queueID)
        XCTAssertNil(queue.notice)
        XCTAssertEqual(voice.played, [source("a"), source("b"), source("c")])
        XCTAssertEqual(log.finished, ["a", "b", "c"])
    }

    @MainActor
    func testTextIsBuiltOnlyWhenPlaybackReachesAnItem() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log))
        await queue.settle()
        XCTAssertEqual(log.loads, ["a"])
        voice.finish()
        await queue.settle()
        XCTAssertEqual(log.loads, ["a", "b"])
    }

    @MainActor
    func testStartAtIsKeptInsideTheList() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log), startAt: 1)
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")

        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log), startAt: 99)
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "c")

        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log), startAt: -4)
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "a")
    }

    @MainActor
    func testNextAndPreviousMoveByOneItem() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log))
        await queue.settle()
        XCTAssertFalse(queue.hasPrevious)

        queue.next()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")
        XCTAssertTrue(queue.hasPrevious)

        queue.previous()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "a")

        // On the first item, previous reads it again from its start.
        queue.previous()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "a")
        XCTAssertEqual(queue.phase, .playing)
        XCTAssertEqual(voice.played, [source("a"), source("b"), source("a"), source("a")])
        // Skipped items were not heard to the end.
        XCTAssertEqual(log.finished, [])
    }

    @MainActor
    func testNextOnTheLastItemEndsTheQueue() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b"], log: log), startAt: 1)
        await queue.settle()
        queue.next()
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertNil(voice.current)
    }

    @MainActor
    func testItemsWithNothingToReadArePassedOverBothWays() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        let items = [
            placeholderItem("a", log: log),
            placeholderItem("b", log: log, empty: true),
            placeholderItem("c", log: log),
        ]
        queue.start(id: "list", items: items)
        await queue.settle()
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "c")

        queue.previous()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "a")
        XCTAssertEqual(voice.played, [source("a"), source("c"), source("a")])
    }

    @MainActor
    func testPreviousTurnsRoundWhenNothingBeforeCanBeRead() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        let items = [
            placeholderItem("a", log: log, empty: true),
            placeholderItem("b", log: log),
        ]
        queue.start(id: "list", items: items)
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")
        queue.previous()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")
        XCTAssertEqual(queue.phase, .playing)
    }

    @MainActor
    func testAListWithNothingToReadEndsQuietly() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: [placeholderItem("a", log: log, empty: true)])
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(voice.played, [])

        queue.start(id: "list", items: [])
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(queue.noticeText(for: "list"), NarrationQueue.nothingToRead)
        XCTAssertNil(queue.noticeText(for: "other"))
    }

    @MainActor
    func testStopAfterThisItem() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log))
        await queue.settle()
        queue.toggleStopsAfterCurrent()
        XCTAssertTrue(queue.stopsAfterCurrent)
        XCTAssertNil(queue.upNextTitle)

        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertFalse(queue.stopsAfterCurrent)
        XCTAssertEqual(voice.played, [source("a")])
        XCTAssertEqual(log.finished, ["a"])
    }

    @MainActor
    func testGoingToAnotherItemClearsStopAfterThisItem() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b", "c"], log: log))
        await queue.settle()
        queue.setStopsAfterCurrent(true)
        queue.next()
        await queue.settle()
        XCTAssertFalse(queue.stopsAfterCurrent)
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "c")
    }

    @MainActor
    func testStopForgetsTheListAndStopsTheVoice() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b"], log: log))
        await queue.settle()
        queue.stop(ifQueue: "other")
        XCTAssertEqual(queue.phase, .playing)
        queue.stop(ifQueue: "list")
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertNil(voice.current)
        XCTAssertEqual(queue.items.count, 0)

        // A late "finished" from the voice does nothing.
        voice.onFinished?(source("a"))
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(voice.played, [source("a")])
    }

    @MainActor
    func testAnInterruptionEndsTheQueueWithoutTouchingTheVoice() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b"], log: log))
        await queue.settle()
        let stopsBefore = voice.stopCount
        voice.interrupt()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(voice.stopCount, stopsBefore)
        XCTAssertEqual(log.finished, [])
    }

    @MainActor
    func testNoVoiceStopsWithTheVoicesOwnLine() async {
        let voice = FakeQueueVoice()
        voice.missingVoiceNotice = "No voice here."
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b"], log: log))
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(queue.noticeText(for: "list"), "No voice here.")
        XCTAssertEqual(log.loads, ["a"])
    }

    // MARK: - Items that load page by page

    @MainActor
    func testMoreIsAskedOnlyWhenTheLastKnownItemStarts() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a", "b"], log: log)) {
            log.moreCalls += 1
            if log.moreCalls == 1 {
                return .items(placeholderItems(["c", "d"], log: log), hasMore: false)
            }
            return .end
        }
        await queue.settle()
        XCTAssertEqual(log.moreCalls, 0)
        XCTAssertTrue(queue.hasNext)
        XCTAssertEqual(queue.positionText, "1")

        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "b")
        voice.finish()
        await queue.settle()
        XCTAssertEqual(log.moreCalls, 1)
        XCTAssertEqual(queue.currentItem?.id, "c")
        XCTAssertEqual(queue.items.count, 4)
        XCTAssertEqual(queue.positionText, "3 of 4")

        voice.finish()
        await queue.settle()
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(log.moreCalls, 1)
        XCTAssertEqual(voice.played, [source("a"), source("b"), source("c"), source("d")])
    }

    @MainActor
    func testAPageThatCannotLoadStopsWithAPlainLine() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a"], log: log)) {
            log.moreCalls += 1
            return .halt("Try again later.")
        }
        await queue.settle()
        XCTAssertEqual(queue.phase, .playing)
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(queue.noticeText(for: "list"), "\(NarrationQueue.haltPrefix) Try again later.")
        // Once ahead of time, and one more try when playback got there.
        XCTAssertEqual(log.moreCalls, 2)
        XCTAssertEqual(log.finished, ["a"])
    }

    @MainActor
    func testAPageThatFailsAheadOfTimeGetsOneMoreTry() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: placeholderItems(["a"], log: log)) {
            log.moreCalls += 1
            if log.moreCalls == 1 { return .halt("Try again later.") }
            return .items(placeholderItems(["b"], log: log), hasMore: false)
        }
        await queue.settle()
        voice.finish()
        await queue.settle()
        XCTAssertEqual(queue.phase, .playing)
        XCTAssertEqual(queue.currentItem?.id, "b")
        XCTAssertNil(queue.notice)
    }

    @MainActor
    func testAQueueCanStartWithNoItemsAndLoadItsFirstPage() async {
        let voice = FakeQueueVoice()
        let log = QueueLog()
        let queue = NarrationQueue(voice: voice)
        queue.start(id: "list", items: []) {
            log.moreCalls += 1
            return .items(placeholderItems(["a"], log: log), hasMore: false)
        }
        await queue.settle()
        XCTAssertEqual(queue.currentItem?.id, "a")
        XCTAssertEqual(log.moreCalls, 1)
    }

    // MARK: - Copy and builders

    func testUpNextLine() {
        XCTAssertEqual(NarrationQueueCopy.upNext(title: "Item b", stopsAfterCurrent: false, hasMore: true), "Up next: Item b")
        XCTAssertEqual(NarrationQueueCopy.upNext(title: "Item b", stopsAfterCurrent: true, hasMore: true), NarrationQueueCopy.stopsAfter)
        XCTAssertEqual(NarrationQueueCopy.upNext(title: nil, stopsAfterCurrent: false, hasMore: true), NarrationQueueCopy.moreToCome)
        XCTAssertEqual(NarrationQueueCopy.upNext(title: nil, stopsAfterCurrent: false, hasMore: false), NarrationQueueCopy.lastOne)
    }

    func testFirstUnread() {
        XCTAssertEqual(NarrationQueueBuilder.firstUnread([true, true, false, false]), 2)
        XCTAssertEqual(NarrationQueueBuilder.firstUnread([false, true]), 0)
        XCTAssertEqual(NarrationQueueBuilder.firstUnread([true, true]), 0)
        XCTAssertEqual(NarrationQueueBuilder.firstUnread([]), 0)
    }

    @MainActor func testQueueAndSourceIDs() {
        XCTAssertEqual(NarrationQueueBuilder.storiesQueueID(collection: "sample"), "stories:sample")
        XCTAssertTrue(NarrationQueueBuilder.storiesQueueID(collection: "sample").hasPrefix(NarrationQueueBuilder.storiesQueuePrefix))
        XCTAssertNotEqual(
            NarrationQueueBuilder.bookQueueID(collection: "sample", book: "1"),
            NarrationQueueBuilder.bookQueueID(collection: "sample", book: "2")
        )
        XCTAssertTrue(NarrationQueue.sourceID(queue: "list", item: "a").hasPrefix(NarrationQueue.sourcePrefix))
    }

    @MainActor
    func testStoryItemsKeepTheCollectionsOrderAndReportTheStoryHeard() async {
        let stories = ["one", "two"].map { id in
            Story(
                id: id,
                title: "Placeholder title \(id)",
                subtitle: nil,
                minutes: nil,
                sections: [StorySection(heading: nil, paragraphs: [StoryParagraph(text: "Placeholder paragraph \(id).", refs: [])])]
            )
        }
        let collection = StoryCollection(id: "sample", title: "Sample", intro: nil, items: stories)
        var heard: [String] = []
        let items = NarrationQueueBuilder.storyItems(collection) { heard.append($0) }
        XCTAssertEqual(items.map(\.id), ["one", "two"])
        XCTAssertEqual(items.map(\.title), ["Placeholder title one", "Placeholder title two"])
        let segments = await items[1].segments()
        XCTAssertEqual(segments, NarrationText.storySegments(stories[1]))
        items[1].onFinished?()
        XCTAssertEqual(heard, ["two"])
    }

    @MainActor
    func testHadithItemsReadOnlyTheEnglishTranslation() async {
        let hadiths = [1, 2].map { FakeHadithProvider.sample(collection: "sample", number: $0, book: "1") }
        let items = NarrationQueueBuilder.hadithItems(hadiths, collectionTitle: "Sample Collection", isHisn: false)
        XCTAssertEqual(items.map(\.title), ["Sample Collection 1", "Sample Collection 2"])
        XCTAssertEqual(Set(items.map(\.id)).count, 2)
        let segments = await items[0].segments()
        XCTAssertEqual(segments.map(\.text), [FakeHadithProvider.sampleEnglish])

        let entry = FakeHadithProvider.hisnSample(number: 1)
        let hisn = NarrationQueueBuilder.hadithItems([entry], collectionTitle: "Sample", isHisn: true, offset: 5)
        let spoken = await hisn[0].segments()
        XCTAssertEqual(spoken, NarrationText.hadithSegments(englishHTML: entry.english?.body, isHisn: true))
        XCTAssertEqual(spoken.map(\.text), [FakeHadithProvider.hisnTranslation])
        XCTAssertTrue(hisn[0].id.hasPrefix("5-"))
    }

    @MainActor
    func testBookPagerAsksForOnePageAndStopsWhenThereIsNoNext() async {
        let ended = NarrationQueueBookPager(
            provider: FakeHadithProvider(),
            collection: "bukhari",
            collectionTitle: "Sample Collection",
            book: "1",
            nextPage: nil,
            loadedCount: 10
        )
        XCTAssertFalse(ended.hasMore)
        let endedAnswer = await ended.more()
        if case .end = endedAnswer {} else { XCTFail("expected the end") }

        // The made-up provider has one page: page 2 is empty and has no next.
        let pager = NarrationQueueBookPager(
            provider: FakeHadithProvider(),
            collection: "bukhari",
            collectionTitle: "Sample Collection",
            book: "1",
            nextPage: 2,
            loadedCount: 10
        )
        XCTAssertTrue(pager.hasMore)
        let pageAnswer = await pager.more()
        if case .items(let items, let hasMore) = pageAnswer {
            XCTAssertTrue(items.isEmpty)
            XCTAssertFalse(hasMore)
        } else {
            XCTFail("expected a page")
        }
        XCTAssertFalse(pager.hasMore)
    }
}

/// The queue on top of the real narrator with the silent engine.
final class NarrationQueuePlayerTests: XCTestCase {
    private static let suiteName = "NarrationQueuePlayerTests"

    @MainActor
    private func makePlayer() -> (NarrationPlayer, SilentNarrationEngine) {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        let engine = SilentNarrationEngine()
        let voices = [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice", language: "en-US", quality: .basic)]
        let player = NarrationPlayer(
            engine: engine,
            defaults: defaults,
            voiceSource: { voices },
            preferredLanguages: { ["en-US"] }
        )
        return (player, engine)
    }

    /// Waits until `condition` holds, for at most two seconds.
    @MainActor
    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    @MainActor
    private func twoPartItem(_ id: String) -> NarrationQueueItem {
        NarrationQueueItem(id: id, title: "Item \(id)") {
            [
                NarrationSegment(id: "\(id)-0", text: "Placeholder part one of \(id)."),
                NarrationSegment(id: "\(id)-1", text: "Placeholder part two of \(id)."),
            ]
        }
    }

    @MainActor
    func testTheNextItemStartsWhenThePlayerFinishesTheLastSegment() async {
        let (player, engine) = makePlayer()
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: player))
        queue.start(id: "list", items: [twoPartItem("a"), twoPartItem("b")])
        await wait { queue.phase == .playing }
        XCTAssertTrue(player.isActive(for: NarrationQueue.sourceID(queue: "list", item: "a")))

        engine.finish()
        XCTAssertEqual(player.index, 1)
        engine.finish()
        await wait { player.isActive(for: NarrationQueue.sourceID(queue: "list", item: "b")) }
        XCTAssertEqual(queue.currentItem?.id, "b")

        engine.finish()
        engine.finish()
        await wait { queue.phase == .idle }
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(player.state, .idle)
        XCTAssertEqual(engine.spoken.count, 4)
    }

    @MainActor
    func testStoppingThePlayerPartWayEndsTheQueue() async {
        let (player, engine) = makePlayer()
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: player))
        queue.start(id: "list", items: [twoPartItem("a"), twoPartItem("b")])
        await wait { queue.phase == .playing }
        player.stop()
        await wait { queue.phase == .idle }
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertEqual(engine.spoken.count, 1)
    }

    @MainActor
    func testOtherContentTakingTheVoiceEndsTheQueueAndKeepsPlaying() async {
        let (player, _) = makePlayer()
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: player))
        queue.start(id: "list", items: [twoPartItem("a"), twoPartItem("b")])
        await wait { queue.phase == .playing }
        player.play(source: "other", segments: [NarrationSegment(id: "x", text: "Placeholder other text.")])
        await wait { queue.phase == .idle }
        XCTAssertEqual(queue.phase, .idle)
        XCTAssertTrue(player.isActive(for: "other"))
    }

    @MainActor
    func testTheQueuesOwnStopStopsThePlayer() async {
        let (player, _) = makePlayer()
        let queue = NarrationQueue(voice: NarrationPlayerQueueVoice(player: player))
        queue.start(id: "list", items: [twoPartItem("a")])
        await wait { queue.phase == .playing }
        queue.stop()
        XCTAssertEqual(player.state, .idle)
        XCTAssertEqual(queue.phase, .idle)
    }
}
