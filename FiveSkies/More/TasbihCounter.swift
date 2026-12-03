import Foundation

/// The three tasbih phrases, shown in Latin transliteration.
enum TasbihPhrase: String, CaseIterable, Identifiable {
    case subhanAllah = "SubhanAllah"
    case alhamdulillah = "Alhamdulillah"
    case allahuAkbar = "Allahu Akbar"

    var id: String { rawValue }
    var title: String { rawValue }
}

/// Pure counting logic for the tasbih: counts up to the target, then starts a new round.
struct TasbihCounter: Equatable {
    static let targets = [33, 99, 100]
    static let defaultTarget = 33

    var count: Int
    var target: Int
    var rounds: Int

    init(count: Int = 0, target: Int = TasbihCounter.defaultTarget, rounds: Int = 0) {
        self.target = TasbihCounter.targets.contains(target) ? target : TasbihCounter.defaultTarget
        self.count = min(max(0, count), self.target)
        self.rounds = max(0, rounds)
    }

    /// How far around the ring the count is, from 0 to 1.
    var progress: Double {
        target > 0 ? min(Double(count) / Double(target), 1) : 0
    }

    /// Counts one. After the target is reached, the next tap starts a new round at 1.
    /// Reaching the target adds one completed round.
    mutating func increment() {
        if count >= target {
            count = 1
        } else {
            count += 1
        }
        if count == target {
            rounds += 1
        }
    }

    /// Clears the count and the completed rounds.
    mutating func reset() {
        count = 0
        rounds = 0
    }

    /// Changes the target; a count already past the new target starts over.
    mutating func setTarget(_ newTarget: Int) {
        guard TasbihCounter.targets.contains(newTarget) else { return }
        target = newTarget
        if count > newTarget {
            count = 0
        }
    }

    // MARK: - Custom target

    /// A target the user types in must be inside this range.
    static let customRange = 1...10_000

    /// `value` if it is a usable custom target, otherwise nil.
    static func validCustomTarget(_ value: Int) -> Int? {
        customRange.contains(value) ? value : nil
    }

    /// Reads a typed custom target. Only whole numbers inside `customRange` are accepted.
    static func parseCustomTarget(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 6, let value = Int(trimmed) else { return nil }
        return validCustomTarget(value)
    }

    /// The same as the plain init, but `target` may also be the user's saved custom target.
    init(count: Int, target: Int, rounds: Int, customTarget: Int) {
        let custom = TasbihCounter.validCustomTarget(customTarget)
        let allowed = TasbihCounter.targets.contains(target) || custom == target
        let resolved = allowed ? target : TasbihCounter.defaultTarget
        self.target = resolved
        self.count = min(max(0, count), resolved)
        self.rounds = max(0, rounds)
    }

    /// Whether the target is one the user typed in rather than one of the fixed ones.
    var hasCustomTarget: Bool {
        !TasbihCounter.targets.contains(target)
    }

    /// Changes the target to a typed value; a count already past it starts over.
    /// Values outside `customRange` are ignored.
    mutating func setCustomTarget(_ newTarget: Int) {
        guard let value = TasbihCounter.validCustomTarget(newTarget) else { return }
        target = value
        if count > value {
            count = 0
        }
    }
}

/// One day in the tasbih history.
struct TasbihHistoryRow: Equatable, Identifiable {
    /// "yyyy-MM-dd".
    let key: String
    let date: Date
    let total: Int

    var id: String { key }
}

/// Pure helpers for the tasbih history list, over the daily totals the Tasbih already saves.
enum TasbihHistory {
    /// The days with a count in the `days` days ending today, newest first.
    static func rows(totals: DhikrTotals, today: Date, days: Int, counter: GoalCounter) -> [TasbihHistoryRow] {
        counter.lastDays(days, endingOn: today).reversed().compactMap { date in
            let key = counter.dayKey(for: date)
            let total = totals.total(on: key)
            return total > 0 ? TasbihHistoryRow(key: key, date: date, total: total) : nil
        }
    }

    /// The largest single day in `rows`, or 0 when empty.
    static func best(_ rows: [TasbihHistoryRow]) -> Int {
        rows.map(\.total).max() ?? 0
    }

    /// "1 count" or "250 counts".
    static func countText(_ count: Int) -> String {
        count == 1 ? "1 count" : "\(count) counts"
    }
}
