import XCTest
import SwiftUI
@testable import FiveSkies

/// The step by step guide: the optional `figure` field, moving between steps, hands-free timing
/// with a clock moved by hand, and the remembered step.
/// Made-up placeholder strings only. No how-to text and no religious text.
final class GuideTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "GuideTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try super.tearDownWithError()
    }

    private static let json = """
    { "version": 1, "updated": "2026-12-03", "reviewed": false,
      "collections": [
        { "id": "howto", "title": "Collection", "items": [
          { "id": "guide-one", "title": "Guide one", "minutes": 4,
            "sections": [
              { "heading": "Heading one", "figure": "bow",
                "paragraphs": [ { "text": "Paragraph one", "refs": [ {"type":"quran","sura":1,"first":1} ] },
                                { "text": "Paragraph two" } ] },
              { "heading": "Heading two", "paragraphs": [ { "text": "Paragraph three" } ] },
              { "heading": "Heading three", "figure": "not-a-figure", "paragraphs": [ { "text": "Paragraph four" } ] },
              { "heading": "Heading four", "figure": "none", "paragraphs": [] },
              { "heading": "Heading five", "figure": 7, "paragraphs": [ { "text": "Paragraph five" } ] },
              { "figure": " Wash-Face ", "paragraphs": [ { "text": "Paragraph six" } ] }
            ] } ] },
        { "id": "prophets", "title": "Other", "items": [
          { "id": "item", "title": "Item", "sections": [ { "heading": "H", "paragraphs": [ { "text": "P" } ] } ] } ] }
      ] }
    """

    private func guide() throws -> Story {
        let document = try StoriesDocument.decode(Data(Self.json.utf8))
        return try XCTUnwrap(document.collection("howto")?.items.first)
    }

    // MARK: - The figure field

    func testFigureDecodesWhenPresentAndIsNilWhenMissing() throws {
        let story = try guide()
        XCTAssertEqual(story.sections.count, 6)
        XCTAssertEqual(story.sections[0].figure, "bow")
        XCTAssertEqual(story.sections[0].guideFigure, .bow)
        XCTAssertNil(story.sections[1].figure, "old content has no figure field")
        XCTAssertNil(story.sections[1].guideFigure)
        // The rest of the section is untouched by the new field.
        XCTAssertEqual(story.sections[0].heading, "Heading one")
        XCTAssertEqual(story.sections[0].paragraphs.map(\.text), ["Paragraph one", "Paragraph two"])
        XCTAssertEqual(story.sections[0].paragraphs[0].refs, [StoryRef.quran(sura: 1, first: 1)])
    }

    func testUnknownOddAndNoneFiguresMeanNoFigure() throws {
        let story = try guide()
        XCTAssertEqual(story.sections[2].figure, "not-a-figure")
        XCTAssertNil(story.sections[2].guideFigure, "an unknown id shows nothing")
        XCTAssertNil(story.sections[3].guideFigure, "none means none")
        XCTAssertNil(story.sections[4].figure, "a figure that is not a string still decodes")
        XCTAssertEqual(story.sections[4].paragraphs.map(\.text), ["Paragraph five"])
        XCTAssertEqual(story.sections[5].guideFigure, .washFace, "spaces and capitals are forgiven")
    }

    func testVersionStaysOneAndTheFieldSurvivesSaving() throws {
        XCTAssertEqual(StoriesDocument.supportedVersion, 1)
        let document = try StoriesDocument.decode(Data(Self.json.utf8))
        let again = try StoriesDocument.decode(JSONEncoder().encode(document))
        XCTAssertEqual(again, document)
        XCTAssertEqual(again.collection("howto")?.items.first?.sections.first?.figure, "bow")
        // The plain initialiser used by older code still works without a figure.
        XCTAssertNil(StorySection(heading: "Heading", paragraphs: []).figure)
    }

    func testFigureIDs() {
        XCTAssertEqual(GuideFigure.allIDs, [
            "stand", "raise-hands", "bow", "rise", "prostrate", "sit", "salam",
            "wash-hands", "rinse-mouth", "rinse-nose", "wash-face", "wash-arms",
            "wipe-head", "wipe-ears", "wash-feet", "intention", "none",
        ])
        XCTAssertNil(GuideFigure(id: nil))
        XCTAssertNil(GuideFigure(id: ""))
        XCTAssertNil(GuideFigure(id: "none"))
        XCTAssertEqual(GuideFigure(id: "raise-hands"), .raiseHands)
        XCTAssertEqual(GuideFigure.bow.accessibilityLabel, "Figure: bowing")
        for figure in GuideFigure.allCases {
            XCTAssertTrue(figure.accessibilityLabel.hasPrefix("Figure: "))
            XCTAssertFalse(figure.spokenName.isEmpty)
        }
    }

    func testEveryFigureHasLineWorkInsideItsSquare() {
        let square = CGRect(x: -1, y: -1, width: GuideFigureArt.side + 2, height: GuideFigureArt.side + 2)
        for figure in GuideFigure.allCases {
            let line = GuideFigureArt.path(figure, layer: .line)
            XCTAssertFalse(line.isEmpty, "\(figure.rawValue) draws something")
            for layer in [GuideFigureArt.Layer.line, .bold, .ground] {
                let path = GuideFigureArt.path(figure, layer: layer)
                if !path.isEmpty {
                    XCTAssertTrue(square.contains(path.boundingRect), "\(figure.rawValue) stays inside the square")
                }
            }
            let scaled = GuideFigureShape(figure: figure, layer: .line).path(in: CGRect(x: 0, y: 0, width: 300, height: 200))
            XCTAssertTrue(CGRect(x: 48, y: -2, width: 204, height: 204).contains(scaled.boundingRect), "centred in a wide space")
        }
    }

    // MARK: - Which items are guides

    func testOnlyHowToItemsWithSectionsAreGuides() throws {
        let story = try guide()
        XCTAssertTrue(GuidePresentation.isGuide(collectionID: "howto", story: story))
        XCTAssertFalse(GuidePresentation.isGuide(collectionID: "prophets", story: story))
        let empty = Story(id: "x", title: "X", subtitle: nil, minutes: nil, sections: [])
        XCTAssertFalse(GuidePresentation.isGuide(collectionID: "howto", story: empty))
        XCTAssertEqual(GuidePresentation.cardText(index: 4, count: 14), "5 of 14")
        XCTAssertEqual(GuidePresentation.spokenCardText(index: 4, count: 14), "Card 5 of 14")
    }

    // MARK: - Moving between steps

    func testStepNavigation() {
        var flow = GuideFlow(stepCount: 3)
        XCTAssertEqual(flow.index, 0)
        XCTAssertTrue(flow.isFirst)
        XCTAssertFalse(flow.isComplete)
        XCTAssertEqual(flow.previous(), [], "cannot go before the first step")
        XCTAssertEqual(flow.index, 0)

        XCTAssertEqual(flow.next(), [.remember(step: 1), .stopSpeaking])
        XCTAssertEqual(flow.index, 1)
        XCTAssertFalse(flow.isFirst)
        XCTAssertFalse(flow.isLastStep)

        XCTAssertEqual(flow.go(to: 1), [], "staying put does nothing")
        XCTAssertEqual(flow.next(), [.remember(step: 2), .stopSpeaking])
        XCTAssertTrue(flow.isLastStep)

        // Past the last step is the completion card: marked as read.
        XCTAssertEqual(flow.next(), [.stopSpeaking, .completed])
        XCTAssertTrue(flow.isComplete)
        XCTAssertEqual(flow.index, 3)
        XCTAssertEqual(flow.next(), [], "nothing after the completion card")
        XCTAssertEqual(flow.go(to: 99), [])

        XCTAssertEqual(flow.previous(), [.remember(step: 2), .stopSpeaking], "swiping back from the end")
        XCTAssertEqual(flow.go(to: 99), [.stopSpeaking, .completed], "targets are clamped")
        XCTAssertEqual(flow.restart(), [.remember(step: 0), .stopSpeaking])
        XCTAssertEqual(flow.index, 0)
        XCTAssertFalse(flow.isHandsFreeRunning)
    }

    func testStartingStepIsClamped() {
        XCTAssertEqual(GuideFlow(stepCount: 4, startAt: 2).index, 2)
        XCTAssertEqual(GuideFlow(stepCount: 4, startAt: 9).index, 3)
        XCTAssertEqual(GuideFlow(stepCount: 4, startAt: -3).index, 0)
        XCTAssertTrue(GuideFlow(stepCount: 0).isComplete)
    }

    // MARK: - Hands-free, with a clock moved by hand

    func testListenWithoutHandsFreeReadsOneStepAndWaitsForTheReader() {
        var flow = GuideFlow(stepCount: 3)
        flow.speechStarted(handsFree: false)
        XCTAssertFalse(flow.isHandsFreeRunning)
        flow.speechEnded(finished: true, now: start, pause: 5)
        XCTAssertEqual(flow.phase, .idle)
        XCTAssertNil(flow.remainingWait(now: start))
        XCTAssertEqual(flow.tick(now: start.addingTimeInterval(60)), [], "no timer moves the guide")
        XCTAssertEqual(flow.index, 0)
    }

    func testHandsFreeSpeaksWaitsThenGoesOn() {
        var clock = start
        var flow = GuideFlow(stepCount: 3)
        flow.speechStarted(handsFree: true)
        XCTAssertEqual(flow.phase, .speaking)
        XCTAssertTrue(flow.isHandsFreeRunning)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(100)), [], "no moving on while the step is read")

        let waitBefore = flow.waitID
        clock = clock.addingTimeInterval(12)
        flow.speechEnded(finished: true, now: clock, pause: 5)
        XCTAssertEqual(flow.phase, .waiting(until: clock.addingTimeInterval(5)))
        XCTAssertNotEqual(flow.waitID, waitBefore, "the screen starts its timer")
        XCTAssertEqual(flow.remainingWait(now: clock) ?? -1, 5, accuracy: 0.0001)
        XCTAssertEqual(flow.remainingWait(now: clock.addingTimeInterval(2)) ?? -1, 3, accuracy: 0.0001)

        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(4.9)), [], "too early")
        XCTAssertEqual(flow.index, 0)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(5)), [.remember(step: 1), .speak(step: 1)])
        XCTAssertEqual(flow.index, 1)
        XCTAssertEqual(flow.phase, .speaking)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(50)), [], "one move per wait")

        // The same again on the next step, with a longer pause.
        clock = clock.addingTimeInterval(30)
        flow.speechEnded(finished: true, now: clock, pause: 20)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(19)), [])
        XCTAssertEqual(flow.remainingWait(now: clock.addingTimeInterval(25)) ?? -1, 0, accuracy: 0.0001, "never negative")
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(20)), [.remember(step: 2), .speak(step: 2)])
        XCTAssertTrue(flow.isLastStep)

        // After the last step the wait ends on the completion card and hands-free is over.
        clock = clock.addingTimeInterval(30)
        flow.speechEnded(finished: true, now: clock, pause: 3)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(3)), [.completed])
        XCTAssertTrue(flow.isComplete)
        XCTAssertFalse(flow.isHandsFreeRunning)
        XCTAssertEqual(flow.tick(now: clock.addingTimeInterval(99)), [])
    }

    func testStoppingPartWayEndsHandsFree() {
        var flow = GuideFlow(stepCount: 3)
        flow.speechStarted(handsFree: true)
        flow.speechEnded(finished: false, now: start, pause: 5)
        XCTAssertEqual(flow.phase, .idle)
        XCTAssertEqual(flow.tick(now: start.addingTimeInterval(60)), [])

        // The Stop button during the wait calls the timer off and silences the voice.
        flow.speechStarted(handsFree: true)
        flow.speechEnded(finished: true, now: start, pause: 5)
        let waiting = flow.waitID
        XCTAssertEqual(flow.stopHandsFree(), [.stopSpeaking])
        XCTAssertNotEqual(flow.waitID, waiting)
        XCTAssertEqual(flow.tick(now: start.addingTimeInterval(60)), [])
        XCTAssertEqual(flow.index, 0)

        // Turning the switch off while a step is read lets the voice finish, then nothing moves.
        flow.speechStarted(handsFree: true)
        flow.handsFreeTurnedOff()
        flow.speechEnded(finished: true, now: start, pause: 5)
        XCTAssertEqual(flow.phase, .idle)
    }

    func testMovingByHandDuringHandsFreeReadsTheNewStep() {
        var flow = GuideFlow(stepCount: 4)
        flow.speechStarted(handsFree: true)
        XCTAssertEqual(flow.next(), [.remember(step: 1), .speak(step: 1)])
        XCTAssertEqual(flow.phase, .speaking)

        // During the wait: the wait is called off and the chosen step is read.
        flow.speechEnded(finished: true, now: start, pause: 8)
        let waiting = flow.waitID
        XCTAssertEqual(flow.previous(), [.remember(step: 0), .speak(step: 0)])
        XCTAssertNotEqual(flow.waitID, waiting)
        XCTAssertEqual(flow.tick(now: start.addingTimeInterval(8)), [], "the old wait no longer counts")
        XCTAssertEqual(flow.index, 0)

        // Jumping to the end by hand ends hands-free.
        XCTAssertEqual(flow.go(to: 4), [.stopSpeaking, .completed])
        XCTAssertFalse(flow.isHandsFreeRunning)
        // "Start again" does not start reading by itself.
        XCTAssertEqual(flow.restart(), [.remember(step: 0), .stopSpeaking])
    }

    func testAStepWithNothingToReadIsWaitedOnAndNoVoiceEndsHandsFree() {
        var flow = GuideFlow(stepCount: 3)
        flow.speechStarted(handsFree: true)
        flow.speechCouldNotStart(hasText: false, now: start, pause: 5)
        XCTAssertEqual(flow.phase, .waiting(until: start.addingTimeInterval(5)))
        XCTAssertEqual(flow.tick(now: start.addingTimeInterval(5)), [.remember(step: 1), .speak(step: 1)])

        flow.speechCouldNotStart(hasText: true, now: start, pause: 5)
        XCTAssertEqual(flow.phase, .idle, "text but no voice: stop and leave the step on screen")
        XCTAssertEqual(flow.index, 1)
    }

    func testPauseChoices() {
        XCTAssertEqual(GuideHandsFreeSettings.pause(GuideHandsFreeSettings.defaultPause), 5)
        XCTAssertEqual(GuideHandsFreeSettings.pause(12), 12)
        XCTAssertEqual(GuideHandsFreeSettings.pause(0), 5)
        XCTAssertEqual(GuideHandsFreeSettings.pause(7), 5)
        XCTAssertTrue(GuideHandsFreeSettings.pauseChoices.contains(GuideHandsFreeSettings.defaultPause))
        XCTAssertEqual(GuideHandsFreeSettings.pauseLabel(8), "8 seconds")
    }

    // MARK: - The remembered step

    func testLastStepIsRememberedPerGuide() {
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 0)
        GuideMemory.remember(step: 3, stepCount: 5, guide: "howto/a", defaults: defaults)
        GuideMemory.remember(step: 1, stepCount: 5, guide: "howto/b", defaults: defaults)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 3)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/b", stepCount: 5, defaults: defaults), 1)

        // Going back is remembered too: it is the last step, not the furthest.
        GuideMemory.remember(step: 2, stepCount: 5, guide: "howto/a", defaults: defaults)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 2)

        // A guide that became shorter or longer opens at its start.
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 2, defaults: defaults), 0)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 14, defaults: defaults), 0)
        // A place that is not a card of the guide is never saved.
        GuideMemory.remember(step: -1, stepCount: 5, guide: "howto/a", defaults: defaults)
        GuideMemory.remember(step: 5, stepCount: 5, guide: "howto/a", defaults: defaults)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 2)

        GuideMemory.clear(guide: "howto/a", defaults: defaults)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 0)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/b", stepCount: 5, defaults: defaults), 1)
    }

    /// Before the card count was kept, a place was a bare number. It may belong to an older shape
    /// of the guide, so it is not used, and it does not get in the way of new places.
    func testABareNumberFromBeforeOpensAtTheStart() {
        defaults.set(["howto/a": 3, "howto/b": 1], forKey: GuideMemory.key)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 0)
        GuideMemory.remember(step: 2, stepCount: 5, guide: "howto/a", defaults: defaults)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/a", stepCount: 5, defaults: defaults), 2)
        XCTAssertEqual(GuideMemory.lastStep(guide: "howto/b", stepCount: 5, defaults: defaults), 0)
    }

    // MARK: - What the voice reads for a step

    func testStepSegmentsAreTheHeadingThenTheParagraphsOfThatStepOnly() throws {
        let story = try guide()
        let first = GuideNarration.stepSegments(story, step: 0)
        XCTAssertEqual(first.map(\.text), ["Heading one", "Paragraph one", "Paragraph two"])
        XCTAssertEqual(first.map(\.kind), [.heading, .paragraph, .paragraph])
        XCTAssertEqual(first.map(\.id), [
            NarrationText.storyHeadingID(section: 0),
            NarrationText.storyParagraphID(section: 0, paragraph: 0),
            NarrationText.storyParagraphID(section: 0, paragraph: 1),
        ])
        // The ids are the ones the long reading view uses for the same text.
        let whole = NarrationText.storySegments(story).map(\.id)
        XCTAssertTrue(first.allSatisfy { whole.contains($0.id) })

        XCTAssertEqual(GuideNarration.stepSegments(story, step: 3).map(\.text), ["Heading four"])
        XCTAssertEqual(GuideNarration.stepSegments(story, step: 5).map(\.text), ["Paragraph six"], "no heading")
        XCTAssertEqual(GuideNarration.stepSegments(story, step: 6), [], "the completion card has nothing to read")
        XCTAssertEqual(GuideNarration.stepSegments(story, step: -1), [])
    }

    // MARK: - Progress ornaments

    func testProgressOrnaments() {
        XCTAssertTrue(GuideOrnaments.usesMarks(count: 1))
        XCTAssertTrue(GuideOrnaments.usesMarks(count: GuideOrnaments.maxMarks))
        XCTAssertFalse(GuideOrnaments.usesMarks(count: GuideOrnaments.maxMarks + 1))
        XCTAssertFalse(GuideOrnaments.usesMarks(count: 0))
        XCTAssertEqual(GuideOrnaments.fraction(index: 0, count: 4), 0.25, accuracy: 0.0001)
        XCTAssertEqual(GuideOrnaments.fraction(index: 4, count: 4), 1, accuracy: 0.0001)
        XCTAssertEqual(GuideOrnaments.fraction(index: 0, count: 0), 0, accuracy: 0.0001)
    }
}
