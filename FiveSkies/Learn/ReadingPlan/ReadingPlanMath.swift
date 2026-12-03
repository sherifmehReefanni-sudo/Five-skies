import Foundation

/// How a reading plan is paced: finish in a set number of days or by a chosen day, a set
/// number of pages or minutes a day, or a juz a week.
enum ReadingPlanKind: Hashable, Sendable {
    case days(Int)
    case pace(pagesPerDay: Int)
    /// About this many minutes of reading a day, at the reader's own speed.
    case minutes(Int)
    /// This many juz a week, spread evenly over the seven days.
    case juzPerWeek(Int)
    /// Finish by this day, kept as a `DayStamp` value such as 20270301.
    case endDate(Int)

    /// The day plans offered: 30, 60 and 365 days.
    static let dayChoices = [30, 60, 365]
    /// The paces offered, in pages a day.
    static let paceChoices = [1, 2, 5, 10, 20]
    static let defaultPace = 5
    /// The minutes a day offered.
    static let minuteChoices = [5, 10, 15, 20, 30]
    static let defaultMinutes = 10

    /// "days:30" or "pace:5", as stored in UserDefaults.
    var storageValue: String {
        switch self {
        case .days(let count):
            return "days:\(count)"
        case .pace(let pagesPerDay):
            return "pace:\(pagesPerDay)"
        case .minutes(let minutes):
            return "minutes:\(minutes)"
        case .juzPerWeek(let count):
            return "juz:\(count)"
        case .endDate(let value):
            return "until:\(value)"
        }
    }

    init?(storageValue: String) {
        let parts = storageValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let number = Int(parts[1]), number > 0 else { return nil }
        switch String(parts[0]) {
        case "days":
            self = .days(number)
        case "pace":
            self = .pace(pagesPerDay: number)
        case "minutes":
            self = .minutes(number)
        case "juz":
            self = .juzPerWeek(number)
        case "until":
            guard DayStamp(value: number) != nil else { return nil }
            self = .endDate(number)
        default:
            return nil
        }
    }

    /// "Finish in 30 days", "Finish in a year" or "5 pages a day".
    var title: String {
        switch self {
        case .days(let count):
            return count == 365 ? "Finish in a year" : "Finish in \(count) days"
        case .pace(let pagesPerDay):
            return pagesPerDay == 1 ? "A page a day" : ReadingPlanText.pagesPerDay(pagesPerDay)
        case .minutes(let minutes):
            return ReadingPlanText.minutesPerDay(minutes)
        case .juzPerWeek(let count):
            return count == 1 ? "One juz a week" : "\(count) juz a week"
        case .endDate(let value):
            guard let day = DayStamp(value: value) else { return "Finish by a day you choose" }
            return "Finish by \(day.mediumText)"
        }
    }

    /// True for plans that aim at an end day, so a late start can be caught up or moved.
    var hasEndDay: Bool {
        switch self {
        case .days, .endDate:
            return true
        case .pace, .minutes, .juzPerWeek:
            return false
        }
    }
}

/// How fast the reader reads, in words a minute. Only used to turn pages into minutes.
enum ReadingPace {
    static let slow = 25
    static let steady = 40
    static let quick = 60
    static let choices = [slow, steady, quick]
    /// Words on an average page of the bundled text: 82,459 words over 604 pages.
    static let averageWordsPerPage = 137

    static func title(_ wordsPerMinute: Int) -> String {
        switch wordsPerMinute {
        case ..<33: return "Slow"
        case 33..<50: return "Steady"
        default: return "Quick"
        }
    }

    /// Whole minutes for a number of words, at least one.
    static func minutes(words: Int, wordsPerMinute: Int) -> Int {
        let speed = max(1, wordsPerMinute)
        return max(1, Int((Double(max(0, words)) / Double(speed)).rounded()))
    }

    /// Pages that fit in `minutes` at this speed, at least one.
    static func pages(minutes: Int, wordsPerMinute: Int) -> Int {
        let words = Double(max(1, minutes) * max(1, wordsPerMinute))
        return max(1, Int((words / Double(averageWordsPerPage)).rounded()))
    }
}

/// Where each juz starts in the 604 pages. The numbers are the page that holds the first ayah
/// of each juz in the bundled Tanzil metadata; a unit test checks them against that file.
struct ReadingPlanLayout: Equatable, Sendable {
    /// The page holding the first ayah of each juz, juz 1 first.
    let juzStartPages: [Int]

    static let madina = ReadingPlanLayout(juzStartPages: [
        1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
        201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
        402, 422, 442, 462, 482, 502, 522, 542, 562, 582
    ])

    /// The juz (1 based) a page belongs to. A page shared by two juz counts for the later one.
    func juz(forPage page: Int) -> Int {
        var found = 1
        for (offset, start) in juzStartPages.enumerated() where start <= page {
            found = offset + 1
        }
        return found
    }

    /// The last page that belongs to a juz.
    func lastPage(ofJuz juz: Int) -> Int {
        guard juz >= 1, juz < juzStartPages.count else { return ReadingPlanMath.pageCount }
        return max(firstPage(ofJuz: juz), juzStartPages[juz] - 1)
    }

    func firstPage(ofJuz juz: Int) -> Int {
        guard juz >= 1, juz <= juzStartPages.count else { return 1 }
        return juzStartPages[juz - 1]
    }
}

/// The arithmetic of a reading plan. Pages are the 604 pages of the Madina mushaf, from the
/// bundled Tanzil metadata. Nothing here knows about missed days: what is left is simply
/// spread over the days that are left.
enum ReadingPlanMath {
    static let pageCount = 604
    /// The value of the next page once the whole Quran has been read.
    static let finishedPage = pageCount + 1

    /// Whole calendar days from the start day to today; 0 on the start day.
    /// Counts calendar dates, so a 23 or 25 hour day still counts as one day.
    static func dayIndex(from start: Date, to today: Date, calendar: Calendar) -> Int {
        let from = calendar.dateComponents([.year, .month, .day], from: start)
        let to = calendar.dateComponents([.year, .month, .day], from: today)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    /// Today's pages, or nil once the whole Quran has been read.
    /// For a day plan: the pages left divided by the days left including today, rounded up,
    /// at least one page. The plan ends `count` days after the start day; on its last day or
    /// later, everything left is today's portion. For a pace plan: that many pages a day.
    /// For a minutes plan: the pages that fit in those minutes at the reader's speed.
    /// For a juz a week: a seventh of the juz being read, and never past the end of that juz.
    /// Never goes past page 604. This is the plain spread; `ReadingPlan.portion` keeps it gentle.
    static func todaysPortion(
        nextPage: Int,
        kind: ReadingPlanKind,
        startDate: Date,
        today: Date,
        calendar: Calendar,
        wordsPerMinute: Int = ReadingPace.steady,
        layout: ReadingPlanLayout = .madina
    ) -> ClosedRange<Int>? {
        let first = max(1, nextPage)
        guard first <= pageCount else { return nil }
        let remaining = pageCount - first + 1
        var limit = pageCount
        let count: Int
        switch kind {
        case .days, .endDate:
            let total = totalDays(kind: kind, startDate: startDate, calendar: calendar) ?? 1
            let elapsed = max(0, dayIndex(from: startDate, to: today, calendar: calendar))
            let daysLeft = max(1, total - elapsed)
            count = (remaining + daysLeft - 1) / daysLeft
        case .pace(let pagesPerDay):
            count = pagesPerDay
        case .minutes(let minutes):
            count = ReadingPace.pages(minutes: minutes, wordsPerMinute: wordsPerMinute)
        case .juzPerWeek(let perWeek):
            let juz = layout.juz(forPage: first)
            let juzPages = layout.lastPage(ofJuz: juz) - layout.firstPage(ofJuz: juz) + 1
            count = (max(1, juzPages) * max(1, perWeek) + 6) / 7
            limit = layout.lastPage(ofJuz: juz)
        }
        let last = min(limit, first + max(1, count) - 1)
        return first...max(first, last)
    }

    /// The number of days a plan with an end day runs, counting its first and last day.
    /// Nil for plans with no end day.
    static func totalDays(kind: ReadingPlanKind, startDate: Date, calendar: Calendar) -> Int? {
        switch kind {
        case .days(let total):
            return max(1, total)
        case .endDate(let value):
            guard let end = DayStamp(value: value) else { return 1 }
            let start = DayStamp(date: startDate, calendar: calendar)
            return max(1, end.ordinal - start.ordinal + 1)
        case .pace, .minutes, .juzPerWeek:
            return nil
        }
    }

    /// The pages a day a fresh day plan asks for, rounded up: 21 for 30 days.
    static func pagesPerDay(forDays days: Int) -> Int {
        let total = max(1, days)
        return (pageCount + total - 1) / total
    }

    /// Pages read so far, 0...604.
    static func pagesRead(nextPage: Int) -> Int {
        min(pageCount, max(0, nextPage - 1))
    }

    /// Share of the Quran read so far, 0...1.
    static func fraction(nextPage: Int) -> Double {
        Double(pagesRead(nextPage: nextPage)) / Double(pageCount)
    }
}

/// The plan's words, kept apart so tests can check them.
enum ReadingPlanText {
    static let makePlan = "Make a reading plan"
    static let doneForToday = "Done for today"
    static let finished = "You finished the whole Quran"

    /// "pages 12 to 31", or "page 604" for a single page.
    static func pages(_ range: ClosedRange<Int>) -> String {
        if range.lowerBound == range.upperBound {
            return "page \(range.lowerBound)"
        }
        return "pages \(range.lowerBound) to \(range.upperBound)"
    }

    /// "Today: pages 12 to 31".
    static func todayLine(_ range: ClosedRange<Int>) -> String {
        "Today: \(pages(range))"
    }

    /// "1 page a day" or "5 pages a day".
    static func pagesPerDay(_ count: Int) -> String {
        count == 1 ? "1 page a day" : "\(count) pages a day"
    }

    /// "10 minutes a day".
    static func minutesPerDay(_ count: Int) -> String {
        count == 1 ? "1 minute a day" : "\(count) minutes a day"
    }

    /// The one line for the Learn tab.
    static func summary(plan: ReadingPlan?, today: Date, calendar: Calendar) -> String {
        guard let plan else { return makePlan }
        if plan.isFinished { return finished }
        if plan.isDone(on: today, calendar: calendar) { return doneForToday }
        guard let range = plan.portion(on: today, calendar: calendar) else { return finished }
        return todayLine(range)
    }
}

/// A saved reading plan.
struct ReadingPlan: Equatable, Sendable {
    var kind: ReadingPlanKind
    /// The day the plan (or its latest change) started.
    var startDate: Date
    /// The next page to read, 1...605; 605 means the whole Quran has been read.
    var nextPage: Int
    /// When "I read today's portion" was last tapped.
    var lastDoneDate: Date?
    /// The page this plan (or its latest change) started from.
    var startPage: Int = 1
    /// True after "Catch up": the pages left are spread up to the end day, so portions grow.
    var catchUp: Bool = false
    /// The reader's speed, for minutes plans and time estimates.
    var wordsPerMinute: Int = ReadingPace.steady

    var isFinished: Bool {
        nextPage > ReadingPlanMath.pageCount
    }

    var pagesRead: Int {
        ReadingPlanMath.pagesRead(nextPage: nextPage)
    }

    /// Today's pages. Days that were skipped never make a portion bigger than the plan's own
    /// daily pace: the end day slips instead, unless the reader chose to catch up.
    func portion(on today: Date, calendar: Calendar) -> ClosedRange<Int>? {
        guard let spread = spreadPortion(on: today, calendar: calendar) else { return nil }
        guard let base = basePace(calendar: calendar) else { return spread }
        if catchUp, let end = endDay(calendar: calendar), DayStamp(date: today, calendar: calendar) <= end {
            return spread
        }
        let last = min(spread.upperBound, spread.lowerBound + base - 1)
        return spread.lowerBound...last
    }

    /// What is left spread evenly up to the end day, with no cap.
    func spreadPortion(on today: Date, calendar: Calendar) -> ClosedRange<Int>? {
        ReadingPlanMath.todaysPortion(
            nextPage: nextPage,
            kind: kind,
            startDate: startDate,
            today: today,
            calendar: calendar,
            wordsPerMinute: wordsPerMinute
        )
    }

    /// The pages a day this plan asked for on its first day. Nil for plans with no end day.
    func basePace(calendar: Calendar) -> Int? {
        guard let total = ReadingPlanMath.totalDays(kind: kind, startDate: startDate, calendar: calendar) else {
            return nil
        }
        let first = min(ReadingPlanMath.pageCount, max(1, startPage))
        let pages = ReadingPlanMath.pageCount - first + 1
        return max(1, (pages + total - 1) / total)
    }

    /// The last day of a plan with an end day.
    func endDay(calendar: Calendar) -> DayStamp? {
        guard let total = ReadingPlanMath.totalDays(kind: kind, startDate: startDate, calendar: calendar) else {
            return nil
        }
        return DayStamp(date: startDate, calendar: calendar).adding(days: total - 1)
    }

    /// Where the plan stands against its end day. Nil for plans with no end day and once finished.
    func schedule(on today: Date, calendar: Calendar) -> ReadingPlanSchedule? {
        guard !isFinished,
              let base = basePace(calendar: calendar),
              let end = endDay(calendar: calendar)
        else { return nil }
        let todayStamp = DayStamp(date: today, calendar: calendar)
        let remaining = ReadingPlanMath.pageCount - max(1, nextPage) + 1
        let daysNeeded = (remaining + base - 1) / base
        let firstOpenDay = isDone(on: today, calendar: calendar) ? todayStamp.adding(days: 1) : todayStamp
        let projected = firstOpenDay.adding(days: max(1, daysNeeded) - 1)
        let catchingUp = catchUp && todayStamp <= end
        let spreadCount = spreadPortion(on: today, calendar: calendar).map { $0.count } ?? base
        return ReadingPlanSchedule(
            endDay: end,
            projectedDay: catchingUp ? min(projected, end) : projected,
            canCatchUp: !catchingUp && todayStamp < end,
            catchUpPages: spreadCount,
            basePages: base
        )
    }

    func isDone(on today: Date, calendar: Calendar) -> Bool {
        guard let lastDoneDate else { return false }
        return calendar.isDate(lastDoneDate, inSameDayAs: today)
    }
}

/// How a plan with an end day is doing. Never a judgement: just two dates and two choices.
struct ReadingPlanSchedule: Equatable, Sendable {
    /// The day the plan aims to finish.
    let endDay: DayStamp
    /// The day it would finish at its own daily pace, counting from today.
    let projectedDay: DayStamp
    /// True while there are still days before the end day to spread the rest over.
    let canCatchUp: Bool
    /// The pages a day that catching up would ask for.
    let catchUpPages: Int
    /// The plan's own pages a day.
    let basePages: Int

    /// True when the plan's own pace now ends after the end day, so a choice can be offered.
    var runsPastEndDay: Bool {
        projectedDay > endDay
    }
}
