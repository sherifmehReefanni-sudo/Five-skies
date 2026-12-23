import Foundation

// The pure rules behind Memorize: the review schedule, word hiding, the daily session plan,
// the session length, progress counts and the streak. No views, no storage, no text of the
// Quran. Every date comes in from the caller, so tests can fix "now".

/// How the reader marks their own recitation.
enum HifzGrade: String, CaseIterable, Identifiable, Sendable {
    case notYet
    case almost
    case knewIt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notYet: return "Not yet"
        case .almost: return "Almost"
        case .knewIt: return "Knew it"
        }
    }
}

/// When a known ayah comes back. One short list of gaps, shown to the reader as it is:
/// 1, 3, 7, 14, 30, then 60 days. "Knew it" moves one step on, "Almost" keeps the same gap,
/// "Not yet" goes back to 1 day. Dates are calendar days (`MemorizeReview.day`).
enum HifzSchedule {
    /// Days until the next review, by stage.
    static let intervals = [1, 3, 7, 14, 30, 60]

    static var lastStage: Int { intervals.count - 1 }

    /// One line for the screens, built from the list above so the two never drift apart.
    static var explanation: String {
        let days = intervals.map { String($0) }
        let head = days.dropLast().joined(separator: ", ")
        let tail = days.last ?? ""
        return "Known ayahs come back after \(head) and \(tail) days. \"Not yet\" brings one back tomorrow."
    }

    static func interval(forStage stage: Int) -> Int {
        intervals[min(max(stage, 0), lastStage)]
    }

    /// The stage after an answer at `stage`.
    static func stage(after stage: Int, grade: HifzGrade) -> Int {
        let current = min(max(stage, 0), lastStage)
        switch grade {
        case .knewIt: return min(current + 1, lastStage)
        case .almost: return current
        case .notYet: return 0
        }
    }

    /// The review after one answered on `date` at `stage`.
    static func next(stage: Int, grade: HifzGrade, from date: Date, calendar: Calendar) -> (stage: Int, date: Date) {
        let newStage = self.stage(after: stage, grade: grade)
        return (stage: newStage, date: MemorizeReview.day(interval(forStage: newStage), after: date, calendar: calendar))
    }
}

/// How much of an ayah is covered while reciting. Whole words only: a word is either drawn or
/// covered, never cut, and the stored string is never changed.
enum HifzHideLevel: Int, CaseIterable, Identifiable, Sendable {
    case showAll = 0
    case everySecond = 1
    case firstWordOnly = 2
    case hideAll = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .showAll: return "All"
        case .everySecond: return "Half"
        case .firstWordOnly: return "First"
        case .hideAll: return "None"
        }
    }

    /// The longer name, for VoiceOver and the line under the picker.
    var detail: String {
        switch self {
        case .showAll: return "All words shown"
        case .everySecond: return "Every second word hidden"
        case .firstWordOnly: return "Only the first word shown"
        case .hideAll: return "All words hidden"
        }
    }

    /// The next harder level, or nil at the last one.
    var harder: HifzHideLevel? {
        HifzHideLevel(rawValue: rawValue + 1)
    }

    /// The word indexes (0 based) covered at this level for an ayah of `wordCount` words.
    /// An ayah of one word is covered whole at every level but "All": showing "half" of it or its
    /// first word would show all of it.
    func hiddenWords(wordCount: Int) -> Set<Int> {
        guard wordCount > 0 else { return [] }
        if wordCount == 1, self != .showAll { return [0] }
        switch self {
        case .showAll:
            return []
        case .everySecond:
            return Set((0..<wordCount).filter { $0 % 2 == 1 })
        case .firstWordOnly:
            return Set(1..<wordCount)
        case .hideAll:
            return Set(0..<wordCount)
        }
    }
}

/// How long one daily session lasts: by the clock or by a number of ayahs.
/// The clock is only read between steps; nothing ticks and nothing cuts an ayah short.
enum HifzSessionLength: String, CaseIterable, Identifiable, Sendable {
    case minutes5
    case minutes10
    case minutes20
    case ayahs3
    case ayahs5
    case ayahs10

    static let storageKey = "hifz.sessionLength"
    static let fallback = HifzSessionLength.minutes10

    var id: String { rawValue }

    var minutes: Int? {
        switch self {
        case .minutes5: return 5
        case .minutes10: return 10
        case .minutes20: return 20
        case .ayahs3, .ayahs5, .ayahs10: return nil
        }
    }

    var ayahs: Int? {
        switch self {
        case .ayahs3: return 3
        case .ayahs5: return 5
        case .ayahs10: return 10
        case .minutes5, .minutes10, .minutes20: return nil
        }
    }

    var title: String {
        if let minutes { return "\(minutes) minutes" }
        if let ayahs { return "\(ayahs) ayahs" }
        return ""
    }

    /// The most new ayahs one session will ever line up.
    var mostNewAyahs: Int {
        if let ayahs { return ayahs }
        switch self {
        case .minutes5: return 2
        case .minutes10: return 4
        default: return 8
        }
    }

    /// Whether another ayah may start after `done` are finished. The first always may.
    func allowsAnother(done: Int, startedAt: Date, now: Date) -> Bool {
        if done <= 0 { return true }
        if let ayahs { return done < ayahs }
        if let minutes { return now.timeIntervalSince(startedAt) < Double(minutes) * 60 }
        return false
    }

    static func stored(_ raw: String?) -> HifzSessionLength {
        raw.flatMap { HifzSessionLength(rawValue: $0) } ?? fallback
    }
}

/// How many times the reciter plays an ayah before the reader's turn.
enum HifzRepeat {
    static let choices = [3, 5, 7, 10]
    static let fallback = 3
    static let storageKey = "hifz.repeatCount"

    static func stored(_ value: Int) -> Int {
        choices.contains(value) ? value : fallback
    }
}

/// One step of a new ayahs session.
enum HifzSessionStep: Equatable, Sendable {
    /// Listen to one ayah, recite it with the words covered step by step, then mark it.
    case learn(Int)
    /// Recite these ayahs joined, in order, with everything covered.
    case chain([Int])

    var ayahs: [Int] {
        switch self {
        case .learn(let ayah): return [ayah]
        case .chain(let list): return list
        }
    }

    var isChain: Bool {
        if case .chain = self { return true }
        return false
    }
}

/// Builds the steps of a new ayahs session. Ayah numbers only.
enum HifzSessionPlan {
    /// The most ayahs joined in one chain, so a chain never grows past a short passage.
    static let longestChain = 5

    /// The next ayahs of a surah that are not known yet, in order, at most `limit`.
    static func newAyahs(ayahCount: Int, known: Set<Int>, limit: Int) -> [Int] {
        guard ayahCount >= 1, limit >= 1 else { return [] }
        var result: [Int] = []
        for ayah in 1...ayahCount where !known.contains(ayah) {
            result.append(ayah)
            if result.count == limit { break }
        }
        return result
    }

    /// The known ayah just before the first new one, so today's work joins yesterday's.
    static func anchor(firstNew: Int?, known: Set<Int>) -> Int? {
        guard let firstNew, firstNew > 1, known.contains(firstNew - 1) else { return nil }
        return firstNew - 1
    }

    /// Learn each new ayah; once two ayahs are in hand, recite them joined before the next:
    /// 1, 2, 1+2, 3, 1+2+3, and so on. With an anchor the first new ayah is joined to it too.
    /// A chain holds only neighbours, and at most `longestChain` of them (the latest ones).
    static func steps(newAyahs: [Int], anchor: Int? = nil, longestChain: Int = HifzSessionPlan.longestChain) -> [HifzSessionStep] {
        var steps: [HifzSessionStep] = []
        var run: [Int] = []
        if let anchor { run.append(anchor) }
        for ayah in newAyahs {
            steps.append(.learn(ayah))
            if let last = run.last, last + 1 != ayah {
                // A gap (an ayah in between is already known): start a new run.
                run = []
            }
            run.append(ayah)
            if run.count >= 2 {
                steps.append(.chain(Array(run.suffix(max(2, longestChain)))))
            }
        }
        return steps
    }

}

/// A calendar day as one number, such as 20261203. Stored for the streak. Always the Gregorian
/// date in the calendar's time zone, so a phone set to another calendar keeps its streak.
enum HifzDay {
    static func key(for date: Date, calendar: Calendar) -> Int {
        DayStamp(date: date, calendar: calendar).value
    }

    /// Years a Gregorian key can have: the app began in 2026.
    private static let years = 2026...2200

    /// Early builds saved the date in the phone's own calendar. Gives the Gregorian key of the same
    /// day, read in `calendar`. A Gregorian key, or one that cannot be read, stays as it is.
    static func gregorian(_ key: Int, calendar: Calendar) -> Int {
        guard !years.contains(key / 10_000) else { return key }
        let parts = DateComponents(year: key / 10_000, month: (key / 100) % 100, day: key % 100, hour: 12)
        guard let date = calendar.date(from: parts) else { return key }
        let stamp = DayStamp(date: date, calendar: calendar)
        return years.contains(stamp.year) ? stamp.value : key
    }
}

/// Days in a row with some memorizing or review. A day without practice does not end the
/// count until it is over, so today never shows as a loss.
enum HifzStreak {
    static func current(days: Set<Int>, today: Date, calendar: Calendar) -> Int {
        var day = calendar.startOfDay(for: today)
        if !days.contains(HifzDay.key(for: day, calendar: calendar)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  days.contains(HifzDay.key(for: yesterday, calendar: calendar))
            else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(HifzDay.key(for: day, calendar: calendar)) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

/// What the progress card shows.
struct HifzProgressSummary: Equatable, Sendable {
    var ayahsKnown = 0
    var ayahsTotal = 0
    var surahsCompleted = 0
    var surahsStarted = 0
    /// Known ayahs in each juz, juz 1 first.
    var juzKnown: [Int] = []
    /// Ayahs in each juz, juz 1 first.
    var juzSizes: [Int] = []
    var streak = 0

    var juzStarted: Int {
        juzKnown.filter { $0 > 0 }.count
    }

    var fraction: Double {
        HifzProgressMath.fraction(known: ayahsKnown, total: ayahsTotal)
    }
}

/// Counting for the progress card and the rings. Numbers in, numbers out.
enum HifzProgressMath {
    static func fraction(known: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(known) / Double(total)))
    }

    /// Known ayahs per surah number.
    static func knownBySura(_ known: [AyahRef]) -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for ref in known {
            counts[ref.sura, default: 0] += 1
        }
        return counts
    }

    /// Surahs whose every ayah is known.
    static func surahsCompleted(knownBySura: [Int: Int], ayahCounts: [Int: Int]) -> Int {
        knownBySura.filter { element in
            guard let total = ayahCounts[element.key], total > 0 else { return false }
            return element.value >= total
        }.count
    }

    /// The size of each juz from where each one starts (0 based ayah indexes over the whole
    /// Quran, rising) and the total ayah count.
    static func juzSizes(startIndexes: [Int], totalAyahs: Int) -> [Int] {
        var sizes: [Int] = []
        for (position, start) in startIndexes.enumerated() {
            let end = position + 1 < startIndexes.count ? startIndexes[position + 1] : totalAyahs
            sizes.append(max(0, end - start))
        }
        return sizes
    }

    /// The juz position (0 based) holding the ayah at `index`: the last start at or below it.
    static func juzPosition(of index: Int, startIndexes: [Int]) -> Int? {
        var low = 0
        var high = startIndexes.count - 1
        var found: Int?
        while low <= high {
            let middle = (low + high) / 2
            if startIndexes[middle] <= index {
                found = middle
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        return found
    }

    /// Known ayahs in each juz.
    static func juzKnown(knownIndexes: [Int], startIndexes: [Int]) -> [Int] {
        var counts = Array(repeating: 0, count: startIndexes.count)
        for index in knownIndexes {
            if let position = juzPosition(of: index, startIndexes: startIndexes) {
                counts[position] += 1
            }
        }
        return counts
    }

    static func summary(
        known: [AyahRef],
        ayahCounts: [Int: Int],
        knownIndexes: [Int],
        juzStartIndexes: [Int],
        streak: Int
    ) -> HifzProgressSummary {
        let bySura = knownBySura(known)
        let total = ayahCounts.values.reduce(0, +)
        return HifzProgressSummary(
            ayahsKnown: known.count,
            ayahsTotal: total,
            surahsCompleted: surahsCompleted(knownBySura: bySura, ayahCounts: ayahCounts),
            surahsStarted: bySura.count,
            juzKnown: juzKnown(knownIndexes: knownIndexes, startIndexes: juzStartIndexes),
            juzSizes: juzSizes(startIndexes: juzStartIndexes, totalAyahs: total),
            streak: streak
        )
    }
}

/// The words of the Memorize screens, kept apart so tests can check them.
enum HifzText {
    static let todayNew = "Today: new ayahs"
    static let todayReview = "Today: review"

    static func newLine(suraName: String?, ayahs: [Int]) -> String {
        guard let suraName else { return "Choose a surah below to begin" }
        guard let first = ayahs.first, let last = ayahs.last else {
            return "\(suraName) is complete. Choose the next surah below."
        }
        return first == last ? "\(suraName), ayah \(first)" : "\(suraName), from ayah \(first)"
    }

    static func chainTitle(_ ayahs: [Int]) -> String {
        guard let first = ayahs.first, let last = ayahs.last, first != last else {
            return "Recite the ayah"
        }
        return "Join ayahs \(first) to \(last)"
    }

    static func streak(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    static func hiddenLabel(hidden: Int, of total: Int) -> String {
        hidden >= total ? "Ayah text hidden" : "Ayah text, \(hidden) of \(total) words hidden"
    }
}
