import Foundation

/// One calendar day, with no time and no time zone: the day the reader's own clock showed.
/// A day read in one city stays that day after a flight, because only the date is kept.
struct DayStamp: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The local date of `date` in the calendar's time zone, read as a Gregorian date.
    /// The day changes at local midnight, so a 23 or 25 hour day is still one day.
    init(date: Date, calendar: Calendar) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// From a stored number such as 20261203. Nil when it is not a real date.
    init?(value: Int) {
        let candidate = DayStamp(year: value / 10_000, month: (value / 100) % 100, day: value % 100)
        guard value > 0, candidate.month >= 1, candidate.month <= 12, candidate.day >= 1,
              DayStamp(ordinal: candidate.ordinal) == candidate
        else { return nil }
        self = candidate
    }

    /// From a count of days since Jan 1, 1970.
    init(ordinal: Int) {
        let z = ordinal + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shifted = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shifted + 2) / 5 + 1
        let month = shifted < 10 ? shifted + 3 : shifted - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        self.init(year: year, month: month, day: day)
    }

    /// 20261203 for Dec 3, 2026. Sorts the same way the days do.
    var value: Int {
        year * 10_000 + month * 100 + day
    }

    /// Days since Jan 1, 1970, so two days can be subtracted.
    var ordinal: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let shifted = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * shifted + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// 1 for Sunday to 7 for Saturday, as `Calendar` counts them.
    var weekday: Int {
        // Jan 1, 1970 was a Thursday.
        ((ordinal % 7) + 7 + 4) % 7 + 1
    }

    func adding(days: Int) -> DayStamp {
        DayStamp(ordinal: ordinal + days)
    }

    /// Noon on this day in the calendar's time zone, for date pickers and formatting.
    func date(in calendar: Calendar) -> Date? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    /// "3 Dec 2026" or the like, in the reader's own language and date order.
    var mediumText: String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(secondsFromGMT: 0) ?? gregorian.timeZone
        guard let date = gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else {
            return String(value)
        }
        let formatter = DateFormatter()
        formatter.calendar = gregorian
        formatter.timeZone = gregorian.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    static func < (lhs: DayStamp, rhs: DayStamp) -> Bool {
        lhs.value < rhs.value
    }
}
