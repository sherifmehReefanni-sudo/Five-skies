import Foundation

/// How one day looks in the week strip and the month grid. Nothing here marks a day as failed:
/// a day with no reading is simply open.
enum ReadingDayState: Equatable, Sendable {
    /// The day's reading was finished.
    case read
    /// No reading, and the week's one rest day covers it, so the streak carries on.
    case rest
    /// No reading. Shown plainly, with no warning colour.
    case open
    /// Today, not read yet.
    case today
    /// A day that has not come yet.
    case upcoming
}

struct ReadingDayCell: Equatable, Identifiable, Sendable {
    let day: DayStamp
    let state: ReadingDayState

    var id: Int { day.value }
}

/// One month as a grid of weeks. `leadingBlanks` empty cells come before day 1.
struct ReadingMonthGrid: Equatable, Sendable {
    let year: Int
    let month: Int
    let leadingBlanks: Int
    let cells: [ReadingDayCell]

    var readCount: Int {
        cells.filter { $0.state == .read }.count
    }

    var restCount: Int {
        cells.filter { $0.state == .rest }.count
    }
}

/// The streak numbers shown to the reader.
struct ReadingStreakSummary: Equatable, Sendable {
    /// Days read in the streak that is still going; 0 when there is none.
    let current: Int
    /// The longest streak so far, in days read.
    let best: Int
    /// True when today's reading is already done.
    let readToday: Bool
    /// True when the streak is being held by a rest day right now.
    let isRestingNow: Bool
}

/// Streaks that are honest and kind. Only days that were read are counted. One day with no
/// reading in any seven days is a rest day: it adds nothing to the count and does not end the
/// streak. Two open days in a row, or a second open day within seven days, start a new streak.
enum ReadingStreak {
    /// A rest day can be used again this many days after the last one.
    static let restSpacing = 7

    /// A run of days read, joined across single rest days.
    struct Run: Equatable {
        var first: Int
        var last: Int
        /// Days read. Rest days are not counted.
        var count: Int
        /// The rest days inside the run, as day ordinals.
        var rests: [Int]

        func canRest(on ordinal: Int) -> Bool {
            guard let latest = rests.last else { return true }
            return ordinal - latest >= ReadingStreak.restSpacing
        }
    }

    /// Splits the days read into runs, oldest first.
    static func runs(_ days: Set<DayStamp>) -> [Run] {
        let ordinals = days.map { $0.ordinal }.sorted()
        guard let first = ordinals.first else { return [] }
        var all: [Run] = []
        var run = Run(first: first, last: first, count: 1, rests: [])
        for ordinal in ordinals.dropFirst() {
            let gap = ordinal - run.last
            if gap == 1 {
                run.last = ordinal
                run.count += 1
            } else if gap == 2, run.canRest(on: run.last + 1) {
                run.rests.append(run.last + 1)
                run.last = ordinal
                run.count += 1
            } else {
                all.append(run)
                run = Run(first: ordinal, last: ordinal, count: 1, rests: [])
            }
        }
        all.append(run)
        return all
    }

    /// The run that is still going on `today`, with yesterday added as a rest day when that is
    /// what keeps it going. Nil when there is no streak now.
    static func liveRun(_ days: Set<DayStamp>, today: DayStamp) -> Run? {
        guard var run = runs(days).last else { return nil }
        let behind = today.ordinal - run.last
        if behind <= 1 {
            // Read today or yesterday (or, after a flight west, on a day still ahead).
            return run
        }
        if behind == 2, run.canRest(on: today.ordinal - 1) {
            run.rests.append(today.ordinal - 1)
            return run
        }
        return nil
    }

    static func summary(days: Set<DayStamp>, today: DayStamp) -> ReadingStreakSummary {
        let all = runs(days)
        let live = liveRun(days, today: today)
        let best = all.map { $0.count }.max() ?? 0
        let resting = live.map { $0.rests.last == today.ordinal - 1 && $0.last < today.ordinal - 1 } ?? false
        return ReadingStreakSummary(
            current: live?.count ?? 0,
            best: max(best, live?.count ?? 0),
            readToday: days.contains(today),
            isRestingNow: resting
        )
    }

    /// Every rest day so far, as day ordinals.
    static func restDays(_ days: Set<DayStamp>, today: DayStamp) -> Set<Int> {
        var rests = Set(runs(days).flatMap { $0.rests })
        if let live = liveRun(days, today: today) {
            rests.formUnion(live.rests)
        }
        return rests
    }

    static func state(of day: DayStamp, days: Set<DayStamp>, rests: Set<Int>, today: DayStamp) -> ReadingDayState {
        if days.contains(day) { return .read }
        if day == today { return .today }
        if day > today { return .upcoming }
        return rests.contains(day.ordinal) ? .rest : .open
    }

    /// The seven days of the week that holds `today`. `firstWeekday` is 1 for Sunday to 7 for Saturday.
    static func week(containing today: DayStamp, firstWeekday: Int, days: Set<DayStamp>) -> [ReadingDayCell] {
        let rests = restDays(days, today: today)
        let offset = (today.weekday - firstWeekday + 7) % 7
        let start = today.adding(days: -offset)
        return (0..<7).map { index in
            let day = start.adding(days: index)
            return ReadingDayCell(day: day, state: state(of: day, days: days, rests: rests, today: today))
        }
    }

    /// Days read in the week that holds `today`.
    static func readThisWeek(today: DayStamp, firstWeekday: Int, days: Set<DayStamp>) -> Int {
        week(containing: today, firstWeekday: firstWeekday, days: days).filter { $0.state == .read }.count
    }

    /// The grid for one month.
    static func month(year: Int, month: Int, firstWeekday: Int, days: Set<DayStamp>, today: DayStamp) -> ReadingMonthGrid {
        let first = DayStamp(year: year, month: month, day: 1)
        let next = month == 12 ? DayStamp(year: year + 1, month: 1, day: 1) : DayStamp(year: year, month: month + 1, day: 1)
        let length = max(1, next.ordinal - first.ordinal)
        let rests = restDays(days, today: today)
        let cells: [ReadingDayCell] = (0..<length).map { index in
            let day = first.adding(days: index)
            return ReadingDayCell(day: day, state: state(of: day, days: days, rests: rests, today: today))
        }
        return ReadingMonthGrid(
            year: year,
            month: month,
            leadingBlanks: (first.weekday - firstWeekday + 7) % 7,
            cells: cells
        )
    }
}

/// The streak's words, kept apart so tests can check them.
enum ReadingStreakText {
    static func days(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }

    /// "3 of 7 days this week".
    static func week(_ count: Int) -> String {
        "\(count) of 7 days this week"
    }

    static let restNote = "One rest day a week keeps your streak going."
    static let restingNow = "Yesterday was your rest day. Your streak is still going."

    static func accessibility(_ state: ReadingDayState) -> String {
        switch state {
        case .read: return "Read"
        case .rest: return "Rest day"
        case .open: return "No reading"
        case .today: return "Today, not read yet"
        case .upcoming: return "Not yet"
        }
    }
}
