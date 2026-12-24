import Foundation

/// The five daily prayers. Also used to name the five skies on the Today screen.
enum Prayer: String, CaseIterable, Codable, Identifiable {
    case fajr
    case dhuhr
    case asr
    case maghrib
    case isha

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fajr: return "Fajr"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Maghrib"
        case .isha: return "Isha"
        }
    }

    /// The plain label shown next to the name for people new to Islam (plan N2).
    var plainLabel: String {
        switch self {
        case .fajr: return "the dawn prayer"
        case .dhuhr: return "the midday prayer"
        case .asr: return "the afternoon prayer"
        case .maghrib: return "the sunset prayer"
        case .isha: return "the night prayer"
        }
    }
}

/// The next prayer and the moment it begins.
struct UpcomingPrayer: Equatable {
    let prayer: Prayer
    let time: Date
}

/// One prayer day: it runs from its Fajr to the next Fajr (`tomorrowFajr`).
/// Maghrib and Isha belong to the day whose sunset they follow, also when the clock has
/// already passed midnight (far northern summers).
struct PrayerDay: Equatable {
    let fajr: Date
    let sunrise: Date
    let dhuhr: Date
    let asr: Date
    let maghrib: Date
    let isha: Date
    let tomorrowFajr: Date

    /// The sunset sky starts this long before Maghrib.
    static let sunsetLeadTime: TimeInterval = 45 * 60

    func time(of prayer: Prayer) -> Date {
        switch prayer {
        case .fajr: return fajr
        case .dhuhr: return dhuhr
        case .asr: return asr
        case .maghrib: return maghrib
        case .isha: return isha
        }
    }

    /// True while a prayer of the previous prayer day is still ahead at `date`: the clock is
    /// past midnight and before the new day's Fajr, but the previous day's Isha has not begun.
    static func previousDayIsOpen(at date: Date, calendarDay: PrayerDay, previousDay: PrayerDay) -> Bool {
        date < calendarDay.fajr && date < previousDay.isha
    }

    /// The prayer day to show at `date`: the previous day while its Isha is still ahead,
    /// otherwise the day of the calendar date.
    static func inEffect(at date: Date, calendarDay: PrayerDay, previousDay: PrayerDay?) -> PrayerDay {
        if let previousDay = previousDay,
           previousDayIsOpen(at: date, calendarDay: calendarDay, previousDay: previousDay) {
            return previousDay
        }
        return calendarDay
    }

    /// The first prayer that starts strictly after `date`, rolling over to tomorrow's Fajr after Isha.
    func nextPrayer(after date: Date) -> UpcomingPrayer {
        for prayer in Prayer.allCases where time(of: prayer) > date {
            return UpcomingPrayer(prayer: prayer, time: time(of: prayer))
        }
        return UpcomingPrayer(prayer: .fajr, time: tomorrowFajr)
    }

    /// Which of the five skies applies at `date`.
    func skyPhase(at date: Date) -> Prayer {
        if date < fajr { return .isha }
        if date < sunrise { return .fajr }
        if date < asr { return .dhuhr }
        if date < sunsetStart { return .asr }
        if date < isha { return .maghrib }
        return .isha
    }

    /// The next moment `skyPhase(at:)` changes, or can change.
    func skyChange(after date: Date) -> Date {
        [fajr, sunrise, asr, sunsetStart, isha].first(where: { $0 > date }) ?? tomorrowFajr
    }

    /// The day the tile is about at `date`. An evening that has run past the phone's midnight is still
    /// the day before: until Fajr, and also while Maghrib waits for a late Isha. Where the times are
    /// those of a place far away, only the phone's own midnight counts.
    func trackedDate(at date: Date, calendar: Calendar = .current) -> Date {
        let evening = date < fajr ? maghrib.addingTimeInterval(-86_400) : maghrib
        return date > evening && !calendar.isDate(date, inSameDayAs: evening) ? evening : date
    }

    /// The day a mark on `prayer` belongs to. Between midnight and Fajr only Isha is last evening's; the
    /// other times on the page are those of the day that has begun.
    func markDate(for prayer: Prayer, at date: Date, calendar: Calendar = .current) -> Date {
        date < fajr && prayer != .isha ? date : trackedDate(at: date, calendar: calendar)
    }

    /// The prayer whose time has begun at `date`, or nil between sunrise and Dhuhr when none has.
    /// Before Fajr this is the previous night's Isha.
    func currentPrayer(at date: Date) -> Prayer? {
        if date < fajr { return .isha }
        if date < sunrise { return .fajr }
        if date < dhuhr { return nil }
        if date < asr { return .dhuhr }
        if date < maghrib { return .asr }
        if date < isha { return .maghrib }
        return .isha
    }

    /// The name of the current period for the "Now:" line: a prayer name, or "Morning".
    func currentPeriodName(at date: Date) -> String {
        currentPrayer(at: date)?.displayName ?? "Morning"
    }

    /// The time window in which `skyPhase(at:)` returns `phase` (Isha runs to tomorrow's Fajr).
    func window(for phase: Prayer) -> DateInterval {
        switch phase {
        case .fajr: return interval(fajr, sunrise)
        case .dhuhr: return interval(sunrise, asr)
        case .asr: return interval(asr, sunsetStart)
        case .maghrib: return interval(sunsetStart, isha)
        case .isha: return interval(isha, tomorrowFajr)
        }
    }

    /// The middle of the window for `phase`.
    func midpoint(of phase: Prayer) -> Date {
        let span = window(for: phase)
        return span.start.addingTimeInterval(span.duration / 2)
    }

    private var sunsetStart: Date {
        maghrib.addingTimeInterval(-Self.sunsetLeadTime)
    }

    private func interval(_ start: Date, _ end: Date) -> DateInterval {
        DateInterval(start: start, end: max(start, end))
    }
}

/// How Fajr and Isha are worked out where the sky may not get dark enough for the method's
/// angle (high latitudes in summer). This is a method choice, so it is a setting.
/// Stored by raw value under `storageKey`, like the other prayer settings.
enum HighLatitudeSetting: String, Codable, CaseIterable, Identifiable {
    case automatic
    case middleOfNight
    case seventhOfNight
    case twilightAngle
    /// Shown as "None": the method's angle and nothing else.
    case angleOnly

    static let storageKey = "settings.highLatitudeRule"
    static let defaultSetting = HighLatitudeSetting.automatic
    /// Above this latitude Automatic falls back to a seventh of the night; at or below it,
    /// to the middle of the night.
    static let automaticSeventhLatitude: Double = 48

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .middleOfNight: return "Middle of the night"
        case .seventhOfNight: return "One seventh of the night"
        case .twilightAngle: return "Angle based twilight portion"
        case .angleOnly: return "None"
        }
    }

    /// One plain line for the settings row.
    var summary: String {
        switch self {
        case .automatic:
            return "Uses your method's angle on every night the sun reaches it. On other nights, uses one seventh of the night above 48 degrees of latitude."
        case .middleOfNight:
            return "Fajr is never before the middle of the night and Isha is never after it."
        case .seventhOfNight:
            return "Fajr is never more than a seventh of the night before sunrise. Isha is never more than a seventh of the night after sunset. This applies all year."
        case .twilightAngle:
            return "Limits Fajr and Isha to a share of the night worked out from your method's angles."
        case .angleOnly:
            return "Uses your method's angle only. On nights the sun does not reach it, no times are shown."
        }
    }

    /// The stored choice, or Automatic.
    static func stored(in defaults: UserDefaults) -> HighLatitudeSetting {
        defaults.string(forKey: storageKey).flatMap(HighLatitudeSetting.init(rawValue:)) ?? defaultSetting
    }
}

/// What to do on days when the sun does not rise or does not set. Off unless the user picks it.
enum PolarFallback: String, Codable, CaseIterable, Identifiable {
    case off
    case nearestLatitude

    static let storageKey = "settings.polarFallback"
    static let defaultSetting = PolarFallback.off
    /// The latitude used for the fallback: the nearest one where times exist all year.
    static let latitude: Double = 48.5

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Show no times"
        case .nearestLatitude: return "Use times for latitude 48.5 on my longitude"
        }
    }

    /// The stored choice, or off.
    static func stored(in defaults: UserDefaults) -> PolarFallback {
        defaults.string(forKey: storageKey).flatMap(PolarFallback.init(rawValue:)) ?? defaultSetting
    }
}

/// Why prayer times cannot be worked out from the sun at a place on a day.
enum PrayerTimesUnavailable: String, Equatable {
    case sunDoesNotSet
    case sunDoesNotRise
    /// Only with the high latitude setting "None": the sky does not reach the method's angle.
    case twilightDoesNotEnd
    case notCalculable

    /// The line a screen shows in place of blank times.
    var message: String {
        switch self {
        case .sunDoesNotSet:
            return "The sun does not set here today. Prayer times cannot be calculated from the sun; follow your local mosque or the nearest city with normal days."
        case .sunDoesNotRise:
            return "The sun does not rise here today. Prayer times cannot be calculated from the sun; follow your local mosque or the nearest city with normal days."
        case .twilightDoesNotEnd:
            return "The sky does not get dark enough here tonight for your method's Fajr and Isha angle. Choose a high latitude rule in settings, or follow your local mosque."
        case .notCalculable:
            return "Prayer times cannot be calculated from the sun here today. Follow your local mosque or the nearest city with normal days."
        }
    }
}

/// A prayer day, or the reason there is none.
struct PrayerDayOutcome: Equatable {
    /// The times, or nil when they cannot be worked out and no fallback was chosen.
    let day: PrayerDay?
    /// Why the sun gives no times at the place itself; nil on a normal day.
    let reason: PrayerTimesUnavailable?
    /// Set when `day` was worked out at this latitude (same longitude) instead of the place
    /// itself, because the user chose `PolarFallback.nearestLatitude`. The screen must say so.
    let substituteLatitude: Double?

    /// The line a screen shows with substitute times, or nil when the times are the place's own.
    var substituteNote: String? {
        guard let latitude = substituteLatitude else { return nil }
        let degrees = String(format: "%.1f", abs(latitude))
        let side = latitude < 0 ? "south" : "north"
        return "These times are for latitude \(degrees) \(side) on your longitude, not for this place."
    }
}
