import Adhan
import Foundation

/// Calculates prayer times with the Adhan library (adhan-swift 1.5.0), then applies the fixes
/// that library version needs:
/// - the calendar date is the one in the place's own time zone, also across the date line;
/// - Asr is solved again with the Sun's declination at local noon (`SolarPosition`);
/// - the high latitude rule is the user's choice (`HighLatitudeSetting`);
/// - Umm al-Qura Isha is 120 minutes after Maghrib in Ramadan;
/// - polar day and polar night give a reason instead of nothing.
/// A prayer day runs from Fajr to the next Fajr, so an Isha after midnight stays with its day.
struct PrayerTimesService {
    var method: CalculationMethod
    var madhab: Madhab
    var timeZone: TimeZone
    /// The user's high latitude choice. Automatic keeps the method's angle wherever it exists.
    var highLatitude: HighLatitudeSetting = HighLatitudeSetting.defaultSetting
    /// What to do in polar day and polar night. Off unless the user chose the fallback.
    var polarFallback: PolarFallback = PolarFallback.defaultSetting
    /// The user's Hijri date adjustment in days (`AppSettings.hijriAdjustment`), used only to
    /// decide whether a day is in Ramadan for the Umm al-Qura Isha.
    var hijriAdjustment: Int = 0

    /// Minutes between Maghrib and Isha in the Umm al-Qura method outside Ramadan.
    static let ummAlQuraIshaMinutes = 90
    /// Minutes between Maghrib and Isha in the Umm al-Qura method during Ramadan.
    static let ummAlQuraRamadanIshaMinutes = 120
    /// Ramadan is the ninth month of the Hijri year.
    static let ramadanMonth = 9

    init(
        method: CalculationMethod = .northAmerica,
        madhab: Madhab = .shafi,
        timeZone: TimeZone = .current
    ) {
        self.method = method
        self.madhab = madhab
        self.timeZone = timeZone
    }

    /// The same service using the user's chosen calculation method and Asr rule.
    func applying(method: PrayerCalculationMethod, asrRule: AsrRule) -> PrayerTimesService {
        var copy = self
        copy.method = method.adhanMethod
        copy.madhab = asrRule.madhab
        return copy
    }

    /// The same service using the user's high latitude choices.
    func applying(highLatitude: HighLatitudeSetting, polarFallback: PolarFallback) -> PrayerTimesService {
        var copy = self
        copy.highLatitude = highLatitude
        copy.polarFallback = polarFallback
        return copy
    }

    /// The same service using the user's Hijri date adjustment.
    func applying(hijriAdjustment: Int) -> PrayerTimesService {
        var copy = self
        copy.hijriAdjustment = hijriAdjustment
        return copy
    }

    /// The same service computing days in `zone`.
    func inTimeZone(_ zone: TimeZone) -> PrayerTimesService {
        var copy = self
        copy.timeZone = zone
        return copy
    }

    var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: - The prayer day in effect

    /// The prayer day in effect at `date` in the place's own time zone: the day of the calendar
    /// date there, or the previous day while its Isha is still ahead (Isha after midnight).
    func prayerDay(for place: Place, on date: Date) -> PrayerDay? {
        prayerDayOutcome(for: place, on: date).day
    }

    /// The prayer day in effect at `date` in `timeZone`. See `prayerDay(for:on:)`.
    func prayerDay(at coordinate: Coordinate, on date: Date) -> PrayerDay? {
        prayerDayOutcome(at: coordinate, on: date).day
    }

    /// The prayer day in effect at `date`, or the reason there is none (polar day, polar night).
    func prayerDayOutcome(for place: Place, on date: Date) -> PrayerDayOutcome {
        inTimeZone(place.timeZone).prayerDayOutcome(at: place.coordinate, on: date)
    }

    /// The prayer day in effect at `date` in `timeZone`, or the reason there is none.
    func prayerDayOutcome(at coordinate: Coordinate, on date: Date) -> PrayerDayOutcome {
        let today = calendarDayOutcome(at: coordinate, on: date)
        // Only the small hours can still belong to the previous prayer day.
        guard let day = today.day, date < day.fajr,
              let dayBefore = localCalendar.date(byAdding: .day, value: -1, to: date)
        else {
            return today
        }
        let earlier = calendarDayOutcome(at: coordinate, on: dayBefore)
        if let previous = earlier.day,
           PrayerDay.previousDayIsOpen(at: date, calendarDay: day, previousDay: previous) {
            return earlier
        }
        return today
    }

    /// The prayer days to plan alerts for: `count` calendar days in the place's zone starting
    /// with the one containing `date`, with the previous day first while its Isha is still ahead.
    func prayerDays(for place: Place, from date: Date, count: Int) -> [PrayerDay] {
        guard count > 0 else { return [] }
        let local = inTimeZone(place.timeZone)
        let calendar = local.localCalendar
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let noon = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)) else {
            return []
        }
        var days: [PrayerDay] = []
        let today = local.calendarDayOutcome(at: place.coordinate, on: noon).day
        if let open = local.prayerDay(at: place.coordinate, on: date), let today = today, open != today {
            days.append(open)
        }
        for offset in 0..<count {
            guard let next = calendar.date(byAdding: .day, value: offset, to: noon) else { continue }
            if offset == 0 {
                if let today = today {
                    days.append(today)
                }
            } else if let day = local.calendarDayOutcome(at: place.coordinate, on: next).day {
                days.append(day)
            }
        }
        return days
    }

    // MARK: - One calendar day

    /// The prayer day of the calendar date containing `date` in `timeZone`, whatever the hour.
    /// Timetables use this; screens that show "now" use `prayerDayOutcome`.
    func calendarDayOutcome(at coordinate: Coordinate, on date: Date) -> PrayerDayOutcome {
        let calendar = localCalendar
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let noon = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)),
              let nextNoon = calendar.date(byAdding: .day, value: 1, to: noon)
        else {
            return PrayerDayOutcome(day: nil, reason: .notCalculable, substituteLatitude: nil)
        }

        let own = ownDay(at: coordinate, noon: noon, nextNoon: nextNoon, calendar: calendar)
        if let day = own.day {
            return PrayerDayOutcome(day: day, reason: nil, substituteLatitude: nil)
        }
        let reason = own.reason ?? .notCalculable
        // The labelled fallback: only when the user chose it, and only for a missing sunrise or sunset.
        if polarFallback == .nearestLatitude,
           reason != .twilightDoesNotEnd,
           abs(coordinate.latitude) > PolarFallback.latitude {
            let latitude = coordinate.latitude < 0 ? -PolarFallback.latitude : PolarFallback.latitude
            let substitute = Coordinate(latitude: latitude, longitude: coordinate.longitude)
            if let day = ownDay(at: substitute, noon: noon, nextNoon: nextNoon, calendar: calendar).day {
                return PrayerDayOutcome(day: day, reason: reason, substituteLatitude: latitude)
            }
        }
        return PrayerDayOutcome(day: nil, reason: reason, substituteLatitude: nil)
    }

    /// The calculation library's own answer for the calendar date containing `date`, with none
    /// of this file's fixes. Kept so tests can prove exactly what the fixes change.
    func libraryPrayerDay(for place: Place, on date: Date) -> PrayerDay? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = place.timeZone
        var parameters = method.params
        parameters.madhab = madhab
        let coordinates = Coordinates(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let nextDate = calendar.date(byAdding: .day, value: 1, to: date),
              let today = PrayerTimes(coordinates: coordinates, date: components, calculationParameters: parameters),
              let tomorrow = PrayerTimes(
                  coordinates: coordinates,
                  date: calendar.dateComponents([.year, .month, .day], from: nextDate),
                  calculationParameters: parameters
              )
        else {
            return nil
        }
        return PrayerDay(
            fajr: today.fajr,
            sunrise: today.sunrise,
            dhuhr: today.dhuhr,
            asr: today.asr,
            maghrib: today.maghrib,
            isha: today.isha,
            tomorrowFajr: tomorrow.fajr
        )
    }

    /// Asr for the calendar date containing `date`, before rounding to the minute (the method's
    /// own minutes are added). For tests that compare with an independent calculation.
    func unroundedAsr(for place: Place, on date: Date) -> Date? {
        let local = inTimeZone(place.timeZone)
        let calendar = local.localCalendar
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let noon = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)) else {
            return nil
        }
        let parameters = local.libraryParameters()
        guard let aligned = local.alignedTimes(at: place.coordinate, noon: noon, calendar: calendar, parameters: parameters) else {
            return nil
        }
        return local.asrInstant(library: aligned.times, at: place.coordinate, date: aligned.date, parameters: parameters)
    }

    // MARK: - Private

    /// The six times of one calendar day after the fixes.
    private struct CalendarDayTimes {
        var fajr: Date
        var sunrise: Date
        var dhuhr: Date
        var asr: Date
        var maghrib: Date
        var isha: Date
        /// The sky does not reach the method's Fajr angle before this day's sunrise.
        var fajrAngleMissing = false
        /// The sky does not reach the method's Isha angle after this day's sunset.
        var ishaAngleMissing = false
    }

    /// The Moonsighting Committee method has its own seasonal rule for Fajr and Isha.
    /// The library ignores the high latitude rule for it, and so does this file.
    private var methodHasOwnTwilightRule: Bool {
        method == .moonsightingCommittee
    }

    /// The library parameters for the user's method, Asr rule and high latitude choice.
    private func libraryParameters() -> CalculationParameters {
        var parameters = method.params
        parameters.madhab = madhab
        if !methodHasOwnTwilightRule {
            switch highLatitude {
            case .automatic, .middleOfNight, .angleOnly:
                // With this rule the library keeps the angle time whenever it exists.
                parameters.highLatitudeRule = .middleOfTheNight
            case .seventhOfNight:
                parameters.highLatitudeRule = .seventhOfTheNight
            case .twilightAngle:
                parameters.highLatitudeRule = .twilightAngle
            }
        }
        return parameters
    }

    /// Today's times and tomorrow's Fajr at `coordinate` itself, or the reason there are none.
    private func ownDay(
        at coordinate: Coordinate,
        noon: Date,
        nextNoon: Date,
        calendar: Calendar
    ) -> (day: PrayerDay?, reason: PrayerTimesUnavailable?) {
        guard let today = calendarDayTimes(at: coordinate, noon: noon, calendar: calendar, solveAsr: true),
              let tomorrow = calendarDayTimes(at: coordinate, noon: nextNoon, calendar: calendar, solveAsr: false)
        else {
            let reason = SolarPosition.polarReason(latitude: coordinate.latitude, noon: noon, nextNoon: nextNoon)
            return (nil, reason)
        }
        if highLatitude == .angleOnly,
           today.fajrAngleMissing || today.ishaAngleMissing || tomorrow.fajrAngleMissing {
            return (nil, .twilightDoesNotEnd)
        }
        let day = PrayerDay(
            fajr: today.fajr,
            sunrise: today.sunrise,
            dhuhr: today.dhuhr,
            asr: today.asr,
            maghrib: today.maghrib,
            isha: today.isha,
            tomorrowFajr: tomorrow.fajr
        )
        return (day, nil)
    }

    /// The fixed times for the calendar day whose local noon is `noon`, or nil where the
    /// library has none (no sunrise or no sunset).
    private func calendarDayTimes(
        at coordinate: Coordinate,
        noon: Date,
        calendar: Calendar,
        solveAsr: Bool
    ) -> CalendarDayTimes? {
        let parameters = libraryParameters()
        guard let aligned = alignedTimes(at: coordinate, noon: noon, calendar: calendar, parameters: parameters) else {
            return nil
        }
        let library = aligned.times
        var result = CalendarDayTimes(
            fajr: library.fajr,
            sunrise: library.sunrise,
            dhuhr: library.dhuhr,
            asr: library.asr,
            maghrib: library.maghrib,
            isha: library.isha
        )

        if solveAsr, let instant = asrInstant(library: library, at: coordinate, date: aligned.date, parameters: parameters) {
            result.asr = Self.roundedToMinute(instant, parameters: parameters)
        }

        if !methodHasOwnTwilightRule, highLatitude == .automatic || highLatitude == .angleOnly {
            // The Sun is lowest about twelve hours either side of noon.
            let nightBefore = library.dhuhr.addingTimeInterval(-12 * 3600)
            let nightAfter = library.dhuhr.addingTimeInterval(12 * 3600)
            let fajrReached = SolarPosition.sunGoesBelow(
                -parameters.fajrAngle, latitude: coordinate.latitude, around: nightBefore
            )
            let ishaReached = parameters.ishaInterval > 0 || SolarPosition.sunGoesBelow(
                -parameters.ishaAngle, latitude: coordinate.latitude, around: nightAfter
            )
            result.fajrAngleMissing = !fajrReached
            result.ishaAngleMissing = !ishaReached
            if highLatitude == .automatic,
               abs(coordinate.latitude) > HighLatitudeSetting.automaticSeventhLatitude,
               !(fajrReached && ishaReached) {
                var capped = parameters
                capped.highLatitudeRule = .seventhOfTheNight
                let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
                if let seventh = PrayerTimes(coordinates: coordinates, date: aligned.date, calculationParameters: capped) {
                    if !fajrReached {
                        result.fajr = seventh.fajr
                    }
                    if !ishaReached {
                        result.isha = seventh.isha
                    }
                }
            }
        }

        if method == .ummAlQura,
           parameters.ishaInterval == Self.ummAlQuraIshaMinutes,
           isRamadan(noon: noon, calendar: calendar) {
            let extra = Self.ummAlQuraRamadanIshaMinutes - Self.ummAlQuraIshaMinutes
            result.isha = result.isha.addingTimeInterval(Double(extra) * 60)
        }
        return result
    }

    /// The library's times for the calendar day of `noon` in the place's zone, with the date
    /// handed to the library. The library labels a day by the UTC date of its solar noon; where
    /// the zone and the longitude sit on opposite sides of the date line (Samoa, Tonga,
    /// Kiritimati) that is the neighbouring local day, so the request is moved by a day.
    private func alignedTimes(
        at coordinate: Coordinate,
        noon: Date,
        calendar: Calendar,
        parameters: CalculationParameters
    ) -> (times: PrayerTimes, date: DateComponents)? {
        let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? timeZone
        let wanted = calendar.dateComponents([.year, .month, .day], from: noon)
        guard let wantedLabel = utc.date(from: wanted) else { return nil }

        var asked = wanted
        for _ in 0..<3 {
            guard let times = PrayerTimes(coordinates: coordinates, date: asked, calculationParameters: parameters) else {
                return nil
            }
            let got = calendar.dateComponents([.year, .month, .day], from: times.dhuhr)
            guard let gotLabel = utc.date(from: got), let askedLabel = utc.date(from: asked) else { return nil }
            let offBy = Int((wantedLabel.timeIntervalSince(gotLabel) / 86_400).rounded())
            if offBy == 0 {
                return (times, asked)
            }
            guard let moved = utc.date(byAdding: .day, value: offBy, to: askedLabel) else { return nil }
            asked = utc.dateComponents([.year, .month, .day], from: moved)
        }
        return nil
    }

    /// Asr solved with the Sun's declination at local noon, plus the method's own minutes,
    /// not rounded. Nil when it cannot be solved; the caller then keeps the library's Asr.
    private func asrInstant(
        library: PrayerTimes,
        at coordinate: Coordinate,
        date: DateComponents,
        parameters: CalculationParameters
    ) -> Date? {
        // The same day without the method's fixed minutes, to learn how many it adds to Asr.
        var plain = CalculationMethod.other.params
        plain.madhab = parameters.madhab
        plain.fajrAngle = parameters.fajrAngle
        plain.ishaAngle = parameters.ishaAngle
        plain.ishaInterval = parameters.ishaInterval
        plain.highLatitudeRule = .middleOfTheNight
        plain.rounding = parameters.rounding
        let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let unadjusted = PrayerTimes(coordinates: coordinates, date: date, calculationParameters: plain) else {
            return nil
        }
        let methodOffset = (library.asr.timeIntervalSince(unadjusted.asr) / 60).rounded() * 60
        guard abs(methodOffset) <= SolarPosition.asrSearchWindow else { return nil }
        guard let instant = SolarPosition.asrInstant(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            shadowFactor: Double(parameters.madhab.rawValue),
            transit: unadjusted.dhuhr,
            near: unadjusted.asr
        ) else {
            return nil
        }
        return instant.addingTimeInterval(methodOffset)
    }

    /// Rounds the way the library does for these parameters: to the nearest minute, up to the
    /// next minute, or not at all. Fractions of a second are dropped first, as in the library.
    private static func roundedToMinute(_ date: Date, parameters: CalculationParameters) -> Date {
        let seconds = date.timeIntervalSince1970.rounded(.down)
        if parameters.rounding == Rounding.none {
            return Date(timeIntervalSince1970: seconds)
        }
        let minutes = parameters.rounding == Rounding.up ? (seconds / 60).rounded(.up) : (seconds / 60).rounded()
        return Date(timeIntervalSince1970: minutes * 60)
    }

    /// Whether the calendar day of `noon` is in Ramadan by the app's Hijri date for the place:
    /// the Umm al-Qura calendar in the place's zone plus the user's adjustment.
    private func isRamadan(noon: Date, calendar: Calendar) -> Bool {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = calendar.timeZone
        let shifted = calendar.date(byAdding: .day, value: hijriAdjustment, to: noon) ?? noon
        return hijri.component(.month, from: shifted) == Self.ramadanMonth
    }
}

/// The Sun's place in the sky from the Astronomical Almanac's low precision formulas (good to
/// about 0.01 degrees from 1950 to 2050). Used only for what adhan-swift 1.5.0 gets wrong or
/// does not report: the Asr shadow at local noon, whether a twilight angle is reached at all,
/// and whether the Sun rises or sets. Everything else comes from the library.
enum SolarPosition {
    /// The Sun's centre at sunrise and sunset, in degrees: refraction plus its radius.
    static let horizonAltitude: Double = -50.0 / 60.0
    /// Asr is searched this many seconds either side of the library's value.
    static let asrSearchWindow: TimeInterval = 30 * 60
    /// 2000-01-01 12:00 UTC in seconds since 1970, the epoch of the formulas.
    static let epoch2000: TimeInterval = 946_728_000

    private static func radians(_ degrees: Double) -> Double {
        degrees * Double.pi / 180
    }

    private static func degrees(_ radians: Double) -> Double {
        radians * 180 / Double.pi
    }

    /// Right ascension, declination and Greenwich sidereal time in degrees at `date`.
    static func sun(at date: Date) -> (rightAscension: Double, declination: Double, siderealTime: Double) {
        let days = (date.timeIntervalSince1970 - epoch2000) / 86_400
        let meanLongitude = 280.460 + 0.9856474 * days
        let anomaly = radians(357.528 + 0.9856003 * days)
        let longitude = radians(meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly))
        let obliquity = radians(23.439 - 0.0000004 * days)
        let rightAscension = degrees(atan2(cos(obliquity) * sin(longitude), cos(longitude)))
        let declination = degrees(asin(sin(obliquity) * sin(longitude)))
        let siderealTime = 280.46061837 + 360.98564736629 * days
        return (rightAscension, declination, siderealTime)
    }

    /// The Sun's declination in degrees at `date`.
    static func declination(at date: Date) -> Double {
        sun(at: date).declination
    }

    /// The Sun's true altitude in degrees at `date` for a place (east longitude is positive).
    static func altitude(at date: Date, latitude: Double, longitude: Double) -> Double {
        let position = sun(at: date)
        let hourAngle = radians(position.siderealTime + longitude - position.rightAscension)
        let phi = radians(latitude)
        let delta = radians(position.declination)
        let sine = sin(phi) * sin(delta) + cos(phi) * cos(delta) * cos(hourAngle)
        return degrees(asin(min(1, max(-1, sine))))
    }

    /// The Sun's altitude at its lowest point of the day, in degrees.
    static func lowestAltitude(latitude: Double, declination: Double) -> Double {
        let phi = radians(latitude)
        let delta = radians(declination)
        return degrees(asin(min(1, max(-1, sin(phi) * sin(delta) - cos(phi) * cos(delta)))))
    }

    /// The Sun's altitude at its highest point of the day, in degrees.
    static func highestAltitude(latitude: Double, declination: Double) -> Double {
        let phi = radians(latitude)
        let delta = radians(declination)
        return degrees(asin(min(1, max(-1, sin(phi) * sin(delta) + cos(phi) * cos(delta)))))
    }

    /// Whether the Sun gets below `altitude` (degrees, negative under the horizon) in the night
    /// around `date`.
    static func sunGoesBelow(_ altitude: Double, latitude: Double, around date: Date) -> Bool {
        lowestAltitude(latitude: latitude, declination: declination(at: date)) < altitude
    }

    /// The altitude at which Asr begins: an object's shadow is `shadowFactor` times its height
    /// longer than it was at noon. `declination` is the Sun's at local noon.
    static func asrAltitude(latitude: Double, declination: Double, shadowFactor: Double) -> Double {
        degrees(atan(1 / (shadowFactor + tan(radians(abs(latitude - declination))))))
    }

    /// The moment in the afternoon when the Sun comes down to the Asr altitude, searched within
    /// `asrSearchWindow` of `start` and never before `transit`. Nil if it is not in that window.
    static func asrInstant(
        latitude: Double,
        longitude: Double,
        shadowFactor: Double,
        transit: Date,
        near start: Date
    ) -> Date? {
        let target = asrAltitude(latitude: latitude, declination: declination(at: transit), shadowFactor: shadowFactor)
        var low = max(start.addingTimeInterval(-asrSearchWindow), transit).timeIntervalSince1970
        var high = start.addingTimeInterval(asrSearchWindow).timeIntervalSince1970
        guard low < high else { return nil }
        let altitudeAtLow = altitude(at: Date(timeIntervalSince1970: low), latitude: latitude, longitude: longitude)
        let altitudeAtHigh = altitude(at: Date(timeIntervalSince1970: high), latitude: latitude, longitude: longitude)
        guard altitudeAtLow >= target, altitudeAtHigh < target else { return nil }
        // Halving a one hour window 24 times narrows it to a fraction of a millisecond.
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if altitude(at: Date(timeIntervalSince1970: middle), latitude: latitude, longitude: longitude) >= target {
                low = middle
            } else {
                high = middle
            }
        }
        return Date(timeIntervalSince1970: (low + high) / 2)
    }

    /// Why the library has no times for a day and the next: the Sun stays up, stays down, or
    /// neither can be said. `noon` and `nextNoon` are the local noons of the two days.
    static func polarReason(latitude: Double, noon: Date, nextNoon: Date) -> PrayerTimesUnavailable {
        var staysUp = false
        var staysDown = false
        for moment in [noon, nextNoon] {
            let delta = declination(at: moment)
            if lowestAltitude(latitude: latitude, declination: delta) > horizonAltitude {
                staysUp = true
            }
            if highestAltitude(latitude: latitude, declination: delta) < horizonAltitude {
                staysDown = true
            }
        }
        if staysUp {
            return .sunDoesNotSet
        }
        if staysDown {
            return .sunDoesNotRise
        }
        return .notCalculable
    }
}
