import Foundation

/// Every school-dependent definition behind the extra times, in one file.
///
/// FABLE CHECKPOINT: these follow common practice. Schools differ on when the discouraged
/// windows begin and end, when Duha starts and when Isha ends. They must be signed off by a
/// scholar before the day view ships to anyone but Reef. Screens that show them carry
/// `DayDefinitions.commonPracticeNote`.
enum DayDefinitions {
    /// Minutes after sunrise during which voluntary prayer is discouraged (the sun rising).
    static let afterSunriseMinutes: Double = 15
    /// Minutes before Dhuhr during which voluntary prayer is discouraged (the sun at its height).
    static let beforeDhuhrMinutes: Double = 5
    /// Minutes before Maghrib during which voluntary prayer is discouraged (the sun setting).
    static let beforeMaghribMinutes: Double = 15

    /// Shown wherever these definitions are used.
    static let commonPracticeNote = "Common practice. Check with your local mosque."

    /// Shown under the discouraged windows, so nobody reads "Sun setting" as a reason to
    /// leave today's Asr. Fable wording, Nov 27, 2026; on the scholar sign-off list.
    static let discouragedNote = "These times are about voluntary prayers. If you have not prayed today's Asr, pray it before Maghrib."

    /// Shown under the "Isha ends at" choice. Fable wording, Nov 27, 2026; on the sign-off list.
    static let ishaEndNote = "Schools differ. Many hold that the preferred time for Isha ends at the middle of the night and that it can still be prayed until Fajr."
}

/// The three times of day when voluntary prayer is discouraged.
enum DiscouragedKind: String, CaseIterable, Identifiable {
    case sunrise
    case zenith
    case sunset

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sunrise: return "Sun rising"
        case .zenith: return "Sun at its height"
        case .sunset: return "Sun setting"
        }
    }
}

struct DiscouragedPeriod: Equatable, Identifiable {
    let kind: DiscouragedKind
    let interval: DateInterval

    var id: String { kind.rawValue }
}

/// One day's five prayers plus the extra times worked out from them.
/// The night times are for the night that follows this day: its Maghrib to the next Fajr.
/// No astronomy is done here.
struct DaySchedule: Equatable {
    let day: PrayerDay
    let duha: DateInterval
    let discouraged: [DiscouragedPeriod]
    let middleOfNight: Date
    let lastThirdOfNight: Date

    /// Suhur ends when Fajr begins.
    var suhurEnds: Date { day.fajr }
    /// Iftar is at Maghrib.
    var iftar: Date { day.maghrib }

    /// When `prayer` may be prayed: from its start to the next boundary.
    /// Fajr ends at sunrise; Dhuhr at Asr; Asr at Maghrib; Maghrib at Isha;
    /// Isha at the middle of the night or at the next Fajr, by `ishaEnd`.
    func window(of prayer: Prayer, ishaEnd: IshaEndRule) -> DateInterval {
        switch prayer {
        case .fajr: return Self.interval(day.fajr, day.sunrise)
        case .dhuhr: return Self.interval(day.dhuhr, day.asr)
        case .asr: return Self.interval(day.asr, day.maghrib)
        case .maghrib: return Self.interval(day.maghrib, day.isha)
        case .isha:
            switch ishaEnd {
            case .middleOfNight: return Self.interval(day.isha, middleOfNight)
            case .fajr: return Self.interval(day.isha, day.tomorrowFajr)
            }
        }
    }

    /// Builds the extras from a day and its night times using the offsets in `DayDefinitions`.
    static func make(day: PrayerDay, middleOfNight: Date, lastThirdOfNight: Date) -> DaySchedule {
        let afterSunrise = day.sunrise.addingTimeInterval(DayDefinitions.afterSunriseMinutes * 60)
        let beforeDhuhr = day.dhuhr.addingTimeInterval(-DayDefinitions.beforeDhuhrMinutes * 60)
        let beforeMaghrib = day.maghrib.addingTimeInterval(-DayDefinitions.beforeMaghribMinutes * 60)
        return DaySchedule(
            day: day,
            duha: interval(afterSunrise, beforeDhuhr),
            discouraged: [
                DiscouragedPeriod(kind: .sunrise, interval: interval(day.sunrise, afterSunrise)),
                DiscouragedPeriod(kind: .zenith, interval: interval(beforeDhuhr, day.dhuhr)),
                DiscouragedPeriod(kind: .sunset, interval: interval(beforeMaghrib, day.maghrib))
            ],
            middleOfNight: middleOfNight,
            lastThirdOfNight: lastThirdOfNight
        )
    }

    /// Builds the schedule with the night times worked out from the day itself: the middle
    /// and the start of the last third of the time from Maghrib to the next Fajr, each rounded
    /// to the nearest minute.
    static func make(day: PrayerDay) -> DaySchedule {
        let night = day.tomorrowFajr.timeIntervalSince(day.maghrib)
        return make(
            day: day,
            middleOfNight: nearestMinute(day.maghrib.addingTimeInterval(night / 2)),
            lastThirdOfNight: nearestMinute(day.maghrib.addingTimeInterval(night * 2 / 3))
        )
    }

    private static func nearestMinute(_ date: Date) -> Date {
        let seconds = date.timeIntervalSince1970.rounded(.down)
        return Date(timeIntervalSince1970: (seconds / 60).rounded() * 60)
    }

    private static func interval(_ start: Date, _ end: Date) -> DateInterval {
        DateInterval(start: start, end: max(start, end))
    }
}

extension PrayerTimesService {
    /// The full schedule for the prayer day in effect at `date` in the place's own time zone
    /// (see `prayerDay(for:on:)`), or nil where there are no times (polar day or polar night
    /// without the fallback).
    func daySchedule(for place: Place, on date: Date) -> DaySchedule? {
        guard let day = prayerDay(for: place, on: date) else { return nil }
        return DaySchedule.make(day: day)
    }

    /// The schedules matching `prayerDays(for:from:count:)`, for planning alerts.
    func daySchedules(for place: Place, from date: Date, count: Int) -> [DaySchedule] {
        prayerDays(for: place, from: date, count: count).map { DaySchedule.make(day: $0) }
    }
}
