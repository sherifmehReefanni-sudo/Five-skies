import Combine
import Foundation

/// How well an ayah is known, as marked by the reader.
enum MemorizeStatus: String, Codable, Sendable {
    case known
    case learning
}

enum MemorizeText {
    /// The refs for an ayah range of one sura.
    static func refs(sura: Int, range: ClosedRange<Int>) -> [AyahRef] {
        range.map { AyahRef(sura: sura, aya: $0) }
    }
}

/// When a known ayah comes back for review (docs/LEARN_LISTEN_PLAN.md L3). Pure.
/// Round D4: the store now schedules with `HifzSchedule` (same gaps, plus 60 days and an
/// "Almost" answer). `day` and `isDue` here are still the shared calendar helpers; `intervals`
/// and `next` stay only because FiveSkiesTests/MemorizeReviewTests.swift still checks them.
/// Marking an ayah known brings it back the next day (stage 0). Each "I remembered it" moves one
/// stage on: 3, 7, 14, then 30 days, and every 30 days after that. "Needs practice" goes back to
/// stage 0, so the ayah comes back tomorrow. Dates are calendar days, so a clock change never
/// moves a review by an hour.
enum MemorizeReview {
    /// Days until the next review, by stage.
    static let intervals = [1, 3, 7, 14, 30]

    static var lastStage: Int { intervals.count - 1 }

    static func interval(forStage stage: Int) -> Int {
        intervals[min(max(stage, 0), lastStage)]
    }

    /// The first review of an ayah marked known on `date`.
    static func first(from date: Date, calendar: Calendar) -> (stage: Int, date: Date) {
        (stage: 0, date: day(interval(forStage: 0), after: date, calendar: calendar))
    }

    /// The review after one answered on `date` at `stage`.
    static func next(stage: Int, remembered: Bool, from date: Date, calendar: Calendar) -> (stage: Int, date: Date) {
        let newStage = remembered ? min(max(stage, 0) + 1, lastStage) : 0
        return (stage: newStage, date: day(interval(forStage: newStage), after: date, calendar: calendar))
    }

    /// The start of the calendar day `days` after the day of `date`.
    static func day(_ days: Int, after date: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86_400)
    }

    /// Due on or after the day of `nextReview`. No date (an ayah marked known before reviews
    /// existed) means due today. `nextReview` is a midnight where it was saved; its noon is used,
    /// so a flight of up to 11 hours either way does not move the review to another day.
    static func isDue(_ nextReview: Date?, now: Date, calendar: Calendar) -> Bool {
        guard let nextReview else { return true }
        let noon = nextReview.addingTimeInterval(12 * 3_600)
        return calendar.startOfDay(for: noon) <= calendar.startOfDay(for: now)
    }
}

/// Per ayah memorisation marks and their review schedule: the one memorize store, used by the
/// reader's "I know this", the Memorize screen and Review. Stored in UserDefaults under
/// "memorizeProgress" (in the iCloud backup) as JSON of numbers, a status and dates only.
/// Entries written before reviews existed hold only sura, aya and status, and still load.
/// Round D4 adds two things without changing what is already stored: an optional list of
/// flagged word indexes per entry (mistake notes), and the days with practice under
/// "hifz.activeDays" (for the streak). Reviews now follow `HifzSchedule` (adds 60 days).
@MainActor
final class MemorizeProgressStore: ObservableObject {
    nonisolated static let storageKey = "memorizeProgress"
    /// The round E2 reader's own list of "sura:aya" strings. Carried over once, then removed.
    nonisolated static let legacyKnownKey = "memorize.knownAyahs"
    /// UI tests: two known ayahs (1:1 and 1:2) due for review, in a throwaway suite.
    nonisolated static let sampleArgument = "-FSReviewSample"
    nonisolated static let sampleSuiteName = "FiveSkies.reviewSample"
    /// The days with some memorizing or review, as `HifzDay` keys. Numbers only.
    nonisolated static let activeDaysKey = "hifz.activeDays"
    /// The surah the daily session is working through. Zero or missing means none chosen.
    nonisolated static let currentSuraKey = "hifz.currentSura"
    /// The most days kept for the streak: ten years.
    nonisolated static let activeDaysLimit = 3_660
    /// A copy of a saved list this build could not read in full, so nothing is lost for good
    /// when the readable part is saved again. Not in the backup.
    nonisolated static let unreadableKey = "memorizeProgress.unreadable"

    static let shared = MemorizeProgressStore.makeShared()

    /// When a known ayah was marked and when it comes back.
    struct Schedule: Equatable, Sendable {
        var knownSince: Date?
        var reviewStage: Int?
        var nextReview: Date?
    }

    /// One element of the saved list. Nil when this build cannot read it (for example a status
    /// a newer build added), so one odd entry never costs the others.
    private struct SavedEntry: Decodable {
        let entry: Entry?

        init(from decoder: Decoder) throws {
            entry = try? Entry(from: decoder)
        }
    }

    private struct Entry: Codable {
        let sura: Int
        let aya: Int
        let status: MemorizeStatus
        // Optional so older entries decode (synthesized decoding uses decodeIfPresent), and
        // left out of the JSON when nil.
        let knownSince: Date?
        let reviewStage: Int?
        let nextReview: Date?
        /// Word indexes (0 based) the reader flagged as ones they keep missing. Left out when empty.
        let flagged: [Int]?
    }

    @Published private(set) var statuses: [AyahRef: MemorizeStatus]
    @Published private(set) var schedules: [AyahRef: Schedule]
    /// Mistake notes: flagged word indexes per ayah. Only ayahs with a status hold flags.
    @Published private(set) var flaggedWords: [AyahRef: Set<Int>]
    /// Days with practice, as `HifzDay` keys.
    @Published private(set) var activeDays: Set<Int>

    private let defaults: UserDefaults
    private let key: String
    private var restoreObserver: AnyCancellable?

    init(
        defaults: UserDefaults = .standard,
        key: String = MemorizeProgressStore.storageKey,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.defaults = defaults
        self.key = key
        let loaded = Self.read(from: defaults, key: key)
        statuses = loaded.statuses
        schedules = loaded.schedules
        flaggedWords = loaded.flagged
        activeDays = Self.readActiveDays(from: defaults, calendar: calendar)
        migrateLegacyKnown(now: now, calendar: calendar)
        restoreObserver = RestoreObserver.observe { [weak self] in
            self?.reload()
        }
    }

    /// Reads everything saved again. Called after a backup was restored, so the next mark is
    /// added to the restored list and does not replace it.
    func reload() {
        let loaded = Self.read(from: defaults, key: key)
        statuses = loaded.statuses
        schedules = loaded.schedules
        flaggedWords = loaded.flagged
        activeDays = Self.readActiveDays(from: defaults, calendar: .current)
    }

    // MARK: - Reading

    func status(for ref: AyahRef) -> MemorizeStatus? {
        statuses[ref]
    }

    func isKnown(_ ref: AyahRef) -> Bool {
        statuses[ref] == .known
    }

    func schedule(for ref: AyahRef) -> Schedule? {
        schedules[ref]
    }

    /// How many of `refs` are marked known.
    func knownCount(in refs: [AyahRef]) -> Int {
        refs.filter { statuses[$0] == .known }.count
    }

    /// Known ayahs due on the day of `now`, in Quran order.
    func dueForReview(now: Date, calendar: Calendar = .current) -> [AyahRef] {
        statuses
            .compactMap { element -> AyahRef? in
                guard element.value == .known,
                      MemorizeReview.isDue(schedules[element.key]?.nextReview, now: now, calendar: calendar)
                else { return nil }
                return element.key
            }
            .sorted()
    }

    // MARK: - Marking

    func mark(_ ref: AyahRef, as status: MemorizeStatus) {
        switch status {
        case .known:
            markKnown(ref)
        case .learning:
            guard statuses[ref] != .learning else { return }
            statuses[ref] = .learning
            schedules[ref] = nil
            save()
        }
    }

    /// Marks `ref` known and schedules its first review for the next day.
    /// An ayah already known keeps its schedule.
    func markKnown(_ ref: AyahRef, at date: Date = Date(), calendar: Calendar = .current) {
        guard statuses[ref] != .known else { return }
        statuses[ref] = .known
        schedules[ref] = Self.firstSchedule(at: date, calendar: calendar)
        save()
    }

    /// Whether undoing the known mark would lose more than a fresh mark: the ayah has already
    /// come back at least once, so its gap has grown.
    func hasReviewProgress(_ ref: AyahRef) -> Bool {
        statuses[ref] == .known && (schedules[ref]?.reviewStage ?? 0) > 0
    }

    /// Removes the mark and its schedule. An ayah with flagged words stays as learning,
    /// so the mistake notes are never dropped by an undo.
    func clear(_ ref: AyahRef) {
        guard statuses[ref] != nil || schedules[ref] != nil else { return }
        if let flags = flaggedWords[ref], !flags.isEmpty {
            statuses[ref] = .learning
        } else {
            statuses[ref] = nil
            flaggedWords[ref] = nil
        }
        schedules[ref] = nil
        save()
    }

    /// Records one review answer. The ayah stays known either way. Ignored for an ayah not known.
    func recordReview(_ ref: AyahRef, remembered: Bool, at date: Date = Date(), calendar: Calendar = .current) {
        reschedule(ref, grade: remembered ? .knewIt : .notYet, at: date, calendar: calendar)
    }

    /// Moves a known ayah's review by `HifzSchedule`. Ignored for an ayah not known.
    private func reschedule(_ ref: AyahRef, grade: HifzGrade, at date: Date, calendar: Calendar) {
        guard statuses[ref] == .known else { return }
        let current = schedules[ref]
        let next = HifzSchedule.next(
            stage: current?.reviewStage ?? 0,
            grade: grade,
            from: date,
            calendar: calendar
        )
        schedules[ref] = Schedule(knownSince: current?.knownSince, reviewStage: next.stage, nextReview: next.date)
        save()
    }

    /// Records how a recitation went, from a session, practice or review.
    /// - An ayah not known yet: "Knew it" marks it known (first review tomorrow); the other two
    ///   keep it as learning.
    /// - A known ayah: "Not yet" always brings it back tomorrow. "Knew it" and "Almost" move its
    ///   review only when it is due, so practising the same ayah twice in a day changes nothing.
    /// The day counts toward the streak either way.
    func recordGrade(_ ref: AyahRef, grade: HifzGrade, at date: Date = Date(), calendar: Calendar = .current) {
        if statuses[ref] == .known {
            let due = MemorizeReview.isDue(schedules[ref]?.nextReview, now: date, calendar: calendar)
            if grade == .notYet || due {
                reschedule(ref, grade: grade, at: date, calendar: calendar)
            }
        } else if grade == .knewIt {
            markKnown(ref, at: date, calendar: calendar)
        } else {
            mark(ref, as: .learning)
        }
        recordActivity(at: date, calendar: calendar)
    }

    // MARK: - Progress

    /// Every known ayah, in Quran order.
    var knownRefs: [AyahRef] {
        statuses.compactMap { $0.value == .known ? $0.key : nil }.sorted()
    }

    /// The known ayah numbers of one surah.
    func knownAyahs(inSura sura: Int) -> Set<Int> {
        var result: Set<Int> = []
        for element in statuses where element.value == .known && element.key.sura == sura {
            result.insert(element.key.aya)
        }
        return result
    }

    // MARK: - Mistake notes

    /// The flagged word indexes (0 based) of an ayah.
    func flagged(for ref: AyahRef) -> Set<Int> {
        flaggedWords[ref] ?? []
    }

    /// Flags a word the reader keeps missing, or takes the flag back. Only the surah, the ayah
    /// and the word index are stored. An ayah with no mark yet becomes learning.
    func toggleFlag(_ ref: AyahRef, word: Int) {
        guard word >= 0 else { return }
        var flags = flaggedWords[ref] ?? []
        if flags.contains(word) {
            flags.remove(word)
        } else {
            flags.insert(word)
        }
        flaggedWords[ref] = flags.isEmpty ? nil : flags
        if statuses[ref] == nil, !flags.isEmpty {
            statuses[ref] = .learning
        }
        save()
    }

    // MARK: - Streak

    /// Notes that the reader practised on the day of `date`.
    func recordActivity(at date: Date = Date(), calendar: Calendar = .current) {
        let key = HifzDay.key(for: date, calendar: calendar)
        guard !activeDays.contains(key) else { return }
        var days = activeDays
        days.insert(key)
        if days.count > Self.activeDaysLimit {
            days = Set(days.sorted().suffix(Self.activeDaysLimit))
        }
        activeDays = days
        defaults.set(days.sorted(), forKey: Self.activeDaysKey)
    }

    func streak(now: Date, calendar: Calendar = .current) -> Int {
        HifzStreak.current(days: activeDays, today: now, calendar: calendar)
    }

    // MARK: - Legacy marks

    /// Reads one legacy "sura:aya" string. Nil for anything else.
    nonisolated static func legacyRef(from key: String) -> AyahRef? {
        let parts = key.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let sura = Int(parts[0]), let aya = Int(parts[1]),
              (1...114).contains(sura), aya >= 1
        else { return nil }
        return AyahRef(sura: sura, aya: aya)
    }

    /// Valid legacy refs, without repeats, in Quran order.
    nonisolated static func legacyRefs(from keys: [String]) -> [AyahRef] {
        Array(Set(keys.compactMap { legacyRef(from: $0) })).sorted()
    }

    /// Carries the E2 reader's marks over as known, keeping every entry already here
    /// (a known ayah keeps its schedule; one marked learning becomes known), then removes the old key.
    private func migrateLegacyKnown(now: Date, calendar: Calendar) {
        guard let value = defaults.object(forKey: Self.legacyKnownKey) else { return }
        let keys = value as? [String] ?? []
        for ref in Self.legacyRefs(from: keys) where statuses[ref] != .known {
            statuses[ref] = .known
            schedules[ref] = Self.firstSchedule(at: now, calendar: calendar)
        }
        save()
        defaults.removeObject(forKey: Self.legacyKnownKey)
    }

    // MARK: - UI test sample

    private static func makeShared() -> MemorizeProgressStore {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains(sampleArgument) else {
            return MemorizeProgressStore()
        }
        // Never the standard defaults: a suite that is emptied on every launch.
        // `UserDefaults(suiteName:)` is nil only for the app's bundle id or the global domain.
        let defaults = UserDefaults(suiteName: sampleSuiteName)!
        defaults.removePersistentDomain(forName: sampleSuiteName)
        return makeSample(defaults: defaults, now: Date(), calendar: .current)
        #else
        return MemorizeProgressStore()
        #endif
    }

    #if DEBUG
    /// 1:1 and 1:2 known, both due since three days ago.
    static func makeSample(defaults: UserDefaults, now: Date, calendar: Calendar) -> MemorizeProgressStore {
        let store = MemorizeProgressStore(defaults: defaults, now: now, calendar: calendar)
        let since = MemorizeReview.day(-10, after: now, calendar: calendar)
        let due = MemorizeReview.day(-3, after: now, calendar: calendar)
        for aya in 1...2 {
            let ref = AyahRef(sura: 1, aya: aya)
            store.statuses[ref] = .known
            store.schedules[ref] = Schedule(knownSince: since, reviewStage: 1, nextReview: due)
        }
        store.save()
        return store
    }
    #endif

    // MARK: - Storage

    private static func firstSchedule(at date: Date, calendar: Calendar) -> Schedule {
        let first = MemorizeReview.first(from: date, calendar: calendar)
        return Schedule(knownSince: date, reviewStage: first.stage, nextReview: first.date)
    }

    private func save() {
        let entries = statuses
            .map { element -> Entry in
                let schedule = element.value == .known ? schedules[element.key] : nil
                return Entry(
                    sura: element.key.sura,
                    aya: element.key.aya,
                    status: element.value,
                    knownSince: schedule?.knownSince,
                    reviewStage: schedule?.reviewStage,
                    nextReview: schedule?.nextReview,
                    flagged: Self.storedFlags(flaggedWords[element.key])
                )
            }
            .sorted { AyahRef(sura: $0.sura, aya: $0.aya) < AyahRef(sura: $1.sura, aya: $1.aya) }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: key)
    }

    /// Sorted, without negatives; nil when there is nothing to store.
    private static func storedFlags(_ flags: Set<Int>?) -> [Int]? {
        guard let flags else { return nil }
        let list = flags.filter { $0 >= 0 }.sorted()
        return list.isEmpty ? nil : list
    }

    /// Days an early build saved in another calendar are changed to Gregorian once, and saved.
    private static func readActiveDays(from defaults: UserDefaults, calendar: Calendar) -> Set<Int> {
        let saved = Set((defaults.array(forKey: activeDaysKey) as? [Int]) ?? [])
        let days = Set(saved.map { HifzDay.gregorian($0, calendar: calendar) })
        if days != saved {
            defaults.set(days.sorted(), forKey: activeDaysKey)
        }
        return days
    }

    /// Reads the list entry by entry. When any part cannot be read, the whole list as saved is
    /// copied to `unreadableKey` first, before a later save can replace it.
    private static func read(
        from defaults: UserDefaults,
        key: String
    ) -> (statuses: [AyahRef: MemorizeStatus], schedules: [AyahRef: Schedule], flagged: [AyahRef: Set<Int>]) {
        guard let data = defaults.data(forKey: key) else {
            return ([:], [:], [:])
        }
        let saved = (try? JSONDecoder().decode([SavedEntry].self, from: data)) ?? []
        let entries = saved.compactMap(\.entry)
        if saved.isEmpty ? data != Data("[]".utf8) : entries.count < saved.count {
            defaults.set(data, forKey: unreadableKey)
        }
        var statuses: [AyahRef: MemorizeStatus] = [:]
        var schedules: [AyahRef: Schedule] = [:]
        var flagged: [AyahRef: Set<Int>] = [:]
        for entry in entries {
            let ref = AyahRef(sura: entry.sura, aya: entry.aya)
            statuses[ref] = entry.status
            if let flags = entry.flagged {
                let kept = Set(flags.filter { $0 >= 0 })
                if !kept.isEmpty {
                    flagged[ref] = kept
                }
            }
            if entry.status == .known,
               entry.knownSince != nil || entry.reviewStage != nil || entry.nextReview != nil {
                schedules[ref] = Schedule(
                    knownSince: entry.knownSince,
                    reviewStage: entry.reviewStage,
                    nextReview: entry.nextReview
                )
            }
        }
        return (statuses, schedules, flagged)
    }
}
