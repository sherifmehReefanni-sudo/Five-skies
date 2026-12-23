import Foundation

/// What this iPhone allows for alarms right now.
struct AdhanCapability: Equatable {
    enum AlarmAccess: String, Equatable {
        /// Before iOS 26: there are no app alarms.
        case unsupported
        /// iOS 26, and the alarm permission has not been asked for yet.
        case notAsked
        case denied
        case allowed
    }

    var alarmAccess: AlarmAccess

    static let none = AdhanCapability(alarmAccess: .unsupported)
}

/// Why a prayer is not getting what was picked for it.
enum AdhanFallbackReason: String, Equatable {
    case needsNewerSystem
    case alarmsNotAsked
    case alarmsDenied
    case noFullRecording
    case noOpeningClip
    /// The phone would not take this alarm (for example it holds too many already).
    case schedulingFailed

    /// One plain line for the settings screen.
    var message: String {
        switch self {
        case .needsNewerSystem:
            return "Alarms need iOS 26 or later. This iPhone shows a banner with the short sound instead."
        case .alarmsNotAsked:
            return "Allow alarms to use this one. Until then you get a banner with the short sound."
        case .alarmsDenied:
            return "Alarms are turned off for Five Skies in iPhone Settings. You get a banner with the short sound instead."
        case .noFullRecording:
            return "This voice has no full recording yet. You get a banner with the short sound instead."
        case .noOpeningClip:
            return "This voice has no short clip. The alert tone plays instead."
        case .schedulingFailed:
            return "The iPhone could not set the alarm. You get a banner with the short sound instead."
        }
    }
}

/// What really happens for a prayer.
enum AdhanDelivery: String, Equatable {
    case none
    /// The ordinary prayer notification, scheduled by NotificationScheduler.
    case ordinary
    /// A notification from this module with the opening clip (or the tone when there is no clip).
    case openingNotification
    /// An AlarmKit alarm with the whole recording.
    case fullAlarm
}

struct AdhanResolution: Equatable {
    let delivery: AdhanDelivery
    let fallback: AdhanFallbackReason?
}

/// One alert this module schedules, as an alarm or as a notification.
struct PlannedAdhanAlert: Equatable {
    /// "adhan-alert-yyyy-MM-dd-fajr". Also the notification identifier.
    let id: String
    /// "yyyy-MM-dd": the calendar day of that day's Fajr at the place.
    let dayKey: String
    let prayer: Prayer
    let fireDate: Date
    /// The sound file name with its extension, or nil for the default tone.
    let soundFile: String?
}

struct AdhanAlarmPlanResult: Equatable {
    /// For AlarmKit, nearest first.
    var alarms: [PlannedAdhanAlert]
    /// For the notification center, nearest first.
    var notifications: [PlannedAdhanAlert]
    /// What each prayer gets, for the settings screen.
    var resolutions: [Prayer: AdhanResolution]

    static let empty = AdhanAlarmPlanResult(alarms: [], notifications: [], resolutions: [:])
}

/// Works out the adhan alarms and notifications. Pure: no system calls, no clock.
enum AdhanAlarmPlan {
    /// Notification ids from this module. They differ from the ordinary ones so a tap can open
    /// the player. The scheduler writes both kinds in one go (`NotificationScheduler.isManaged`).
    static let notificationPrefix = "adhan-alert-"
    static let testNotificationID = notificationPrefix + "test"

    /// AlarmKit ids from this module. The night alarm uses "5E7A1A40-...", so neither ever
    /// cancels the other's alarm.
    static let alarmIDPrefix = "ADA4A1A0-0000-4000-8000-"
    static let testAlarmIDString = alarmIDPrefix + "999999999999"

    /// AlarmKit has no published limit (the phone decides and may refuse), so this module asks
    /// for the nearest ten: two days with five prayers, ten days with one. Prayers after those
    /// get a notification with the short clip, as far ahead as the pending limit allows, and each
    /// refresh moves the alarms on. The adhan screen says so (`AdhanSettingsText.explanation`).
    static let maxAlarms = 10

    // MARK: - Suppression

    /// "Does AdhanAlarm own this prayer?" True when this module alerts for `prayer`, as an alarm
    /// or as its own notification, so the ordinary prayer notification must not be scheduled.
    /// Holds for every day in the plan: this module covers the same days it is handed.
    static func ownsPrayer(_ prayer: Prayer, settings: AdhanAlarmSettings) -> Bool {
        settings.choice(for: prayer).isOwnedByAdhanAlarm
    }

    /// The same question for one ordinary notification id such as "prayer-2026-12-03-fajr".
    /// Reminders ("reminder-") and "ends soon" alerts ("end-") are never owned here.
    static func ownsNotification(id: String, settings: AdhanAlarmSettings) -> Bool {
        guard id.hasPrefix(NotificationPlan.prayerPrefix) else { return false }
        for prayer in Prayer.allCases where id.hasSuffix("-" + prayer.rawValue) {
            return ownsPrayer(prayer, settings: settings)
        }
        return false
    }

    /// `plan` without the prayer notifications this module replaces.
    static func removingOwnedPrayers(from plan: [PlannedNotification], settings: AdhanAlarmSettings) -> [PlannedNotification] {
        guard settings.ownsAnyPrayer else { return plan }
        return plan.filter { !ownsNotification(id: $0.id, settings: settings) }
    }

    // MARK: - Fallback rules

    /// What `choice` becomes on this iPhone, and why when it is not what was picked.
    static func resolve(
        choice: AdhanAlertChoice,
        prayer: Prayer,
        sounds: AdhanSoundSet,
        capability: AdhanCapability
    ) -> AdhanResolution {
        switch choice {
        case .off:
            return AdhanResolution(delivery: .none, fallback: nil)
        case .silent, .tone:
            return AdhanResolution(delivery: .ordinary, fallback: nil)
        case .opening:
            return AdhanResolution(
                delivery: .openingNotification,
                fallback: sounds.opening == nil ? .noOpeningClip : nil
            )
        case .full:
            let reason: AdhanFallbackReason?
            switch capability.alarmAccess {
            case .unsupported: reason = .needsNewerSystem
            case .notAsked: reason = .alarmsNotAsked
            case .denied: reason = .alarmsDenied
            case .allowed: reason = sounds.fullFile(for: prayer) == nil ? .noFullRecording : nil
            }
            if let reason {
                return AdhanResolution(delivery: .openingNotification, fallback: reason)
            }
            return AdhanResolution(delivery: .fullAlarm, fallback: nil)
        }
    }

    // MARK: - Planning

    /// Everything to schedule for `days`: prayers still after `now`, nearest first.
    /// At most `alarmLimit` alarms; full adhan prayers beyond that become opening notifications.
    /// The day in each id is the calendar day of that `PrayerDay`'s Fajr in `calendar`
    /// (the place's calendar), the same rule NotificationPlan uses.
    /// `slots` is how many ordinary prayer notifications this module displaced (see
    /// `removingOwnedPrayers`): only that many alerts, the nearest, are planned, so the app
    /// never holds more pending notifications than the 64 the notification plan budgets for.
    /// Nil means no such cap.
    static func plan(
        days: [PrayerDay],
        settings: AdhanAlarmSettings,
        capability: AdhanCapability,
        now: Date,
        calendar: Calendar,
        alarmLimit: Int = AdhanAlarmPlan.maxAlarms,
        slots: Int? = nil
    ) -> AdhanAlarmPlanResult {
        var resolutions: [Prayer: AdhanResolution] = [:]
        for prayer in Prayer.allCases {
            resolutions[prayer] = resolve(
                choice: settings.choice(for: prayer),
                prayer: prayer,
                sounds: settings.sounds,
                capability: capability
            )
        }

        var wantedAlarms: [PlannedAdhanAlert] = []
        var notifications: [PlannedAdhanAlert] = []
        var seen: Set<String> = []
        for day in days {
            let key = NotificationPlan.dayKey(for: day.fajr, calendar: calendar)
            for prayer in Prayer.allCases {
                guard let resolution = resolutions[prayer] else { continue }
                let time = day.time(of: prayer)
                let id = notificationID(dayKey: key, prayer: prayer)
                guard time > now, !seen.contains(id) else { continue }
                switch resolution.delivery {
                case .none, .ordinary:
                    continue
                case .fullAlarm:
                    seen.insert(id)
                    wantedAlarms.append(PlannedAdhanAlert(
                        id: id, dayKey: key, prayer: prayer, fireDate: time,
                        soundFile: settings.sounds.fullFile(for: prayer)
                    ))
                case .openingNotification:
                    seen.insert(id)
                    notifications.append(PlannedAdhanAlert(
                        id: id, dayKey: key, prayer: prayer, fireDate: time,
                        soundFile: settings.sounds.opening
                    ))
                }
            }
        }

        var sortedAlarms = sorted(wantedAlarms)
        var sortedNotifications = sorted(notifications)
        if let slots {
            // Keep the nearest `slots` alerts of either kind.
            let nearest = Set(sorted(wantedAlarms + notifications).prefix(max(0, slots)).map { $0.id })
            sortedAlarms = sortedAlarms.filter { nearest.contains($0.id) }
            sortedNotifications = sortedNotifications.filter { nearest.contains($0.id) }
        }
        let result = AdhanAlarmPlanResult(alarms: sortedAlarms, notifications: sortedNotifications, resolutions: resolutions)
        let nearest = Set(sortedAlarms.prefix(max(0, alarmLimit)).map { $0.id })
        return keepingAlarms(
            in: result,
            openingFile: settings.sounds.opening,
            reason: nil,
            where: { nearest.contains($0.id) }
        )
    }

    /// Keeps the alarms for which `isKept` is true and turns the others into opening notifications.
    /// With a `reason` (the phone refused an alarm) the prayers that lost an alarm report it.
    static func keepingAlarms(
        in plan: AdhanAlarmPlanResult,
        openingFile: String?,
        reason: AdhanFallbackReason?,
        where isKept: (PlannedAdhanAlert) -> Bool
    ) -> AdhanAlarmPlanResult {
        let kept = plan.alarms.filter(isKept)
        guard kept.count < plan.alarms.count else { return plan }
        let moved = plan.alarms.filter { !isKept($0) }.map { alarm in
            PlannedAdhanAlert(
                id: alarm.id, dayKey: alarm.dayKey, prayer: alarm.prayer,
                fireDate: alarm.fireDate, soundFile: openingFile
            )
        }
        var resolutions = plan.resolutions
        if let reason {
            for alarm in moved {
                // A prayer whose nearest alarm is set still shows as a full adhan.
                if !kept.contains(where: { $0.prayer == alarm.prayer }) {
                    resolutions[alarm.prayer] = AdhanResolution(delivery: .openingNotification, fallback: reason)
                }
            }
        }
        return AdhanAlarmPlanResult(
            alarms: kept,
            notifications: sorted(plan.notifications + moved),
            resolutions: resolutions
        )
    }

    private static func sorted(_ items: [PlannedAdhanAlert]) -> [PlannedAdhanAlert] {
        items.sorted { lhs, rhs in
            lhs.fireDate == rhs.fireDate ? lhs.id < rhs.id : lhs.fireDate < rhs.fireDate
        }
    }

    // MARK: - Ids

    static func notificationID(dayKey: String, prayer: Prayer) -> String {
        notificationPrefix + dayKey + "-" + prayer.rawValue
    }

    static func isAdhanNotification(_ identifier: String) -> Bool {
        identifier.hasPrefix(notificationPrefix)
    }

    /// The prayer named at the end of one of our notification ids; nil for the test id.
    static func prayer(fromNotificationID identifier: String) -> Prayer? {
        guard isAdhanNotification(identifier) else { return nil }
        return Prayer.allCases.first { identifier.hasSuffix("-" + $0.rawValue) }
    }

    /// 1 for Fajr up to 5 for Isha.
    static func prayerNumber(_ prayer: Prayer) -> Int {
        (Prayer.allCases.firstIndex(of: prayer) ?? 0) + 1
    }

    /// The AlarmKit id for an alert, as text: our prefix, then the day's digits and the prayer
    /// number, so the same prayer on the same day always gets the same id. Nil for a bad day key.
    static func alarmIDString(for alert: PlannedAdhanAlert) -> String? {
        let digits = alert.dayKey.filter { $0.isNumber }
        guard digits.count == 8, alert.dayKey.count == 10 else { return nil }
        return alarmIDPrefix + "00" + digits + String(format: "%02ld", prayerNumber(alert.prayer))
    }

    static func alarmID(for alert: PlannedAdhanAlert) -> UUID? {
        alarmIDString(for: alert).flatMap(UUID.init(uuidString:))
    }

    /// Whether an alarm of ours stays while nothing new can be planned: until its prayer is switched
    /// off or made silent. A prayer moved to another sound keeps its alarm until the next plan, so it
    /// is never left with nothing. The prayer number is the end of the id (`alarmIDString`).
    static func keepsAlarm(_ id: UUID, settings: AdhanAlarmSettings) -> Bool {
        guard let number = Int(id.uuidString.suffix(2)), Prayer.allCases.indices.contains(number - 1) else { return false }
        let choice = settings.choice(for: Prayer.allCases[number - 1])
        return choice != .off && choice != .silent
    }

    static var testAlarmID: UUID? {
        UUID(uuidString: testAlarmIDString)
    }

    /// Whether an AlarmKit id belongs to this module. The scheduler cancels nothing else.
    static func isOurs(_ id: UUID) -> Bool {
        id.uuidString.uppercased().hasPrefix(alarmIDPrefix)
    }

    static func isTestAlarm(_ id: UUID) -> Bool {
        id.uuidString.uppercased() == testAlarmIDString
    }

    /// Everything that makes one scheduled alarm what it is. An alarm already set with the same
    /// signature is left alone, so opening the app does not cancel and remake every alarm.
    /// The leading "2" is the alarm's own version: raise it when the alarm's buttons or look
    /// change, so alarms set by an older build are made again.
    static func signature(for alert: PlannedAdhanAlert, isPrivate: Bool) -> String {
        let seconds = Int(alert.fireDate.timeIntervalSince1970.rounded())
        return "2|\(seconds)|\(alert.soundFile ?? "")|\(isPrivate ? "private" : "named")"
    }

    // MARK: - Wording

    /// The notification title: the prayer name, or "Reminder" in private mode (plan N6).
    static func title(for prayer: Prayer, isPrivate: Bool) -> String {
        isPrivate ? NotificationPlan.privateTitle : prayer.displayName
    }

    static func body(for prayer: Prayer, isPrivate: Bool) -> String {
        isPrivate ? NotificationPlan.privateBody : "It is time for \(prayer.displayName)."
    }

    /// The alert as a notification: the voice's short clip, or the system tone without one.
    static func notification(for alert: PlannedAdhanAlert, isPrivate: Bool) -> PlannedNotification {
        PlannedNotification(
            id: alert.id,
            fireDate: alert.fireDate,
            title: title(for: alert.prayer, isPrivate: isPrivate),
            body: body(for: alert.prayer, isPrivate: isPrivate),
            hasSound: true,
            soundFile: alert.soundFile
        )
    }

    /// When the test fires: one minute from `now`.
    static func testFireDate(now: Date) -> Date {
        now.addingTimeInterval(60)
    }
}
