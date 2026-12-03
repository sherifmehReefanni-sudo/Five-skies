import Combine
import Foundation

/// A finished plan or a finished surah, waiting to be shown as a calm full screen card.
enum ReadingMoment: Equatable, Identifiable, Sendable {
    case planFinished
    case surahFinished(number: Int)

    var id: String {
        switch self {
        case .planFinished: return "plan"
        case .surahFinished(let number): return "surah-\(number)"
        }
    }
}

/// The one place that ties the reading plan, the days read and the completion moment together.
///
/// It listens to the reading position the reader already saves for the continue card
/// (`ContinueStore`, read only) and marks today's portion done when the reader has read past
/// its end. Nothing here runs on a timer: it only reacts when a position is saved.
@MainActor
final class DailyReading: ObservableObject {
    static let shared = DailyReading.live()

    let plans: ReadingPlanStore
    let history: ReadingHistoryStore

    /// The moment to show next. Kept in memory only, and dropped when it is no longer fresh.
    @Published private(set) var moment: ReadingMoment?
    /// Goes up by one each time a portion is marked done, for a success haptic.
    @Published private(set) var doneCount = 0

    /// False in screenshot mode and in the unit test host: no listening and no moments.
    let listens: Bool

    private var data: QuranData?
    private var portionTracker = PortionPassTracker()
    private var surahTracker = SurahFinishTracker()
    private var momentDate: Date?
    private var cachedPages: ClosedRange<Int>?
    private var cachedPortion: DailyPortion?
    private var subscription: AnyCancellable?

    /// A moment older than this is not shown any more (12 hours).
    static let momentMaxAge: TimeInterval = 12 * 60 * 60

    init(plans: ReadingPlanStore, history: ReadingHistoryStore, listens: Bool) {
        self.plans = plans
        self.history = history
        self.listens = listens
    }

    static func live(processInfo: ProcessInfo = .processInfo) -> DailyReading {
        let launch = LaunchOptions(processInfo: processInfo)
        let reading = DailyReading(
            plans: ReadingPlanStore.shared,
            history: ReadingHistoryStore.shared,
            listens: launch.fixedPhase == nil && !launch.isUnitTestHost
        )
        if reading.listens {
            reading.listen(to: ContinueStore.shared)
        }
        return reading
    }

    /// Hands over the parsed Quran once it has loaded. Views that show the portion call this.
    func attach(_ data: QuranData) {
        if self.data == nil {
            self.data = data
        }
    }

    /// Starts reacting to saved reading positions.
    func listen(to store: ContinueStore) {
        // The first value is whatever was stored before launch, not something read just now.
        subscription = store.$stored.dropFirst().sink { [weak self] entry in
            guard let entry, entry.kind == .reading, let ayah = entry.ayah else { return }
            let position = AyahRef(sura: entry.sura, aya: ayah)
            let date = entry.date
            Task { @MainActor [weak self] in
                self?.noteReading(position, at: date, calendar: .current)
            }
        }
    }

    /// The portion for a run of pages, built once and kept while the pages stay the same.
    func portion(for pages: ClosedRange<Int>, data: QuranData) -> DailyPortion? {
        if cachedPages == pages, let cachedPortion {
            return cachedPortion
        }
        let built = DailyPortion.make(pages: pages, data: data)
        cachedPages = pages
        cachedPortion = built
        return built
    }

    // MARK: - Marking

    /// Marks today's portion done, notes the day, and queues the plan moment when that was
    /// the last page. Returns false when already done today or there is nothing to mark.
    @discardableResult
    func markTodayDone(today: Date, calendar: Calendar = .current) -> Bool {
        guard plans.markTodayDone(today: today, calendar: calendar) else { return false }
        history.add(DayStamp(date: today, calendar: calendar))
        doneCount += 1
        if plans.plan?.isFinished == true {
            queue(.planFinished, at: today)
        }
        return true
    }

    /// A reading position was saved. Marks the portion done when the reader has passed its end,
    /// and queues a moment when a surah was read to its end.
    func noteReading(_ position: AyahRef, at date: Date, calendar: Calendar) {
        guard listens, let data, let index = data.globalIndex(of: position) else { return }
        let speed = plans.wordsPerMinute

        if let plan = plans.plan, !plan.isFinished, !plan.isDone(on: date, calendar: calendar),
           let pages = plan.portion(on: date, calendar: calendar),
           let todays = self.portion(for: pages, data: data) {
            let passed = portionTracker.note(
                index: index,
                at: date,
                portion: todays,
                day: DayStamp(date: date, calendar: calendar),
                wordsPerMinute: speed
            )
            if passed {
                markTodayDone(today: date, calendar: calendar)
            }
        }

        if let sura = data.sura(position.sura) {
            let words = data.ayahs(inSura: sura.number).reduce(0) { $0 + DailyPortion.wordCount($1.text) }
            let finished = surahTracker.note(
                sura: sura.number,
                ayah: position.aya,
                ayahCount: sura.ayahCount,
                words: words,
                at: date,
                wordsPerMinute: speed
            )
            if finished, moment != .planFinished {
                queue(.surahFinished(number: sura.number), at: date)
            }
        }
    }

    // MARK: - Moments

    private func queue(_ next: ReadingMoment, at date: Date) {
        guard listens else { return }
        moment = next
        momentDate = date
    }

    /// The moment to show at `now`, or nil when there is none or it is no longer fresh.
    func freshMoment(now: Date) -> ReadingMoment? {
        guard let moment, let momentDate else { return nil }
        guard now.timeIntervalSince(momentDate) <= Self.momentMaxAge else { return nil }
        return moment
    }

    func clearMoment() {
        moment = nil
        momentDate = nil
    }
}
