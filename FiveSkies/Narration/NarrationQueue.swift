import Combine
import Foundation

/// One thing to listen to in a queue: a story, a hadith, an entry of a chapter.
/// The text is built only when playback reaches the item, and is never stored.
struct NarrationQueueItem: Identifiable {
    let id: String
    /// Shown in the queue bar. Never spoken.
    let title: String
    /// What the voice reads for this item. Empty means there is nothing to read: the item is passed over.
    let segments: @MainActor () async -> [NarrationSegment]
    /// Called once when the voice has read the item to its end (not when it was skipped or stopped).
    let onFinished: (@MainActor () -> Void)?

    init(
        id: String,
        title: String,
        onFinished: (@MainActor () -> Void)? = nil,
        segments: @escaping @MainActor () async -> [NarrationSegment]
    ) {
        self.id = id
        self.title = title
        self.onFinished = onFinished
        self.segments = segments
    }
}

/// The answer when a queue is asked for the items after the ones it knows.
enum NarrationQueueMore {
    /// More items, and whether there may be more after them.
    case items([NarrationQueueItem], hasMore: Bool)
    /// Nothing more: the queue ends quietly after its last item.
    case end
    /// Nothing more can be loaded now. The queue stops and shows this line.
    case halt(String)
}

/// The voice as the queue sees it: play one item's segments, stop, and say when the item ended.
/// `NarrationPlayerQueueVoice` connects it to `NarrationPlayer`; tests use a fake.
@MainActor
protocol NarrationQueueVoice: AnyObject {
    /// The voice read the item with this source id to its end.
    var onFinished: (@MainActor (String) -> Void)? { get set }
    /// The item stopped for another reason (stopped elsewhere, or other audio took over).
    var onInterrupted: (@MainActor () -> Void)? { get set }
    /// Why the last `play` could not start at all (for example no English voice), or nil.
    var failureNotice: String? { get }
    /// Starts reading. False when nothing was started.
    func play(source: String, segments: [NarrationSegment]) -> Bool
    /// Stops what the queue started. Must not stop other content, and must not call back.
    func stop()
}

/// Plays a list of items one after another, hands-free: when one item ends the next is loaded and
/// read; the queue stops at the end. The listener can go to the next or the previous item, and can
/// ask it to stop after the item being read.
/// The queue never speaks by itself: it hands each item's segments to a `NarrationQueueVoice`.
@MainActor
final class NarrationQueue: ObservableObject {
    enum Phase: Equatable, Sendable {
        case idle
        /// Getting the next item (or the next page of items) ready.
        case loading
        case playing
    }

    static let sourcePrefix = "queue:"
    static let haltPrefix = "Listening stopped."
    static let nothingToRead = "There is nothing to read aloud here."

    /// The one queue the app uses, on top of the one narrator.
    static let shared = NarrationQueue(voice: NarrationPlayerQueueVoice(player: NarrationPlayer.shared))

    @Published private(set) var phase: Phase = .idle
    /// Which list is playing, for example one book. Nil when idle.
    @Published private(set) var queueID: String?
    @Published private(set) var items: [NarrationQueueItem] = []
    /// The item being read or loaded.
    @Published private(set) var index = 0
    /// True when more items may be loaded after the known ones.
    @Published private(set) var hasMore = false
    /// "Stop after this item". Cleared whenever the queue stops.
    @Published private(set) var stopsAfterCurrent = false
    /// A short line for the listener when the queue stopped early, and the list it belongs to.
    @Published private(set) var notice: String?
    @Published private(set) var noticeQueueID: String?

    private let voice: NarrationQueueVoice
    private var more: (@MainActor () async -> NarrationQueueMore)?
    /// Goes up whenever the queue changes course, so work started earlier gives up.
    private var generation = 0
    private var work: Task<Void, Never>?
    /// The one page asked for ahead of time, and its answer once it is in.
    private var ahead: Task<Void, Never>?
    private var aheadAnswer: NarrationQueueMore?
    private var aheadWasEarly = false
    /// Goes up whenever a list starts or stops, so a page loaded for an old list is dropped.
    private var session = 0

    init(voice: NarrationQueueVoice) {
        self.voice = voice
        voice.onFinished = { [weak self] source in
            self?.voiceFinished(source)
        }
        voice.onInterrupted = { [weak self] in
            self?.voiceInterrupted()
        }
    }

    // MARK: - What the screens read

    var isRunning: Bool { phase != .idle }

    func isActive(for id: String) -> Bool {
        phase != .idle && queueID == id
    }

    var currentItem: NarrationQueueItem? {
        guard phase != .idle, items.indices.contains(index) else { return nil }
        return items[index]
    }

    /// The title of the item after the current one, when it is already known.
    var upNextTitle: String? {
        guard phase != .idle, !stopsAfterCurrent, items.indices.contains(index + 1) else { return nil }
        return items[index + 1].title
    }

    var hasNext: Bool {
        phase != .idle && (index + 1 < items.count || hasMore)
    }

    var hasPrevious: Bool {
        phase != .idle && index > 0
    }

    /// "3 of 12". When more items may still load, only the place is given: "3".
    var positionText: String {
        guard phase != .idle, !items.isEmpty else { return "" }
        let place = min(index + 1, items.count)
        return hasMore ? "\(place)" : "\(place) of \(items.count)"
    }

    func noticeText(for id: String) -> String? {
        noticeQueueID == id ? notice : nil
    }

    /// The source id handed to the voice for one item.
    static func sourceID(queue: String, item: String) -> String {
        "\(sourcePrefix)\(queue)#\(item)"
    }

    // MARK: - Transport

    /// Starts a list from `startAt`. Replaces any list that was playing.
    /// `more` is asked for further items only when playback reaches the last known one.
    func start(
        id: String,
        items newItems: [NarrationQueueItem],
        startAt: Int = 0,
        more: (@MainActor () async -> NarrationQueueMore)? = nil
    ) {
        halt()
        notice = nil
        noticeQueueID = nil
        guard !newItems.isEmpty || more != nil else {
            notice = Self.nothingToRead
            noticeQueueID = id
            return
        }
        queueID = id
        items = newItems
        self.more = more
        hasMore = more != nil
        stopsAfterCurrent = false
        let first = newItems.isEmpty ? 0 : min(max(0, startAt), newItems.count - 1)
        index = first
        begin(at: first, step: 1, fallback: nil)
    }

    /// Goes to the next item. On the last item the queue ends.
    func next() {
        guard phase != .idle else { return }
        stopsAfterCurrent = false
        begin(at: index + 1, step: 1, fallback: nil)
    }

    /// Goes to the item before. On the first item it is read again from its start.
    func previous() {
        guard phase != .idle else { return }
        stopsAfterCurrent = false
        begin(at: max(0, index - 1), step: -1, fallback: index)
    }

    /// Stops and forgets the list.
    func stop() {
        halt()
    }

    /// Stops only if `id` is the list that is playing (a screen going away).
    func stop(ifQueue id: String) {
        if queueID == id { halt() }
    }

    func setStopsAfterCurrent(_ on: Bool) {
        guard phase != .idle else { return }
        stopsAfterCurrent = on
    }

    func toggleStopsAfterCurrent() {
        setStopsAfterCurrent(!stopsAfterCurrent)
    }

    /// Passes the recitation player to the voice adapter, so a recitation starting ends the queue
    /// and is never read as "the item finished". Safe to call again.
    func attach(recitation: ListenPlayer) {
        (voice as? NarrationPlayerQueueVoice)?.attach(recitation: recitation)
    }

    /// Waits for loading that is under way. For tests.
    func settle() async {
        while let task = work {
            await task.value
            if work == task { break }
        }
    }

    // MARK: - Internals

    private func begin(at target: Int, step: Int, fallback: Int?) {
        generation += 1
        let token = generation
        voice.stop()
        phase = .loading
        work?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.run(from: target, step: step, fallback: fallback, token: token)
        }
        work = task
    }

    /// Finds the next item with something to read, starting at `target` and moving by `step`.
    /// Going back past the first item turns round at `fallback` (the item that was playing).
    private func run(from target: Int, step: Int, fallback: Int?, token: Int) async {
        var position = target
        var direction = step
        while token == generation {
            if position < 0 {
                guard let fallback, direction < 0 else {
                    finish(message: nil, stopsVoice: false)
                    return
                }
                direction = 1
                position = fallback
                continue
            }
            if position >= items.count {
                guard hasMore else {
                    finish(message: nil, stopsVoice: false)
                    return
                }
                let outcome = await loadMore()
                guard token == generation else { return }
                switch outcome {
                case .proceed:
                    break
                case .end:
                    finish(message: nil, stopsVoice: false)
                    return
                case .halt(let message):
                    finish(message: message, stopsVoice: false)
                    return
                }
                continue
            }
            index = position
            let item = items[position]
            let segments = await item.segments()
            guard token == generation else { return }
            if !segments.isEmpty {
                guard let queueID else { return }
                if voice.play(source: Self.sourceID(queue: queueID, item: item.id), segments: segments) {
                    phase = .playing
                    loadAheadIfDue()
                    return
                }
                if let reason = voice.failureNotice {
                    finish(message: reason, stopsVoice: false, prefixed: false)
                    return
                }
            }
            position += direction
        }
    }

    /// When the last known item starts, the following page is asked for, so there is no gap.
    /// Never further ahead than that.
    private func loadAheadIfDue() {
        guard hasMore, index >= items.count - 1 else { return }
        startLoad(early: true)
    }

    /// Asks for the following items once. Only one such call is ever under way.
    private func startLoad(early: Bool) {
        guard ahead == nil, aheadAnswer == nil, more != nil else { return }
        aheadWasEarly = early
        let started = session
        ahead = Task { @MainActor [weak self] in
            guard let self, started == self.session, let more = self.more else { return }
            let answer = await more()
            guard started == self.session else { return }
            self.aheadAnswer = answer
        }
    }

    private enum LoadOutcome {
        /// The list was updated (or the queue changed course): look again.
        case proceed
        case end
        case halt(String)
    }

    /// Waits for the following items and adds them to the list.
    private func loadMore() async -> LoadOutcome {
        let started = session
        var retried = false
        while true {
            guard more != nil else {
                hasMore = false
                return .end
            }
            startLoad(early: false)
            if let waiting = ahead {
                await waiting.value
                if ahead == waiting { ahead = nil }
            }
            guard started == session, let answer = aheadAnswer else { return .proceed }
            let wasEarly = aheadWasEarly
            aheadAnswer = nil
            switch answer {
            case .items(let fresh, let moreAfter):
                items += fresh
                hasMore = moreAfter
                return fresh.isEmpty && !moreAfter ? .end : .proceed
            case .end:
                hasMore = false
                return .end
            case .halt(let message):
                // A page that could not load ahead of time gets one more try now.
                if wasEarly && !retried {
                    retried = true
                    continue
                }
                return .halt(message)
            }
        }
    }

    private func voiceFinished(_ source: String) {
        guard phase == .playing, let queueID, items.indices.contains(index) else { return }
        let item = items[index]
        guard source == Self.sourceID(queue: queueID, item: item.id) else { return }
        item.onFinished?()
        if stopsAfterCurrent {
            finish(message: nil, stopsVoice: false)
            return
        }
        begin(at: index + 1, step: 1, fallback: nil)
    }

    private func voiceInterrupted() {
        guard phase != .idle else { return }
        // Something else has the voice now: leave it alone.
        finish(message: nil, stopsVoice: false)
    }

    private func halt() {
        finish(message: nil, stopsVoice: true)
    }

    private func finish(message: String?, stopsVoice: Bool, prefixed: Bool = true) {
        generation += 1
        work?.cancel()
        work = nil
        ahead?.cancel()
        ahead = nil
        aheadAnswer = nil
        session += 1
        if stopsVoice {
            voice.stop()
        }
        if let message, !message.isEmpty {
            notice = prefixed ? "\(Self.haltPrefix) \(message)" : message
            noticeQueueID = queueID
        }
        phase = .idle
        queueID = nil
        items = []
        index = 0
        hasMore = false
        more = nil
        stopsAfterCurrent = false
    }
}

/// Connects the queue to `NarrationPlayer` through the player's public API only.
///
/// The player has no "finished" callback yet, so this watches its published state: an item counts
/// as finished when the player goes idle from playing its last segment. A stop from the queue's own
/// bar goes through `stop()` here and is never mistaken for that. When the player gains
/// `onSourceFinished` (see the round report), `watch()` can be replaced by that one callback.
@MainActor
final class NarrationPlayerQueueVoice: NarrationQueueVoice {
    var onFinished: (@MainActor (String) -> Void)?
    var onInterrupted: (@MainActor () -> Void)?
    private(set) var failureNotice: String?

    private let player: NarrationPlayer
    /// The source this adapter started and still expects to be playing.
    private var expected: String?
    /// The player as it was just before its latest change.
    private var lastSource: String?
    private var lastState: NarrationPlayer.State = .idle
    private var lastWasFinalSegment = false
    private var watch: AnyCancellable?
    private weak var recitation: ListenPlayer?

    init(player: NarrationPlayer) {
        self.player = player
        watch = player.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.playerWillChange()
            }
        }
    }

    /// The recitation player, so a recitation starting is never read as "the item finished".
    func attach(recitation player: ListenPlayer) {
        recitation = player
    }

    func play(source: String, segments: [NarrationSegment]) -> Bool {
        failureNotice = nil
        expected = source
        player.play(source: source, segments: segments)
        if player.isActive(for: source) {
            return true
        }
        expected = nil
        failureNotice = player.notice
        return false
    }

    func stop() {
        expected = nil
        if let source = player.sourceID, source.hasPrefix(NarrationQueue.sourcePrefix) {
            player.stop()
        }
    }

    private var recitationIsBusy: Bool {
        guard let recitation else { return false }
        return recitation.state == .playing || recitation.state == .loading
    }

    private func playerWillChange() {
        // The change has not happened yet: keep the state before it, then look after it.
        if player.state != .idle, let source = player.sourceID {
            lastSource = source
            lastState = player.state
            lastWasFinalSegment = player.index >= player.segments.count - 1
        }
        Task { @MainActor [weak self] in
            self?.playerChanged()
        }
    }

    private func playerChanged() {
        guard let expected else {
            // Between two items: if other content took the voice meanwhile, the queue gives way.
            if player.state != .idle, let source = player.sourceID, !source.hasPrefix(NarrationQueue.sourcePrefix) {
                onInterrupted?()
            }
            return
        }
        if player.state != .idle, player.sourceID == expected {
            return
        }
        self.expected = nil
        let endedByItself = player.state == .idle
            && lastSource == expected
            && lastState == .playing
            && lastWasFinalSegment
            && !recitationIsBusy
        if endedByItself {
            onFinished?(expected)
        } else {
            onInterrupted?()
        }
    }
}

/// Builds queue items from what the screens already hold. Nothing is fetched or stored here.
enum NarrationQueueBuilder {
    // MARK: Stories

    static let storiesQueuePrefix = "stories:"

    static func storiesQueueID(collection: String) -> String {
        "\(storiesQueuePrefix)\(collection)"
    }

    /// Where "Play all" starts: the first story not marked as read, or the top when all are read.
    static func firstUnread(_ isRead: [Bool]) -> Int {
        isRead.firstIndex(of: false) ?? 0
    }

    /// One item per story, in the collection's order. `onFinished` gets the story id.
    static func storyItems(
        _ collection: StoryCollection,
        onFinished: (@MainActor (String) -> Void)? = nil
    ) -> [NarrationQueueItem] {
        collection.items.map { story in
            let storyID = story.id
            var finished: (@MainActor () -> Void)?
            if let onFinished {
                finished = { onFinished(storyID) }
            }
            return NarrationQueueItem(id: storyID, title: story.title, onFinished: finished) {
                NarrationText.storySegments(story)
            }
        }
    }

    // MARK: Hadith

    static func bookQueueID(collection: String, book: String) -> String {
        "hadithBook:\(collection)/\(book)"
    }

    static func hisnChapterQueueID(chapter: String) -> String {
        "hisnChapter:\(chapter)"
    }

    static func tafsirQueueID(surah: Int) -> String {
        "hadithTafsir:\(surah)"
    }

    /// One item per hadith, in the order given. Only the English translation is read, through
    /// `NarrationText.hadithSegments`, exactly as the single hadith screens read it.
    /// `offset` keeps item ids unique when a later page is added to the same queue.
    static func hadithItems(
        _ hadiths: [Hadith],
        collectionTitle: String,
        isHisn: Bool,
        offset: Int = 0
    ) -> [NarrationQueueItem] {
        hadiths.enumerated().map { position, hadith in
            let number = hadith.hadithNumber ?? ""
            let title = number.isEmpty ? collectionTitle : "\(collectionTitle) \(number)"
            let english = hadith.english?.body
            return NarrationQueueItem(id: "\(offset + position)-\(number)", title: title) {
                NarrationText.hadithSegments(englishHTML: english, isHisn: isHisn)
            }
        }
    }
}

/// Loads the following pages of one hadith book for the queue, one page per call, through the
/// same provider (device copy first, then the relay) as the book screen. It is asked only when
/// playback reaches the last hadith already loaded, so it is never more than one page ahead.
/// When the relay says the day's budget is spent, or the phone is offline, it answers with the
/// provider's own plain message and the queue stops.
@MainActor
final class NarrationQueueBookPager {
    /// A guard against a paging answer that never ends.
    static let maxPages = 80

    private let provider: any HadithProviding
    private let collection: String
    private let collectionTitle: String
    private let book: String
    private var nextPage: Int?
    private var loadedCount: Int
    private var pagesRead = 0

    init(
        provider: any HadithProviding,
        collection: String,
        collectionTitle: String,
        book: String,
        nextPage: Int?,
        loadedCount: Int
    ) {
        self.provider = provider
        self.collection = collection
        self.collectionTitle = collectionTitle
        self.book = book
        self.nextPage = nextPage
        self.loadedCount = loadedCount
    }

    var hasMore: Bool { nextPage != nil }

    func more() async -> NarrationQueueMore {
        guard let page = nextPage, pagesRead < Self.maxPages else { return .end }
        do {
            let answer = try await provider.hadiths(collection: collection, book: book, page: page)
            pagesRead += 1
            let fresh = answer.items
            let items = NarrationQueueBuilder.hadithItems(
                fresh,
                collectionTitle: collectionTitle,
                isHisn: false,
                offset: loadedCount
            )
            loadedCount += fresh.count
            if let next = answer.next, next > page, !fresh.isEmpty {
                nextPage = next
            } else {
                nextPage = nil
            }
            return .items(items, hasMore: nextPage != nil)
        } catch is CancellationError {
            return .end
        } catch {
            return .halt(HadithError.message(for: error))
        }
    }
}
