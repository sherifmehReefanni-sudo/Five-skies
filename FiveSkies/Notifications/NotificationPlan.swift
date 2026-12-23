import Foundation

/// One local notification to schedule.
struct PlannedNotification: Equatable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
    let hasSound: Bool
    /// Asks for time-sensitive delivery. Without the entitlement iOS shows it as a normal alert.
    var isTimeSensitive: Bool = false
    /// The bundled sound to play, with its extension, or nil for the system tone.
    /// Read only when `hasSound` is true.
    var soundFile: String? = nil
}

/// Works out which notifications to schedule. Pure: no system calls, no clock.
enum NotificationPlan {
    static let prayerPrefix = "prayer-"
    static let reminderPrefix = "reminder-"
    static let endPrefix = "end-"
    static let nightPrefix = NightAlarmPlan.idPrefix
    /// iOS keeps at most 64 pending local notifications per app and drops the rest.
    static let pendingLimit = 64

    /// Private mode (plan N6): the same alerts at the same times, with no prayer name and no
    /// religious wording, for people who have not told family or coworkers.
    static let privateTitle = "Reminder"
    static let privateBody = "You set this reminder."
    static let privateNightAlarmTitle = "Alarm"
    static let nightAlarmTitle = "Night alarm"
    static let nightAlarmBody = "This is the wake time you set."

    /// Whether an identifier belongs to a notification this app schedules.
    static func isOwned(_ identifier: String) -> Bool {
        identifier.hasPrefix(prayerPrefix)
            || identifier.hasPrefix(reminderPrefix)
            || identifier.hasPrefix(endPrefix)
            || identifier.hasPrefix(nightPrefix)
    }

    /// Everything to schedule: prayer times and reminders for `days`, "ends soon" reminders for
    /// `schedules`, and the night alarms given (empty when AlarmKit handles them).
    /// Sorted by fire date and capped at `limit`, dropping the furthest first.
    static func full(
        days: [PrayerDay],
        schedules: [DaySchedule],
        preferences: AlertPreferences,
        nightAlarms: [PlannedNightAlarm],
        now: Date,
        calendar: Calendar,
        limit: Int = NotificationPlan.pendingLimit,
        isPrivate: Bool = false
    ) -> [PlannedNotification] {
        var all = make(days: days, preferences: preferences, now: now, calendar: calendar, isPrivate: isPrivate)
        let taken = Set(all.map { $0.id })
        let extra = endReminders(schedules: schedules, preferences: preferences, now: now, calendar: calendar, isPrivate: isPrivate)
            + nightAlarmNotifications(nightAlarms.filter { $0.fireDate > now }, isPrivate: isPrivate)
        all.append(contentsOf: extra.filter { !taken.contains($0.id) })
        return capped(all, limit: limit)
    }

    /// What happens to a waiting alert while nothing may be planned (`NotificationScheduler.hold`).
    enum HeldChange: Equatable {
        case remove
        case keep(isSilent: Bool)
    }

    /// Removes an alert whose prayer, reminder or night alarm was switched off, and silences one
    /// whose prayer was set to silent. Everything else waits for the next plan.
    static func heldChange(id: String, preferences: AlertPreferences) -> HeldChange {
        if id.hasPrefix(nightPrefix) {
            return preferences.nightAlarm.isEnabled ? .keep(isSilent: false) : .remove
        }
        if id.hasPrefix(reminderPrefix), preferences.reminderMinutesBefore == 0 { return .remove }
        if id.hasPrefix(endPrefix), preferences.endReminderMinutes == 0 { return .remove }
        guard let prayer = Prayer.allCases.first(where: { id.hasSuffix("-" + $0.rawValue) }) else {
            return .keep(isSilent: false)
        }
        switch preferences.mode(for: prayer) {
        case .off: return .remove
        case .silent: return .keep(isSilent: true)
        case .sound: return .keep(isSilent: false)
        }
    }

    /// The private wording for an alert by its id, the same as a new plan would give it.
    static func privateWords(id: String) -> (title: String, body: String) {
        id.hasPrefix(nightPrefix) ? (privateNightAlarmTitle, nightAlarmBody) : (privateTitle, privateBody)
    }

    /// The earliest `limit` items, sorted by fire date.
    static func capped(_ items: [PlannedNotification], limit: Int = NotificationPlan.pendingLimit) -> [PlannedNotification] {
        let sorted = items.sorted { lhs, rhs in
            lhs.fireDate == rhs.fireDate ? lhs.id < rhs.id : lhs.fireDate < rhs.fireDate
        }
        return Array(sorted.prefix(max(0, limit)))
    }

    /// Added to the very last alert of a plan: alerts stop after it unless the app is opened or
    /// iOS runs the background refresh. Every refresh writes the plan again, so someone who opens
    /// the app now and then never sees it.
    static let lastAlertNote = "Open Five Skies to keep your alerts coming."

    /// `plan` with `lastAlertNote` after the body of its latest alert. No prayer name in it, so
    /// it is the same in private mode.
    static func notingTheEnd(of plan: [PlannedNotification]) -> [PlannedNotification] {
        guard let last = plan.indices.max(by: { plan[$0].fireDate < plan[$1].fireDate }) else { return plan }
        let item = plan[last]
        var result = plan
        result[last] = PlannedNotification(
            id: item.id,
            fireDate: item.fireDate,
            title: item.title,
            body: item.body + " " + lastAlertNote,
            hasSound: item.hasSound,
            isTimeSensitive: item.isTimeSensitive,
            soundFile: item.soundFile
        )
        return result
    }

    /// "Asr ends in 15 minutes", for each prayer with alerts on, that many minutes before its
    /// window ends. Windows come from `DaySchedule.window(of:ishaEnd:)`. Skipped when the window
    /// is shorter than the reminder or the time has passed. `isPrivate` gives the private wording.
    static func endReminders(
        schedules: [DaySchedule],
        preferences: AlertPreferences,
        now: Date,
        calendar: Calendar,
        isPrivate: Bool = false
    ) -> [PlannedNotification] {
        let minutes = preferences.endReminderMinutes
        guard minutes > 0 else { return [] }
        var planned: [PlannedNotification] = []
        var seen: Set<String> = []
        for schedule in schedules {
            let key = dayKey(for: schedule.day.fajr, calendar: calendar)
            for prayer in Prayer.allCases {
                let mode = preferences.mode(for: prayer)
                guard mode != .off else { continue }
                let window = schedule.window(of: prayer, ishaEnd: preferences.ishaEnd)
                let fire = window.end.addingTimeInterval(-Double(minutes) * 60)
                let id = endPrefix + key + "-" + prayer.rawValue
                guard fire > now, fire > window.start, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = prayer.displayName
                planned.append(PlannedNotification(
                    id: id,
                    fireDate: fire,
                    title: isPrivate ? privateTitle : "\(name) ends in \(minutes) minutes",
                    body: isPrivate ? privateBody : "There is still time to pray.",
                    hasSound: mode == .sound
                ))
            }
        }
        return planned.sorted { $0.fireDate < $1.fireDate }
    }

    /// The night alarm as a time-sensitive notification with the default sound,
    /// for iOS versions without AlarmKit. `isPrivate` titles it "Alarm".
    static func nightAlarmNotifications(_ alarms: [PlannedNightAlarm], isPrivate: Bool = false) -> [PlannedNotification] {
        alarms.map { alarm in
            PlannedNotification(
                id: alarm.id,
                fireDate: alarm.fireDate,
                title: isPrivate ? privateNightAlarmTitle : nightAlarmTitle,
                body: nightAlarmBody,
                hasSound: true,
                isTimeSensitive: true
            )
        }
    }

    /// Notifications for every prayer in `days` that is still after `now`, plus reminders.
    /// Prayers whose mode is off are skipped. The day in each id is the calendar day of
    /// that `PrayerDay`'s Fajr in `calendar`, so ids stay stable across reschedules.
    /// With `isPrivate` every title is "Reminder" and no body names a prayer; times, ids and
    /// sounds are the same.
    static func make(
        days: [PrayerDay],
        preferences: AlertPreferences,
        now: Date,
        calendar: Calendar,
        isPrivate: Bool = false
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []
        var seen: Set<String> = []
        let minutes = preferences.reminderMinutesBefore

        for day in days {
            let key = dayKey(for: day.fajr, calendar: calendar)
            for prayer in Prayer.allCases {
                let mode = preferences.mode(for: prayer)
                guard mode != .off else { continue }
                let time = day.time(of: prayer)
                let hasSound = mode == .sound
                let name = prayer.displayName

                if minutes > 0 {
                    let fire = time.addingTimeInterval(-Double(minutes) * 60)
                    let id = reminderPrefix + key + "-" + prayer.rawValue
                    if fire > now, !seen.contains(id) {
                        seen.insert(id)
                        planned.append(PlannedNotification(
                            id: id,
                            fireDate: fire,
                            title: isPrivate ? privateTitle : "\(name) in \(minutes) minutes",
                            body: isPrivate ? privateBody : "Prepare for prayer.",
                            hasSound: hasSound
                        ))
                    }
                }

                let id = prayerPrefix + key + "-" + prayer.rawValue
                if time > now, !seen.contains(id) {
                    seen.insert(id)
                    planned.append(PlannedNotification(
                        id: id,
                        fireDate: time,
                        title: isPrivate ? privateTitle : name,
                        body: isPrivate ? privateBody : "It is time for \(name).",
                        hasSound: hasSound
                    ))
                }
            }
        }
        return planned.sorted { $0.fireDate < $1.fireDate }
    }

    /// "yyyy-MM-dd" for `date` in `calendar`.
    static func dayKey(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// How far ahead prayer alerts can be planned. Pure: no system calls, no clock.
///
/// iOS keeps at most `NotificationPlan.pendingLimit` pending notifications for the app, so the
/// number of days depends on how many alerts one day needs. Nothing here is a fixed day count:
/// with five prayers and no reminders it is about twelve days, with both reminders about four.
enum NotificationHorizon {
    /// Pending slots other parts of the app may hold: the "Test in one minute" button on the
    /// adhan screen keeps one request of its own (`AdhanAlarmPlan.testNotificationID`).
    static let otherPendingSlots = 1

    /// The most alerts one day can need: for each prayer with alerts on, the prayer alert,
    /// plus the "before prayer" reminder and the "ends soon" reminder when those are on.
    static func alertsPerDay(_ preferences: AlertPreferences) -> Int {
        let active = Prayer.allCases.filter { preferences.mode(for: $0) != .off }.count
        var perPrayer = 1
        if preferences.reminderMinutesBefore > 0 {
            perPrayer += 1
        }
        if preferences.endReminderMinutes > 0 {
            perPrayer += 1
        }
        return active * perPrayer
    }

    /// Slots kept for the night alarm. Counted whenever the alarm is on, because before iOS 26
    /// (or without alarm permission) it is delivered as notifications.
    static func nightAlarmSlots(_ preferences: AlertPreferences) -> Int {
        preferences.nightAlarm.isEnabled ? NightAlarmPlan.maxScheduled : 0
    }

    /// The most notifications this app's plan may hold: the limit less the other users.
    static func planLimit(limit: Int = NotificationPlan.pendingLimit) -> Int {
        max(0, limit - otherPendingSlots)
    }

    /// Slots left for prayer alerts and reminders after the night alarm is budgeted.
    static func prayerSlots(_ preferences: AlertPreferences, limit: Int = NotificationPlan.pendingLimit) -> Int {
        max(0, planLimit(limit: limit) - nightAlarmSlots(preferences))
    }

    /// Whole days of alerts that are certain to fit, counting from the next alert.
    static func fullDays(_ preferences: AlertPreferences, limit: Int = NotificationPlan.pendingLimit) -> Int {
        let perDay = alertsPerDay(preferences)
        guard perDay > 0 else { return 0 }
        return prayerSlots(preferences, limit: limit) / perDay
    }

    /// How many calendar days to compute, starting with today. One more than fits, because
    /// part of today is usually over and `NotificationPlan.capped` trims the far end, so the
    /// spare slots carry the first alerts of a further day. Zero when every alert is off.
    static func dayCount(_ preferences: AlertPreferences, limit: Int = NotificationPlan.pendingLimit) -> Int {
        let perDay = alertsPerDay(preferences)
        let slots = prayerSlots(preferences, limit: limit)
        guard perDay > 0, slots > 0 else { return 0 }
        return (slots + perDay - 1) / perDay + 1
    }
}
