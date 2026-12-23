import XCTest
@testable import FiveSkies

/// Canned answers for the stories route. Counts the calls and remembers the ETag sent.
final class StoriesFakeFetcher: StoriesFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var getAnswer: Result<StoriesResponse, RelayError> = .failure(.transport)
    private var headAnswer: Result<StoriesResponse, RelayError> = .failure(.transport)
    private var gets: [String?] = []
    private var heads = 0

    func serveGet(_ response: StoriesResponse) {
        lock.withLock { getAnswer = .success(response) }
    }

    func failGet(_ error: RelayError) {
        lock.withLock { getAnswer = .failure(error) }
    }

    func serveHead(_ response: StoriesResponse) {
        lock.withLock { headAnswer = .success(response) }
    }

    /// The ETag sent with each GET, in order.
    var getETags: [String?] {
        lock.withLock { gets }
    }

    var headCount: Int {
        lock.withLock { heads }
    }

    func get(etag: String?) async throws -> StoriesResponse {
        let answer: Result<StoriesResponse, RelayError> = lock.withLock {
            gets.append(etag)
            return getAnswer
        }
        return try answer.get()
    }

    func head() async throws -> StoriesResponse {
        let answer: Result<StoriesResponse, RelayError> = lock.withLock {
            heads += 1
            return headAnswer
        }
        return try answer.get()
    }
}

/// A clock the store reads, moved by hand.
final class StoriesTestClock: @unchecked Sendable {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

/// Stories: decoding, reference checks, the gate, staleness and the saved copy.
/// Made-up placeholder strings only. No story text and no religious text.
final class StoriesTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("StoriesTests-\(UUID().uuidString)", isDirectory: true)
        suiteName = "StoriesTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suiteName)
        try super.tearDownWithError()
    }

    private static func sampleJSON(reviewed: Bool = false, version: Int = 1, secondParagraph: String = "Paragraph two") -> String {
        """
        { "version": \(version), "updated": "2026-12-02", "reviewed": \(reviewed),
          "collections": [
            { "id": "howto", "title": "Collection two", "intro": "Intro two",
              "items": [ { "id": "item-two", "title": "Item two", "minutes": 3,
                "sections": [ { "heading": "Heading", "paragraphs": [ { "text": "Paragraph", "refs": [] } ] } ] } ] },
            { "id": "prophets", "title": "Collection one", "intro": "Intro one",
              "items": [ { "id": "item-one", "title": "Item one", "subtitle": "Subtitle one", "minutes": 6,
                "sections": [
                  { "heading": "Heading one",
                    "paragraphs": [
                      { "text": "Paragraph one",
                        "refs": [ {"type":"quran","sura":2,"first":30,"last":39},
                                  {"type":"hadith","collection":"bukhari","number":"3326","verified":true} ] },
                      { "text": "\(secondParagraph)", "refs": [ {"type":"quran","sura":1,"first":1} ] } ] },
                  { "heading": "Heading two", "paragraphs": [ { "text": "Paragraph three" } ] },
                  { "paragraphs": [ { "text": "Paragraph four", "refs": [ {"type":"other","x":1} ] } ] } ] } ] },
            { "id": "unknown-kind", "title": "Collection three", "items": [ { "id": "x", "title": "X" } ] },
            { "id": "lessons", "title": "Collection four", "items": [] }
          ] }
        """
    }

    private static func sampleData(reviewed: Bool = false, secondParagraph: String = "Paragraph two") -> Data {
        Data(sampleJSON(reviewed: reviewed, secondParagraph: secondParagraph).utf8)
    }

    @MainActor
    private func makeStore(
        fetcher: StoriesFakeFetcher?,
        arguments: [String] = [],
        clock: StoriesTestClock? = nil
    ) -> StoriesStore {
        let clock = clock ?? StoriesTestClock(start)
        return StoriesStore(
            fetcher: fetcher,
            directory: root,
            defaults: defaults,
            arguments: arguments,
            now: { clock.now }
        )
    }

    // MARK: - Decoding

    func testDecodesSchemaVersionOne() throws {
        let document = try StoriesDocument.decode(Self.sampleData())
        XCTAssertEqual(document.version, 1)
        XCTAssertEqual(document.updated, "2026-12-02")
        XCTAssertFalse(document.reviewed)
        XCTAssertEqual(document.collections.count, 4)

        let prophets = try XCTUnwrap(document.collection("prophets"))
        XCTAssertEqual(prophets.title, "Collection one")
        XCTAssertEqual(prophets.intro, "Intro one")
        XCTAssertEqual(prophets.kind, .prophets)
        let story = try XCTUnwrap(prophets.items.first)
        XCTAssertEqual(story.id, "item-one")
        XCTAssertEqual(story.title, "Item one")
        XCTAssertEqual(story.subtitle, "Subtitle one")
        XCTAssertEqual(story.minutes, 6)
        XCTAssertEqual(story.minutesText, "6 min read")
        XCTAssertEqual(story.sections.count, 3)
        XCTAssertEqual(story.sections[0].heading, "Heading one")
        XCTAssertEqual(story.sections[0].paragraphs.map(\.text), ["Paragraph one", "Paragraph two"])
        XCTAssertEqual(story.sections[0].paragraphs[0].refs, [
            StoryRef.quran(sura: 2, first: 30, last: 39),
            StoryRef.hadith(collection: "bukhari", number: "3326", verified: true),
        ])
        // Missing refs, a missing heading and an unknown ref type all decode.
        XCTAssertEqual(story.sections[1].paragraphs[0].refs, [])
        XCTAssertNil(story.sections[2].heading)
        XCTAssertEqual(story.sections[2].paragraphs[0].refs.first?.type, "other")
    }

    func testReviewedFlagAndMissingFields() throws {
        XCTAssertTrue(try StoriesDocument.decode(Self.sampleData(reviewed: true)).reviewed)
        let bare = try StoriesDocument.decode(Data(#"{"version":1,"collections":[]}"#.utf8))
        XCTAssertFalse(bare.reviewed)
        XCTAssertEqual(bare.updated, "")
        XCTAssertEqual(bare.storyCount, 0)
    }

    func testOtherVersionsAndBrokenJSONAreRefused() {
        XCTAssertThrowsError(try StoriesDocument.decode(Data(Self.sampleJSON(version: 2).utf8))) { error in
            XCTAssertEqual(error as? StoriesDecodeError, .unsupportedVersion(2))
        }
        XCTAssertThrowsError(try StoriesDocument.decode(Data("not json".utf8))) { error in
            XCTAssertEqual(error as? StoriesDecodeError, .malformed)
        }
        XCTAssertThrowsError(try StoriesDocument.decode(Data(#"{"version":1}"#.utf8)))
    }

    func testShownCollectionsUseTheFixedOrderAndSkipUnknownOrEmptyOnes() throws {
        let document = try StoriesDocument.decode(Self.sampleData())
        XCTAssertEqual(document.shownCollections.map(\.id), ["prophets", "howto"])
        XCTAssertEqual(document.storyCount, 2)
        XCTAssertEqual(StoryCollectionKind.allCases.map(\.rawValue), ["prophets", "sahaba", "seerah", "history", "lessons", "howto"])
        XCTAssertEqual(StoryCollectionKind.allCases.map(\.groupTitle), [
            "Stories of the prophets", "Companions", "Life of the Prophet", "History", "Lessons", "How to: wudu and prayer",
        ])
    }

    func testANumberSentAsADigitStillDecodes() throws {
        let ref = try JSONDecoder().decode(StoryRef.self, from: Data(#"{"type":"hadith","collection":"muslim","number":8}"#.utf8))
        XCTAssertEqual(ref.number, "8")
        XCTAssertEqual(ref.target, .hadith(collection: "muslim", number: "8", verified: false))
    }

    // MARK: - Reference checks

    func testQuranRefsInRange() {
        XCTAssertEqual(StoryRef.quran(sura: 2, first: 30, last: 39).target, .quran(AyahRange(sura: 2, first: 30, last: 39)))
        XCTAssertEqual(StoryRef.quran(sura: 1, first: 1).target, .quran(AyahRange(sura: 1, first: 1, last: 1)))
        XCTAssertEqual(StoryRef.quran(sura: 114, first: 6, last: 6).target, .quran(AyahRange(sura: 114, first: 6, last: 6)))
        XCTAssertTrue(StoryRef.quran(sura: 114, first: 1, last: 6).isValid)
    }

    func testQuranRefsOutOfRangeAreRefused() {
        XCTAssertNil(StoryRef.quran(sura: 0, first: 1).target)
        XCTAssertNil(StoryRef.quran(sura: 115, first: 1).target)
        XCTAssertNil(StoryRef.quran(sura: -1, first: 1).target)
        XCTAssertNil(StoryRef.quran(sura: 2, first: 0, last: 3).target)
        XCTAssertNil(StoryRef.quran(sura: 2, first: 40, last: 39).target, "first must not be after last")
        XCTAssertNil(StoryRef(type: "quran", sura: 2).target, "first is needed")
        XCTAssertNil(StoryRef(type: "quran", first: 1).target, "sura is needed")
    }

    func testQuranRefsAreCheckedAgainstTheBundledText() throws {
        let data = try QuranBundle.load()
        guard case .quran(let inside)? = StoryRef.quran(sura: 2, first: 30, last: 39).target,
              case .quran(let beyond)? = StoryRef.quran(sura: 1, first: 1, last: 8).target
        else {
            return XCTFail("both refs pass the plain range check")
        }
        XCTAssertTrue(inside.isValid(in: data))
        XCTAssertFalse(beyond.isValid(in: data), "sura 1 has 7 ayahs")
    }

    func testHadithRefs() {
        XCTAssertEqual(
            StoryRef.hadith(collection: "bukhari", number: "3326", verified: true).target,
            .hadith(collection: "bukhari", number: "3326", verified: true)
        )
        XCTAssertEqual(
            StoryRef.hadith(collection: "muslim", number: "8 a").target,
            .hadith(collection: "muslim", number: "8 a", verified: false)
        )
        XCTAssertNil(StoryRef.hadith(collection: "abudawud", number: "1").target, "not a collection the app shows")
        XCTAssertNil(StoryRef.hadith(collection: "hisn", number: "1").target)
        XCTAssertNil(StoryRef.hadith(collection: "bukhari", number: "").target)
        XCTAssertNil(StoryRef.hadith(collection: "bukhari", number: "1/2").target)
        XCTAssertNil(StoryRef(type: "hadith", collection: "bukhari").target)
        XCTAssertNil(StoryRef(type: "other").target)
        XCTAssertEqual(StoriesRules.hadithCollections, ["bukhari", "muslim"])
    }

    func testInvalidRefCount() throws {
        let document = try StoriesDocument.decode(Self.sampleData())
        XCTAssertEqual(document.invalidRefCount(), 1, "only the unknown type")
    }

    func testChipWords() {
        XCTAssertEqual(StoryRefText.quran(AyahRange(sura: 2, first: 30, last: 39), suraName: "Name"), "Name 2:30-39")
        XCTAssertEqual(StoryRefText.quran(AyahRange(sura: 2, first: 30), suraName: nil), "2:30")
        XCTAssertEqual(StoryRefText.hadith(collection: "bukhari", number: "3326", verified: true), "Sahih al-Bukhari 3326")
        XCTAssertEqual(StoryRefText.hadith(collection: "muslim", number: "8 a", verified: false), "Sahih Muslim 8 a (to check)")
        XCTAssertEqual(StoryRefText.unusable(StoryRef.quran(sura: 115, first: 1, last: 2)), "Quran 115:1-2 (cannot open)")
        XCTAssertEqual(StoryRefText.unusable(StoryRef(type: "other")), "Reference (cannot open)")
    }

    // MARK: - Gate

    func testGateRule() {
        XCTAssertFalse(StoriesGate.isVisible(showDrafts: false, reviewed: nil))
        XCTAssertFalse(StoriesGate.isVisible(showDrafts: false, reviewed: false))
        XCTAssertTrue(StoriesGate.isVisible(showDrafts: false, reviewed: true))
        XCTAssertTrue(StoriesGate.isVisible(showDrafts: true, reviewed: nil))
        XCTAssertTrue(StoriesGate.isVisible(showDrafts: true, reviewed: false))
        XCTAssertTrue(StoriesGate.isVisible(showDrafts: true, reviewed: true))

        XCTAssertTrue(StoriesGate.showsDraftBanner(reviewed: false))
        XCTAssertFalse(StoriesGate.showsDraftBanner(reviewed: true))
        XCTAssertEqual(StoriesGate.draftBanner, "Draft. Not yet reviewed by a scholar.")

        XCTAssertFalse(StoriesGate.mayDownload(showDrafts: false, remoteReviewed: nil))
        XCTAssertFalse(StoriesGate.mayDownload(showDrafts: false, remoteReviewed: false))
        XCTAssertTrue(StoriesGate.mayDownload(showDrafts: false, remoteReviewed: true))
        XCTAssertTrue(StoriesGate.mayDownload(showDrafts: true, remoteReviewed: false))
    }

    func testSwitchDefaultsToOffAndTheLaunchArgumentTurnsItOn() {
        XCTAssertEqual(StoriesGate.showDraftsKey, "stories.showDrafts")
        XCTAssertEqual(StoriesGate.launchArgument, "-FSShowDrafts")
        XCTAssertFalse(StoriesGate.showDrafts(defaults: defaults, arguments: ["app"]))
        XCTAssertTrue(StoriesGate.showDrafts(defaults: defaults, arguments: ["app", "-FSShowDrafts"]))
        defaults.set(true, forKey: StoriesGate.showDraftsKey)
        XCTAssertTrue(StoriesGate.showDrafts(defaults: defaults, arguments: ["app"], ownerMode: true))
        XCTAssertFalse(StoriesGate.showDrafts(defaults: defaults, arguments: ["app"], ownerMode: false))
        XCTAssertTrue(StoriesGate.showDrafts(defaults: defaults, arguments: ["app", "-FSShowDrafts"], ownerMode: false))
    }

    @MainActor
    func testStoreGateFollowsTheSwitch() {
        let store = makeStore(fetcher: nil)
        XCTAssertFalse(store.showDrafts)
        XCTAssertFalse(store.isVisible, "nothing saved and drafts off: Learn stays as it is")
        store.setShowDrafts(true)
        XCTAssertTrue(store.isVisible)
        XCTAssertTrue(defaults.bool(forKey: StoriesGate.showDraftsKey))
        store.setShowDrafts(false)
        XCTAssertFalse(store.isVisible)

        let launched = makeStore(fetcher: nil, arguments: ["-FSShowDrafts"])
        XCTAssertTrue(launched.isVisible)
        launched.setShowDrafts(false)
        XCTAssertTrue(launched.isVisible, "the launch argument keeps drafts on for the run")
    }

    // MARK: - Staleness

    func testStalenessMaths() {
        let day = StoriesStore.revalidateInterval
        XCTAssertEqual(day, 86_400)
        XCTAssertTrue(StoriesStore.isStale(lastChecked: nil, now: start))
        XCTAssertFalse(StoriesStore.isStale(lastChecked: start, now: start))
        XCTAssertFalse(StoriesStore.isStale(lastChecked: start, now: start.addingTimeInterval(day - 1)))
        XCTAssertTrue(StoriesStore.isStale(lastChecked: start, now: start.addingTimeInterval(day)))
        XCTAssertTrue(StoriesStore.isStale(lastChecked: start, now: start.addingTimeInterval(day * 3)))
        XCTAssertTrue(StoriesStore.isStale(lastChecked: start, now: start.addingTimeInterval(-60)), "the clock went back")
        XCTAssertFalse(StoriesStore.isStale(lastChecked: start, now: start.addingTimeInterval(120), interval: 300))
    }

    // MARK: - Store

    @MainActor
    func testFetchSavesAndRevalidatesAtMostOnceADay() async throws {
        let fetcher = StoriesFakeFetcher()
        let clock = StoriesTestClock(start)
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(), etag: "\"one\"", reviewed: false))
        let store = makeStore(fetcher: fetcher, arguments: ["-FSShowDrafts"], clock: clock)
        XCTAssertNil(store.document)

        await store.refreshIfDue()
        XCTAssertEqual(store.document?.storyCount, 2)
        XCTAssertEqual(store.phase, .idle)
        XCTAssertEqual(fetcher.getETags, [nil])
        XCTAssertEqual(fetcher.headCount, 0, "with drafts on the text is fetched directly")
        XCTAssertEqual(store.lastChecked, start)

        // Same day: no call.
        clock.now = start.addingTimeInterval(3600)
        await store.refreshIfDue()
        XCTAssertEqual(fetcher.getETags.count, 1)

        // Next day: one call with the ETag; 304 keeps the copy.
        clock.now = start.addingTimeInterval(StoriesStore.revalidateInterval + 1)
        fetcher.serveGet(StoriesResponse(status: 304, etag: "\"one\""))
        await store.refreshIfDue()
        XCTAssertEqual(fetcher.getETags, [nil, "\"one\""])
        XCTAssertEqual(store.document?.storyCount, 2)
        XCTAssertEqual(store.lastChecked, clock.now)

        // A forced refresh skips the daily limit and takes new content.
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(secondParagraph: "Paragraph changed"), etag: "\"two\"", reviewed: false))
        await store.refresh(force: true)
        XCTAssertEqual(fetcher.getETags.count, 3)
        XCTAssertEqual(store.document?.collection("prophets")?.items.first?.sections.first?.paragraphs.last?.text, "Paragraph changed")

        // A new store reads the saved copy with no network at all.
        let offline = makeStore(fetcher: nil, arguments: ["-FSShowDrafts"], clock: clock)
        XCTAssertEqual(offline.document, store.document)
        await offline.refreshIfDue()
        XCTAssertEqual(offline.phase, .idle)
    }

    @MainActor
    func testErrorsAndNotFoundKeepTheSavedCopy() async {
        let fetcher = StoriesFakeFetcher()
        let clock = StoriesTestClock(start)
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(), etag: "\"one\""))
        let store = makeStore(fetcher: fetcher, arguments: ["-FSShowDrafts"], clock: clock)
        await store.refresh(force: true)
        XCTAssertNotNil(store.document)

        fetcher.failGet(.transport)
        await store.refresh(force: true)
        XCTAssertNotNil(store.document)
        XCTAssertEqual(store.phase, .idle)

        fetcher.serveGet(StoriesResponse(status: 404))
        await store.refresh(force: true)
        XCTAssertNotNil(store.document)

        fetcher.serveGet(StoriesResponse(status: 200, body: Data("not json".utf8), etag: "\"bad\""))
        await store.refresh(force: true)
        XCTAssertEqual(store.document?.storyCount, 2, "a broken answer never replaces the copy")
    }

    @MainActor
    func testWithNothingSavedTheScreenGetsAMessage() async {
        let fetcher = StoriesFakeFetcher()
        let store = makeStore(fetcher: fetcher, arguments: ["-FSShowDrafts"])
        await store.refresh(force: true)
        XCTAssertEqual(store.phase, .failed(StoriesStore.offlineMessage))
        fetcher.serveGet(StoriesResponse(status: 404))
        await store.refresh(force: true)
        XCTAssertEqual(store.phase, .failed(StoriesStore.noContentMessage))

        let unconnected = makeStore(fetcher: nil, arguments: ["-FSShowDrafts"])
        XCTAssertFalse(unconnected.isConnected)
        await unconnected.refreshIfDue()
        XCTAssertEqual(unconnected.phase, .failed(StoriesStore.notConnectedMessage))
    }

    @MainActor
    func testDraftsOffNeverDownloadsUnreviewedText() async {
        let fetcher = StoriesFakeFetcher()
        fetcher.serveHead(StoriesResponse(status: 200, etag: "\"one\"", reviewed: false))
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(), etag: "\"one\"", reviewed: false))
        let store = makeStore(fetcher: fetcher)
        await store.refreshIfDue()
        XCTAssertEqual(fetcher.headCount, 1)
        XCTAssertEqual(fetcher.getETags.count, 0, "headers only")
        XCTAssertNil(store.document)
        XCTAssertFalse(store.isVisible)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(StoriesStore.fileName).path))
    }

    @MainActor
    func testDraftsOffDownloadsReviewedContentAndShowsIt() async {
        let fetcher = StoriesFakeFetcher()
        let clock = StoriesTestClock(start)
        fetcher.serveHead(StoriesResponse(status: 200, etag: "\"r1\"", reviewed: true))
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(reviewed: true), etag: "\"r1\"", reviewed: true))
        let store = makeStore(fetcher: fetcher, clock: clock)
        await store.refreshIfDue()
        XCTAssertEqual(fetcher.headCount, 1)
        XCTAssertEqual(fetcher.getETags, [nil])
        XCTAssertEqual(store.document?.reviewed, true)
        XCTAssertTrue(store.isVisible)

        // Next day, same ETag in the headers: no second download.
        clock.now = start.addingTimeInterval(StoriesStore.revalidateInterval * 2)
        await store.refreshIfDue()
        XCTAssertEqual(fetcher.headCount, 2)
        XCTAssertEqual(fetcher.getETags.count, 1)
    }

    @MainActor
    func testDraftsOffRefusesADraftThatClaimsReviewedOnlyInTheHeader() async {
        let fetcher = StoriesFakeFetcher()
        fetcher.serveHead(StoriesResponse(status: 200, etag: "\"x\"", reviewed: true))
        fetcher.serveGet(StoriesResponse(status: 200, body: Self.sampleData(reviewed: false), etag: "\"x\"", reviewed: false))
        let store = makeStore(fetcher: fetcher)
        await store.refreshIfDue()
        XCTAssertNil(store.document)
        XCTAssertFalse(store.isVisible)
    }

    // MARK: - Progress

    @MainActor
    func testReadingProgressAndMarkAsRead() {
        let store = makeStore(fetcher: nil)
        XCTAssertEqual(store.progress(collection: "prophets", story: "item-one", sectionCount: 4), StoryProgress(furthestSection: nil, isRead: false))

        store.noteReached(section: 1, sectionCount: 4, collection: "prophets", story: "item-one")
        store.noteReached(section: 0, sectionCount: 4, collection: "prophets", story: "item-one")
        var progress = store.progress(collection: "prophets", story: "item-one", sectionCount: 4)
        XCTAssertEqual(progress.furthestSection, 1, "never moves backwards")
        XCTAssertEqual(progress.fraction(sectionCount: 4), 0.5, accuracy: 0.0001)
        XCTAssertEqual(StoryReaderView.resumeSection(progress: progress, sectionCount: 4), 1)
        XCTAssertNil(StoryReaderView.resumeSection(progress: progress, sectionCount: 1), "past the end")

        store.setRead(true, collection: "prophets", story: "item-one")
        progress = store.progress(collection: "prophets", story: "item-one", sectionCount: 4)
        XCTAssertTrue(progress.isRead)
        XCTAssertEqual(progress.fraction(sectionCount: 4), 1)
        XCTAssertNil(StoryReaderView.resumeSection(progress: progress, sectionCount: 4))

        // Kept across launches, on this device only.
        let again = makeStore(fetcher: nil)
        XCTAssertTrue(again.progress(collection: "prophets", story: "item-one", sectionCount: 4).isRead)
        XCTAssertFalse(again.progress(collection: "howto", story: "item-one", sectionCount: 4).isRead, "keys include the collection")

        again.setRead(false, collection: "prophets", story: "item-one")
        XCTAssertEqual(again.progress(collection: "prophets", story: "item-one", sectionCount: 4), StoryProgress(furthestSection: nil, isRead: false))
        XCTAssertEqual(StoriesRules.storyKey(collection: "prophets", story: "item-one"), "prophets/item-one")
    }

    func testProgressFractionEdges() {
        XCTAssertEqual(StoryProgress(furthestSection: nil, isRead: false).fraction(sectionCount: 3), 0)
        XCTAssertEqual(StoryProgress(furthestSection: 0, isRead: false).fraction(sectionCount: 0), 0)
        XCTAssertEqual(StoryProgress(furthestSection: 9, isRead: false).fraction(sectionCount: 3), 1)
        XCTAssertNil(StoryReaderView.resumeSection(progress: StoryProgress(furthestSection: 0, isRead: false), sectionCount: 3))
    }

    func testRowStatusWords() {
        let none = StoryProgress(furthestSection: nil, isRead: false)
        XCTAssertEqual(StoryRowText.status(minutesText: nil, progress: none, sectionCount: 4), "Not started")
        XCTAssertEqual(StoryRowText.status(minutesText: "6 min read", progress: none, sectionCount: 4), "6 min read")
        XCTAssertEqual(
            StoryRowText.status(minutesText: "6 min read", progress: StoryProgress(furthestSection: 1, isRead: false), sectionCount: 4),
            "6 min read \u{00B7} 50% read"
        )
        XCTAssertEqual(StoryRowText.status(minutesText: nil, progress: StoryProgress(furthestSection: 3, isRead: true), sectionCount: 4), "Read")
    }

    // MARK: - Small helpers

    func testRouteAddressAndReviewedHeader() {
        XCTAssertEqual(
            RelayStoriesFetcher.url(base: URL(string: "https://relay.example/")!)?.absoluteString,
            "https://relay.example/app-content/v1/stories.json"
        )
        XCTAssertEqual(RelayStoriesFetcher.reviewedFlag("true"), true)
        XCTAssertEqual(RelayStoriesFetcher.reviewedFlag(" False "), false)
        XCTAssertNil(RelayStoriesFetcher.reviewedFlag(nil))
        XCTAssertNil(RelayStoriesFetcher.reviewedFlag("yes"))
    }

    func testChipRowsWrap() {
        let sizes = [CGSize(width: 100, height: 44), CGSize(width: 100, height: 44), CGSize(width: 100, height: 50)]
        let rows = StoriesFlowLayout.rows(sizes: sizes, width: 220, spacing: 8)
        XCTAssertEqual(rows.map(\.indices), [[0, 1], [2]])
        XCTAssertEqual(rows.map(\.width), [208, 100])
        XCTAssertEqual(rows.map(\.height), [44, 50])
        XCTAssertEqual(StoriesFlowLayout.rows(sizes: [CGSize(width: 500, height: 44)], width: 200, spacing: 8).map(\.width), [200])
        XCTAssertTrue(StoriesFlowLayout.rows(sizes: [], width: 200, spacing: 8).isEmpty)
    }
}
