import Combine
import Foundation

/// The saved reading plan. Every key starts with "readingPlan." so the whole plan can be
/// included in the iCloud backup by that one prefix.
@MainActor
final class ReadingPlanStore: ObservableObject {
    static let keyPrefix = "readingPlan."
    static let kindKey = "readingPlan.kind"
    static let startDateKey = "readingPlan.startDate"
    static let nextPageKey = "readingPlan.nextPage"
    static let lastDoneDateKey = "readingPlan.lastDoneDate"
    /// Only stored when it is not page 1.
    static let startPageKey = "readingPlan.startPage"
    /// Only stored while "Catch up" is on.
    static let catchUpKey = "readingPlan.catchUp"
    /// Only stored when the reader picked a speed other than steady.
    static let wordsPerMinuteKey = "readingPlan.wordsPerMinute"

    /// With `-FSFixedPhase`, shows a 30 day plan started 3 days ago at page 61, for screenshots.
    static let sampleArgument = "-FSPlanSample"
    /// The throwaway suite used in screenshot mode, so UI tests never touch the real plan.
    static let screenshotSuiteName = "app.fiveskies.readingPlan.screenshots"

    static let shared = ReadingPlanStore.live()

    @Published private(set) var plan: ReadingPlan?

    private let defaults: UserDefaults
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        plan = Self.read(from: defaults)
        restoreObserver = RestoreObserver.observe { [weak self] in
            self?.reload()
        }
    }

    /// The real store in the app. In screenshot mode (`-FSFixedPhase`) a throwaway suite,
    /// emptied at launch, holding the sample plan when `-FSPlanSample` is also given.
    static func live(processInfo: ProcessInfo = .processInfo, now: Date = Date(), calendar: Calendar = .current) -> ReadingPlanStore {
        guard LaunchOptions(processInfo: processInfo).fixedPhase != nil,
              let suite = UserDefaults(suiteName: screenshotSuiteName)
        else {
            return ReadingPlanStore()
        }
        suite.removePersistentDomain(forName: screenshotSuiteName)
        let store = ReadingPlanStore(defaults: suite)
        #if DEBUG
        if processInfo.arguments.contains(sampleArgument) {
            store.save(sample(now: now, calendar: calendar))
        }
        #endif
        return store
    }

    #if DEBUG
    /// A 30 day plan that started 3 days ago, with pages 1 to 60 read.
    static func sample(now: Date, calendar: Calendar) -> ReadingPlan {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -3, to: today) ?? today
        return ReadingPlan(kind: .days(30), startDate: start, nextPage: 61, lastDoneDate: nil)
    }
    #endif

    // MARK: - Reading

    func portion(today: Date, calendar: Calendar = .current) -> ClosedRange<Int>? {
        plan?.portion(on: today, calendar: calendar)
    }

    func isDoneToday(_ today: Date, calendar: Calendar = .current) -> Bool {
        plan?.isDone(on: today, calendar: calendar) ?? false
    }

    /// Reads the saved plan again, for example after a restore from backup.
    func reload() {
        let stored = Self.read(from: defaults)
        if stored != plan {
            plan = stored
        }
    }

    // MARK: - Changes

    /// Starts a new plan at page 1. The reading speed is kept.
    func start(_ kind: ReadingPlanKind, today: Date) {
        var fresh = ReadingPlan(kind: kind, startDate: today, nextPage: 1, lastDoneDate: nil)
        fresh.wordsPerMinute = wordsPerMinute
        save(fresh)
    }

    /// The reader's speed in words a minute, with or without a plan.
    var wordsPerMinute: Int {
        Self.readWordsPerMinute(from: defaults)
    }

    /// Changes the reading speed. A minutes plan takes the new speed from the next portion.
    func setWordsPerMinute(_ value: Int) {
        let speed = max(5, min(300, value))
        if speed == ReadingPace.steady {
            defaults.removeObject(forKey: Self.wordsPerMinuteKey)
        } else {
            defaults.set(speed, forKey: Self.wordsPerMinuteKey)
        }
        if var current = plan {
            current.wordsPerMinute = speed
            save(current)
        } else {
            objectWillChange.send()
        }
    }

    /// On: keeps the end day and spreads what is left over the days up to it.
    /// Off: back to the plan's own daily pace.
    func setCatchUp(_ isOn: Bool) {
        guard var current = plan, current.kind.hasEndDay, current.catchUp != isOn else { return }
        current.catchUp = isOn
        save(current)
    }

    /// Keeps the plan's own daily pace and moves the end day to where that pace leads.
    /// Returns false when the plan has no end day or is finished.
    @discardableResult
    func moveEndDate(today: Date, calendar: Calendar = .current) -> Bool {
        guard let current = plan, let schedule = current.schedule(on: today, calendar: calendar) else { return false }
        change(to: .endDate(schedule.projectedDay.value), today: today)
        return true
    }

    /// Switches to another plan and keeps the pages read. The rest is spread from today.
    func change(to kind: ReadingPlanKind, today: Date) {
        guard var current = plan else {
            start(kind, today: today)
            return
        }
        current.kind = kind
        current.startDate = today
        current.startPage = min(ReadingPlanMath.pageCount, max(1, current.nextPage))
        current.catchUp = false
        save(current)
    }

    /// Moves past today's pages. Once a day; returns false when already done today or finished.
    @discardableResult
    func markTodayDone(today: Date, calendar: Calendar = .current) -> Bool {
        guard var current = plan,
              !current.isDone(on: today, calendar: calendar),
              let range = current.portion(on: today, calendar: calendar)
        else { return false }
        current.nextPage = min(ReadingPlanMath.finishedPage, range.upperBound + 1)
        current.lastDoneDate = today
        save(current)
        return true
    }

    /// Reads the whole Quran again with the same kind of plan, from today.
    func startAgain(today: Date) {
        let kind = plan?.kind ?? .days(30)
        start(kind, today: today)
    }

    /// Removes the plan.
    func remove() {
        for key in [Self.kindKey, Self.startDateKey, Self.nextPageKey, Self.lastDoneDateKey,
                    Self.startPageKey, Self.catchUpKey] {
            defaults.removeObject(forKey: key)
        }
        plan = nil
    }

    // MARK: - Storage

    private func save(_ newPlan: ReadingPlan) {
        defaults.set(newPlan.kind.storageValue, forKey: Self.kindKey)
        defaults.set(newPlan.startDate.timeIntervalSince1970, forKey: Self.startDateKey)
        defaults.set(newPlan.nextPage, forKey: Self.nextPageKey)
        if let done = newPlan.lastDoneDate {
            defaults.set(done.timeIntervalSince1970, forKey: Self.lastDoneDateKey)
        } else {
            defaults.removeObject(forKey: Self.lastDoneDateKey)
        }
        if newPlan.startPage > 1 {
            defaults.set(newPlan.startPage, forKey: Self.startPageKey)
        } else {
            defaults.removeObject(forKey: Self.startPageKey)
        }
        if newPlan.catchUp {
            defaults.set(true, forKey: Self.catchUpKey)
        } else {
            defaults.removeObject(forKey: Self.catchUpKey)
        }
        plan = newPlan
    }

    private static func read(from defaults: UserDefaults) -> ReadingPlan? {
        guard let raw = defaults.string(forKey: kindKey),
              let kind = ReadingPlanKind(storageValue: raw),
              defaults.object(forKey: startDateKey) != nil
        else { return nil }
        let start = Date(timeIntervalSince1970: defaults.double(forKey: startDateKey))
        let storedPage = defaults.object(forKey: nextPageKey) == nil ? 1 : defaults.integer(forKey: nextPageKey)
        let nextPage = min(ReadingPlanMath.finishedPage, max(1, storedPage))
        let lastDone = defaults.object(forKey: lastDoneDateKey) == nil
            ? nil
            : Date(timeIntervalSince1970: defaults.double(forKey: lastDoneDateKey))
        var stored = ReadingPlan(kind: kind, startDate: start, nextPage: nextPage, lastDoneDate: lastDone)
        let startPage = defaults.object(forKey: startPageKey) == nil ? 1 : defaults.integer(forKey: startPageKey)
        stored.startPage = min(ReadingPlanMath.pageCount, max(1, startPage))
        stored.catchUp = defaults.bool(forKey: catchUpKey)
        stored.wordsPerMinute = readWordsPerMinute(from: defaults)
        return stored
    }

    private static func readWordsPerMinute(from defaults: UserDefaults) -> Int {
        guard defaults.object(forKey: wordsPerMinuteKey) != nil else { return ReadingPace.steady }
        return max(5, min(300, defaults.integer(forKey: wordsPerMinuteKey)))
    }
}
