import Combine
import Foundation

/// The days on which the day's reading was finished. Only dates are kept, as numbers such as
/// 20261203, so a day stays the same day when the phone changes time zone.
/// Every key starts with "dailyReading." so the backup can include it by that one prefix.
@MainActor
final class ReadingHistoryStore: ObservableObject {
    static let keyPrefix = "dailyReading."
    static let daysKey = "dailyReading.days"
    /// The throwaway suite used in screenshot mode, so UI tests never touch the real history.
    static let screenshotSuiteName = "app.fiveskies.dailyReading.screenshots"
    /// With `-FSFixedPhase`, fills in a sample of recent days, for screenshots.
    static let sampleArgument = "-FSPlanSample"
    /// About three years. Older days are dropped when a new one is added.
    static let keptDays = 1100

    static let shared = ReadingHistoryStore.live()

    @Published private(set) var days: Set<DayStamp>

    private let defaults: UserDefaults
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        days = Self.read(from: defaults)
        restoreObserver = RestoreObserver.observe { [weak self] in
            self?.reload()
        }
    }

    /// The real store in the app. In screenshot mode (`-FSFixedPhase`) a throwaway suite,
    /// emptied at launch, holding sample days when `-FSPlanSample` is also given.
    static func live(processInfo: ProcessInfo = .processInfo, now: Date = Date(), calendar: Calendar = .current) -> ReadingHistoryStore {
        guard LaunchOptions(processInfo: processInfo).fixedPhase != nil,
              let suite = UserDefaults(suiteName: screenshotSuiteName)
        else {
            return ReadingHistoryStore()
        }
        suite.removePersistentDomain(forName: screenshotSuiteName)
        let store = ReadingHistoryStore(defaults: suite)
        #if DEBUG
        if processInfo.arguments.contains(sampleArgument) {
            for day in sample(today: DayStamp(date: now, calendar: calendar)) {
                store.add(day)
            }
        }
        #endif
        return store
    }

    #if DEBUG
    /// Seven of the eight days before today, with one rest day among them.
    static func sample(today: DayStamp) -> [DayStamp] {
        [1, 2, 3, 5, 6, 7, 8].map { today.adding(days: -$0) }
    }
    #endif

    func contains(_ day: DayStamp) -> Bool {
        days.contains(day)
    }

    /// Notes that the day's reading was finished on `day`.
    func add(_ day: DayStamp) {
        guard !days.contains(day) else { return }
        var next = days
        next.insert(day)
        let oldest = day.ordinal - Self.keptDays
        next = next.filter { $0.ordinal >= oldest }
        days = next
        save()
    }

    /// Takes a day back, for an undo.
    func remove(_ day: DayStamp) {
        guard days.contains(day) else { return }
        days.remove(day)
        save()
    }

    /// Reads the saved days again, for example after a restore from backup.
    func reload() {
        let stored = Self.read(from: defaults)
        if stored != days {
            days = stored
        }
    }

    private func save() {
        defaults.set(days.map { $0.value }.sorted(), forKey: Self.daysKey)
    }

    private static func read(from defaults: UserDefaults) -> Set<DayStamp> {
        guard let values = defaults.array(forKey: daysKey) as? [Int] else { return [] }
        return Set(values.compactMap { DayStamp(value: $0) })
    }
}
