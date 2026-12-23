import Foundation

/// Which items open as a step by step guide, and the stored choice between the two views.
enum GuidePresentation {
    /// True when the reader chose the long reading view for guides. Default false: steps.
    static let longFormKey = "guide.longForm"

    /// Only items of the "howto" collection with at least one section open as a guide.
    static func isGuide(collectionID: String, story: Story) -> Bool {
        collectionID == StoryCollectionKind.howto.rawValue && !story.sections.isEmpty
    }

    /// The small label on a card. No word in front: the text itself numbers its steps,
    /// and a card is not always the step with the same number.
    static func cardText(index: Int, count: Int) -> String {
        "\(index + 1) of \(count)"
    }

    /// The same, as VoiceOver says it.
    static func spokenCardText(index: Int, count: Int) -> String {
        "Card \(cardText(index: index, count: count))"
    }
}

/// The hands-free switch and the pause between steps.
enum GuideHandsFreeSettings {
    static let enabledKey = "guide.handsFree"
    static let pauseKey = "guide.handsFreePause"
    /// Seconds to wait after a step has been read before going on.
    static let pauseChoices = [3, 5, 8, 12, 20]
    static let defaultPause = 5

    /// A stored value that is not one of the choices falls back to the default.
    static func pause(_ stored: Int) -> Int {
        pauseChoices.contains(stored) ? stored : defaultPause
    }

    static func pauseLabel(_ seconds: Int) -> String {
        "\(seconds) seconds"
    }
}

/// Remembers the card a guide was left on, with the number of cards the guide had then.
/// Two numbers per guide, read from UserDefaults each time, so nothing here goes stale after a restore.
enum GuideMemory {
    static let key = "guide.lastStep"
    static let stepField = "step"
    static let countField = "count"

    /// The card to reopen on: the stored one when the guide still has as many cards as it had then,
    /// otherwise the first. A place saved before the count was kept is not trusted either.
    static func lastStep(guide: String, stepCount: Int, defaults: UserDefaults = .standard) -> Int {
        guard let place = stored(defaults)[guide],
              place[countField] == stepCount,
              let step = place[stepField], step >= 0, step < stepCount
        else { return 0 }
        return step
    }

    static func remember(step: Int, stepCount: Int, guide: String, defaults: UserDefaults = .standard) {
        guard step >= 0, step < stepCount else { return }
        var all = stored(defaults)
        let place = [stepField: step, countField: stepCount]
        guard all[guide] != place else { return }
        all[guide] = place
        defaults.set(all, forKey: key)
    }

    /// The saved places. Bare numbers from before the count was kept are left out.
    private static func stored(_ defaults: UserDefaults) -> [String: [String: Int]] {
        (defaults.dictionary(forKey: key) ?? [:]).compactMapValues { $0 as? [String: Int] }
    }

    /// Forgets the step, so the guide opens at its start next time.
    static func clear(guide: String, defaults: UserDefaults = .standard) {
        var all = stored(defaults)
        guard all.removeValue(forKey: guide) != nil else { return }
        defaults.set(all, forKey: key)
    }
}

/// What the voice reads for one step: its heading, then its paragraphs. References are not read.
/// The ids match the ones the long reading view uses, so the same highlight follows the voice.
enum GuideNarration {
    static func stepSegments(_ story: Story, step: Int) -> [NarrationSegment] {
        guard story.sections.indices.contains(step) else { return [] }
        let section = story.sections[step]
        var result: [NarrationSegment] = []
        if let heading = section.heading, NarrationText.isSpeakable(heading) {
            result.append(NarrationSegment(
                id: NarrationText.storyHeadingID(section: step),
                text: NarrationText.speechString(heading),
                kind: .heading
            ))
        }
        for (paragraphIndex, paragraph) in section.paragraphs.enumerated() where NarrationText.isSpeakable(paragraph.text) {
            result.append(NarrationSegment(
                id: NarrationText.storyParagraphID(section: step, paragraph: paragraphIndex),
                text: NarrationText.speechString(paragraph.text),
                kind: .paragraph
            ))
        }
        return result
    }
}

/// The row of small ornaments above the step card.
enum GuideOrnaments {
    /// One ornament per step up to this many steps; a plain bar beyond it.
    static let maxMarks = 16

    static func usesMarks(count: Int) -> Bool {
        count > 0 && count <= maxMarks
    }

    /// 0 to 1: how far through the guide `index` is. The completion card (index == count) is 1.
    static func fraction(index: Int, count: Int) -> Double {
        guard count > 0 else { return 0 }
        return min(1, max(0, Double(index + 1) / Double(count)))
    }
}

/// Where the reader is in a guide, and what hands-free is doing. Pure: every time comes in as an
/// argument, and anything to do outside (speak, stop, save) goes out as an `Effect` for the screen.
///
/// `index` runs from 0 to `stepCount`; `stepCount` itself is the completion card.
/// Hands-free: the voice reads a step (`speaking`), then the guide waits (`waiting`) and moves on.
struct GuideFlow: Equatable {
    enum Phase: Equatable {
        /// Hands-free is not running. The reader moves by hand; Listen reads one step and stops.
        case idle
        /// Hands-free is running and the current step is being read.
        case speaking
        /// Hands-free is running and the step has been read; the guide moves on at `until`.
        case waiting(until: Date)
    }

    enum Effect: Equatable {
        /// Read this step aloud now, in place of anything being read.
        case speak(step: Int)
        /// Stop the voice if it is reading this guide.
        case stopSpeaking
        /// Save this step as the place to reopen the guide.
        case remember(step: Int)
        /// The reader reached the completion card: mark the guide as read.
        case completed
    }

    let stepCount: Int
    private(set) var index: Int
    private(set) var phase: Phase = .idle
    /// Changes every time a wait starts or is called off, so the screen can restart its one timer.
    private(set) var waitID = 0

    init(stepCount: Int, startAt: Int = 0) {
        let count = max(0, stepCount)
        self.stepCount = count
        self.index = min(max(0, startAt), max(0, count - 1))
    }

    var isComplete: Bool { index >= stepCount }
    var isFirst: Bool { index <= 0 }
    var isLastStep: Bool { index == stepCount - 1 }
    var isHandsFreeRunning: Bool { phase != .idle }

    var isWaiting: Bool {
        if case .waiting = phase { return true }
        return false
    }

    /// Seconds left of the wait, or nil when the guide is not waiting. Never negative.
    func remainingWait(now: Date) -> TimeInterval? {
        guard case .waiting(let until) = phase else { return nil }
        return max(0, until.timeIntervalSince(now))
    }

    // MARK: - Moving by hand (buttons and swipes)

    /// Moves to `target` (clamped). With hands-free running the new step is read at once;
    /// otherwise the voice stops, so it never reads a step that is not on screen.
    mutating func go(to target: Int) -> [Effect] {
        let clamped = min(max(0, target), stepCount)
        guard clamped != index else { return [] }
        index = clamped
        if isComplete {
            endHandsFree()
            return [.stopSpeaking, .completed]
        }
        if isHandsFreeRunning {
            callOffWait()
            phase = .speaking
            return [.remember(step: index), .speak(step: index)]
        }
        return [.remember(step: index), .stopSpeaking]
    }

    mutating func next() -> [Effect] {
        go(to: index + 1)
    }

    mutating func previous() -> [Effect] {
        go(to: index - 1)
    }

    /// "Start again" on the completion card.
    mutating func restart() -> [Effect] {
        go(to: 0)
    }

    // MARK: - Hands-free

    /// The voice began reading this guide. With the hands-free switch on, hands-free is now running.
    mutating func speechStarted(handsFree: Bool) {
        guard handsFree, !isComplete else { return }
        callOffWait()
        phase = .speaking
    }

    /// The voice stopped reading this guide. `finished` is true when it read the step to its end;
    /// false when it was stopped part way, which also ends hands-free.
    mutating func speechEnded(finished: Bool, now: Date, pause: TimeInterval) {
        guard phase == .speaking else { return }
        if finished {
            phase = .waiting(until: now.addingTimeInterval(max(0, pause)))
            waitID += 1
        } else {
            phase = .idle
        }
    }

    /// The voice did not start. A step with nothing to read is waited on like a read one;
    /// a step that has text but no voice to read it ends hands-free.
    mutating func speechCouldNotStart(hasText: Bool, now: Date, pause: TimeInterval) {
        speechEnded(finished: !hasText, now: now, pause: pause)
    }

    /// Call when the wait may be over. Before `until` nothing happens.
    /// After it the guide moves to the next step and reads it, or to the completion card.
    mutating func tick(now: Date) -> [Effect] {
        guard case .waiting(let until) = phase, now >= until else { return [] }
        if index + 1 >= stepCount {
            index = stepCount
            endHandsFree()
            return [.completed]
        }
        index += 1
        phase = .speaking
        waitID += 1
        return [.remember(step: index), .speak(step: index)]
    }

    /// The Stop button of hands-free: ends it and silences the voice.
    mutating func stopHandsFree() -> [Effect] {
        endHandsFree()
        return [.stopSpeaking]
    }

    /// The switch was turned off: hands-free ends, a step being read is read to its end.
    mutating func handsFreeTurnedOff() {
        endHandsFree()
    }

    private mutating func endHandsFree() {
        callOffWait()
        phase = .idle
    }

    private mutating func callOffWait() {
        if isWaiting {
            waitID += 1
        }
    }
}
