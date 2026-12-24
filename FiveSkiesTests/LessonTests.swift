import XCTest
@testable import FiveSkies

/// The Learn path and the filmed lessons: the content and its gate, counting, the lamps, the layout
/// of the climb, and the bundled pictures. Neutral made-up words only.
final class LessonTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "LessonTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: - Content

    private static let lessonsJSON = """
    {"version":1,"updated":"2026-01-02","reviewed":false,"teacherNote":"A closing note.",
     "words":[{"id":"one","arabic":"Word one","transliteration":"Sound one","translation":"Meaning one","source":"Source one"},
              {"id":"two","arabic":"Word two","transliteration":"Sound two","translation":"Meaning two","times":3,"source":"Source two"}],
     "lessons":[{"id":"wudu","order":{"ask":"Put them in order","stills":[1,4,5]},
       "match":[{"still":1,"right":"one","wrong":["two","unknown"]}],
       "endTitle":"The end","endLine":"A closing line.",
       "steps":[{"title":"First step","subtitle":"A subtitle","still":0,"points":["Do this."],"words":["one","two","unknown"],"sources":"A source"},
                {"title":"Second step","subtitle":"A subtitle","still":1,"clip":"c01","points":[],"wash":3,"tapLabel":"Tap here",
                 "quran":{"sura":112,"first":1,"last":4},"scholars":"A note.","women":"Another note.","goodToKnow":["Know this."],"sources":"A source"}]}]}
    """

    private func document(lessons: String) throws -> StoriesDocument {
        try StoriesDocument.decode(Data(#"{"version":1,"collections":[],"lessons":\#(lessons)}"#.utf8))
    }

    func testLessonsComeWithTheStoriesDocument() throws {
        let content = try XCTUnwrap(try document(lessons: Self.lessonsJSON).lessons)
        XCTAssertFalse(content.reviewed)
        let lesson = try XCTUnwrap(content.lesson("wudu"))
        XCTAssertNil(content.lesson("prayer"))
        XCTAssertEqual(lesson.steps.map(\.title), ["First step", "Second step"])
        XCTAssertNil(lesson.steps[0].clip)
        XCTAssertEqual(lesson.steps[1].washCount, 3)
        XCTAssertEqual(content.lines(of: lesson.steps[0]).map(\.times), [1, 3], "A word the content does not have is left out")
        XCTAssertEqual(
            content.lines(of: lesson.steps[1]), (1...4).map { LessonLine.ayah(AyahRef(sura: 112, aya: $0)) },
            "The Quran is only ever a reference")
        XCTAssertTrue(content.rounds(of: lesson).isEmpty, "A round with a missing word is not played")
    }

    func testTheStoriesOpenWithoutOrWithDamagedLessons() throws {
        XCTAssertNil(try StoriesDocument.decode(Data(#"{"version":1,"collections":[]}"#.utf8)).lessons)
        XCTAssertNil(try document(lessons: #""not lessons""#).lessons)
        XCTAssertNil(try document(lessons: #"{"version":2,"lessons":[]}"#).lessons, "Lessons from a later app are not guessed at")
        XCTAssertNil(try document(lessons: #"{"version":1,"lessons":[{"id":"wudu"}]}"#).lessons)
    }

    func testTheDocumentSurvivesBeingSavedWithItsLessons() throws {
        let first = try document(lessons: Self.lessonsJSON)
        XCTAssertEqual(try StoriesDocument.decode(JSONEncoder().encode(first)), first)
    }

    func testAPassageHasToBePossible() {
        func passage(_ sura: Int, _ first: Int, _ last: Int) -> AyahRange? {
            LessonStep(
                title: "", subtitle: "", still: 0, clip: nil, points: [], quran: LessonPassage(sura: sura, first: first, last: last),
                words: nil, wash: nil, tapLabel: nil, goodToKnow: nil, scholars: nil, women: nil, sources: "").passage
        }
        XCTAssertEqual(passage(1, 1, 7), AyahRange(sura: 1, first: 1, last: 7))
        XCTAssertNil(passage(0, 1, 2))
        XCTAssertNil(passage(115, 1, 2))
        XCTAssertNil(passage(2, 0, 2))
        XCTAssertNil(passage(2, 5, 4))
    }

    // MARK: - The gate

    func testDraftLessonsAreHiddenLikeDraftStories() throws {
        let draft = try document(lessons: Self.lessonsJSON).lessons
        XCTAssertEqual(LessonAvailability.of("wudu", content: draft, showDrafts: false, relayReviewed: false), .hidden)
        guard case .ready = LessonAvailability.of("wudu", content: draft, showDrafts: true, relayReviewed: false) else {
            return XCTFail("The owner's switch shows drafts")
        }
        let reviewed = try document(lessons: Self.lessonsJSON.replacingOccurrences(of: #""reviewed":false"#, with: #""reviewed":true"#)).lessons
        guard case .ready = LessonAvailability.of("wudu", content: reviewed, showDrafts: false, relayReviewed: true) else {
            return XCTFail("Reviewed lessons are for everyone")
        }
    }

    func testALampWithoutWordsSaysSoUnlessItIsAKnownDraft() {
        XCTAssertEqual(LessonAvailability.of("wudu", content: nil, showDrafts: false, relayReviewed: nil), .missing)
        XCTAssertEqual(LessonAvailability.of("wudu", content: nil, showDrafts: false, relayReviewed: true), .missing)
        XCTAssertEqual(LessonAvailability.of("wudu", content: nil, showDrafts: true, relayReviewed: false), .missing)
        XCTAssertEqual(LessonAvailability.of("wudu", content: nil, showDrafts: false, relayReviewed: false), .hidden)
    }

    @MainActor
    func testTheStoreRemembersThatTheRelayOnlyHasADraft() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fetcher = StoriesFakeFetcher()
        fetcher.serveHead(StoriesResponse(status: 200, etag: "\"a\"", reviewed: false))
        let store = StoriesStore(fetcher: fetcher, directory: folder, defaults: defaults, arguments: [])
        XCTAssertNil(store.relayReviewed)
        await store.refresh(force: true)
        XCTAssertEqual(store.relayReviewed, false)
        XCTAssertNil(store.document, "Draft text is not downloaded")
        fetcher.serveHead(StoriesResponse(status: 404))
        await store.refresh(force: true)
        XCTAssertEqual(store.relayReviewed, false, "No answer about the text changes nothing")
        let later = StoriesStore(fetcher: nil, directory: folder, defaults: defaults, arguments: [])
        XCTAssertEqual(later.relayReviewed, false)
    }

    // MARK: - Counting

    func testCountingWhatWasSaidAndWashed() {
        var run = LessonRun(lines: [[1, 3], [], []], washes: [0, 2, 0])
        XCTAssertFalse(run.isReady(0))
        XCTAssertTrue(run.say(line: 0, step: 0))
        XCTAssertFalse(run.say(line: 0, step: 0), "Said once is enough")
        XCTAssertTrue(run.say(line: 1, step: 0))
        XCTAssertFalse(run.isComplete(0))
        XCTAssertTrue(run.say(line: 1, step: 0))
        XCTAssertTrue(run.say(line: 1, step: 0))
        XCTAssertTrue(run.isComplete(0))
        XCTAssertFalse(run.say(line: 2, step: 0))
        XCTAssertFalse(run.say(line: 0, step: 9))

        XCTAssertTrue(run.wash(step: 1))
        XCTAssertEqual(run.done(1), 1)
        XCTAssertTrue(run.wash(step: 1))
        XCTAssertFalse(run.wash(step: 1))
        XCTAssertFalse(run.wash(step: 0))

        XCTAssertTrue(run.isReady(2), "A step that asks for nothing holds nobody up")
        XCTAssertFalse(run.isComplete(2))
    }

    func testTheProgressLineGrowsAndLeavesRoomForTheGames() {
        var run = LessonRun(lines: [[], [2]], washes: [0, 0])
        XCTAssertEqual(run.fraction(at: 0), 0)
        XCTAssertEqual(run.fraction(at: 1), 1 / 2.6, accuracy: 0.0001)
        _ = run.say(line: 0, step: 1)
        XCTAssertEqual(run.fraction(at: 1), 1.5 / 2.6, accuracy: 0.0001)
        _ = run.say(line: 0, step: 1)
        XCTAssertLessThan(run.fraction(at: 1), 1)
    }

    // MARK: - Games

    func testTheOrderGameIsMixedAndKeepsEveryPicture() {
        let order = LessonOrder(ask: "Put them in order", stills: [2, 3, 6, 7])
        let mixed = order.mixed
        XCTAssertNotEqual(mixed.map(\.still), order.stills)
        XCTAssertEqual(mixed.sorted { $0.place < $1.place }.map(\.still), order.stills)
        XCTAssertEqual(mixed.map(\.still), order.mixed.map(\.still), "The same every time")
    }

    func testTheRightAnswerMovesAround() throws {
        let content = LessonSample.content
        let match = LessonMatch(still: 1, right: "two", wrong: ["one", "three"])
        let first = try XCTUnwrap(LessonRound(match: match, index: 0, words: content))
        let second = try XCTUnwrap(LessonRound(match: match, index: 1, words: content))
        XCTAssertEqual(first.choices.map(\.id), ["one", "two", "three"])
        XCTAssertEqual(second.choices.map(\.id), ["three", "one", "two"])
        XCTAssertEqual(first.right.id, "two")
    }

    // MARK: - Pictures

    func testEveryPictureAndClipOfTheSampleIsBundled() {
        for lesson in LessonSample.content.lessons {
            for person in LessonPerson.allCases {
                let media = LessonMedia(lesson: lesson.id, person: person)
                for step in lesson.steps {
                    XCTAssertNotNil(Bundle.main.url(forResource: media.still(step.still), withExtension: "jpg"), media.still(step.still))
                    XCTAssertNotNil(Bundle.main.url(forResource: media.closeUp(step.still), withExtension: "jpg"))
                    if let clip = step.clip {
                        XCTAssertNotNil(Bundle.main.url(forResource: media.clip(clip), withExtension: "mp4"), clip)
                    }
                }
            }
        }
    }

    func testTheViewFollowsThePersonDown() {
        let prayer = LessonMedia(lesson: "prayer", person: .female)
        XCTAssertEqual(prayer.still(3), "prayer-female-h03")
        XCTAssertEqual(prayer.closeUp(10), "prayer-female-n10")
        XCTAssertLessThan(prayer.focus(2), prayer.focus(3))
        XCTAssertLessThan(prayer.focus(3), prayer.focus(6))
        XCTAssertEqual(prayer.focus(4), prayer.focus(2), "Standing again, the view is up again")
        let wudu = LessonMedia(lesson: "wudu", person: .male)
        XCTAssertLessThan(wudu.focus(7), wudu.focus(8))
    }

    // MARK: - The path

    @MainActor
    func testALampStaysLit() {
        let store = LessonProgressStore(defaults: defaults)
        XCTAssertTrue(store.done.isEmpty)
        store.markDone(.letters)
        store.markDone(.letters)
        XCTAssertTrue(store.isDone(.letters))
        XCTAssertEqual(LessonProgressStore(defaults: defaults).done, ["letters"])
        XCTAssertEqual(defaults.stringArray(forKey: LessonProgressStore.storageKey), ["letters"])
    }

    func testTheGoldLineReachesTheNextLamp() {
        func state(_ done: Set<String>) -> LessonPathState { LessonPathState(lessons: LessonKind.path, done: done) }
        XCTAssertEqual(LessonKind.path, [.wudu, .letters, .prayer, .ayah])
        XCTAssertEqual(state([]).next, .wudu)
        XCTAssertEqual(state([]).goldStretches, 1)
        XCTAssertEqual(state(["wudu"]).next, .letters)
        XCTAssertEqual(state(["wudu"]).goldStretches, 2)
        XCTAssertEqual(state(["letters"]).goldStretches, 1, "A lamp lit out of turn does not carry the line past a dark one")
        XCTAssertEqual(state(["letters", "wudu"]).next, .prayer)
        let all = state(Set(LessonKind.path.map(\.rawValue)))
        XCTAssertNil(all.next)
        XCTAssertEqual(all.goldStretches, LessonKind.path.count + 1)
    }

    func testTheClimbGrowsWithItsLessonsAndItsText() {
        func layout(_ count: Int, _ row: Double = 158) -> LearnPathLayout {
            LearnPathLayout(width: 393, count: count, rowHeight: row, topInset: 59)
        }
        let four = layout(4)
        XCTAssertGreaterThan(four.lamp(0).y, four.lamp(3).y, "The first lesson is the lowest")
        XCTAssertLessThan(four.lamp(0).x, 393 / 2)
        XCTAssertGreaterThan(four.lamp(1).x, 393 / 2)
        XCTAssertEqual(four.points.count, 6)
        XCTAssertGreaterThan(layout(6).groundY, four.groundY)
        XCTAssertGreaterThan(layout(4, 340).groundY, four.groundY)
        for path in [four, layout(6), layout(4, 340), layout(2)] {
            XCTAssertGreaterThanOrEqual(path.lamp(path.count - 1).y - path.rowHeight / 2, 209, "Room for the title and the moon")
        }
    }

    /// White body text on the evening sky, from the highest label down (`WorldShot.learn`).
    func testLabelsStandWhereTheSkyIsDarkEnough() {
        let stage = WorldStage(width: 393, height: 852, topInset: 59, bottomInset: 83, phase: .maghrib, isDayGround: false)
        let layout = LearnPathLayout(width: 393, count: 4, rowHeight: 158, topInset: 59)
        let shot = WorldShot.learn(stage, groundTop: layout.topInset + layout.groundY)
        let base = WorldNumbers.bandTop(0) + 3
        func color(_ slot: Int) -> UInt32 {
            (0..<3).reduce(UInt32(0)) { $0 << 8 | UInt32((shot.numbers[slot + $1] * 255).rounded()) }
        }
        let depth = (layout.topInset + layout.lamp(3).y) / Double(shot.numbers[WorldNumbers.bandHeight(0)])
        let top = color(base), middle = color(base + 3), bottom = color(base + 6)
        let sky = depth < 0.5
            ? FSContrast.blend(middle, over: top, opacity: depth * 2)
            : FSContrast.blend(bottom, over: middle, opacity: depth * 2 - 1)
        XCTAssertGreaterThanOrEqual(FSContrast.ratio(0xFFFFFF, sky), FSContrast.minimumForText)
    }

    // MARK: - The ground

    func testEverythingOnLearnIsReachableOnce() {
        let places = LearnLayout.shelf(showsStories: true) + LearnLayout.rows(newToIslam: false, dueCount: 0, showsDrafts: true)
        XCTAssertEqual(Set(places).count, places.count)
        XCTAssertEqual(Set(places), [
            .review, .path, .memorize, .duas, .prophets, .stories, .hadith, .adhkar, .words, .plan, .pronounce, .drafts
        ])
        XCTAssertFalse(LearnLayout.shelf(showsStories: false).contains(.stories))
        XCTAssertFalse(LearnLayout.rows(newToIslam: false, dueCount: 0, showsDrafts: false).contains(.drafts))
    }

    func testSomeoneNewAlwaysStartsOnThePath() {
        XCTAssertEqual(LearnLayout.primary(newToIslam: true, dueCount: 0), .path)
        XCTAssertEqual(LearnLayout.primary(newToIslam: true, dueCount: 5), .path)
        XCTAssertEqual(LearnLayout.rows(newToIslam: true, dueCount: 5, showsDrafts: false).prefix(2), [.path, .review])
    }

    func testReviewLeadsOnlyWhileAyahsAreDue() {
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: 0), .path)
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: 1), .review)
        XCTAssertEqual(LearnLayout.primary(newToIslam: false, dueCount: -1), .path)
        XCTAssertEqual(LearnLayout.rows(newToIslam: false, dueCount: 1, showsDrafts: false).prefix(2), [.review, .path])
    }

    func testTheTwoDuaCaptionsDiffer() {
        XCTAssertNotEqual(LearnLayout.quranDuasCaption, LearnLayout.adhkarCaption)
        XCTAssertTrue(LearnLayout.quranDuasCaption.contains("Quran"))
        XCTAssertTrue(LearnLayout.adhkarCaption.contains("sunnah.com"))
    }

    // MARK: - The lantern

    func testTheLessonStandsInTheOpeningOfTheLantern() {
        let stage = WorldStage(width: 393, height: 852, topInset: 59, bottomInset: 34, phase: .isha, isDayGround: false)
        for isFilmed in [true, false] {
            let frame = LessonFrame(isFilmed: isFilmed)
            let hole = frame.hole(in: stage)
            XCTAssertEqual(hole.midX, 393 / 2)
            XCTAssertEqual(hole.midX - hole.halfWidth, Double(frame.side), accuracy: 0.001)
            XCTAssertEqual(hole.midY - hole.halfHeight, 59 + Double(LessonFrame.barHeight + frame.gap), accuracy: 0.001)
            XCTAssertEqual(hole.midY + hole.halfHeight, 852 - Double(frame.bottom(inset: 34)), accuracy: 0.001)
        }
    }
}
