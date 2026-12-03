import BackgroundTasks
import Foundation
import UserNotifications

/// What one reschedule needs. The app hands the scheduler a way to build this fresh
/// (`NotificationScheduler.refreshSource`), so a refresh that no view asked for (a clock or
/// time zone change, a new day, a background refresh) still uses the current settings and place.
struct NotificationRefreshInput {
    let service: PrayerTimesService
    let place: Place
    let preferences: AlertPreferences
    let isPrivate: Bool
}

/// Schedules the prayer notifications with UNUserNotificationCenter, and the night alarm
/// with AlarmKit on iOS 26 and later (see NightAlarmKit.swift).
/// When disabled (fixed phase UI tests or the unit test host) every method does nothing,
/// so tests never touch the notification center or see a permission prompt.
final class NotificationScheduler: ObservableObject {
    /// True when the user has turned notifications off for the app in iPhone Settings.
    @Published private(set) var isDenied = false

    let isEnabled: Bool

    private struct Context {
        let service: PrayerTimesService
        let place: Place
        var preferences: AlertPreferences
        let isPrivate: Bool
    }

    private var lastContext: Context?
    /// Builds the current settings and place, or nil while the place is not known yet.
    /// Set once by the app at launch.
    var refreshSource: (() -> NotificationRefreshInput?)?
    /// Counts reschedules so a slower, older refresh never overwrites a newer one.
    private var generation = 0
    /// The latest refresh, so refreshes run one after another.
    private var alarmTask: Task<Void, Never>?

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    convenience init(launch: LaunchOptions) {
        self.init(isEnabled: launch.fixedPhase == nil && !launch.isUnitTestHost)
    }

    /// Asks for alert and sound permission if any prayer has alerts on or the night alarm is on.
    /// Called from the settings screen.
    func requestAuthorizationIfNeeded(preferences: AlertPreferences) {
        guard isEnabled else { return }
        guard preferences.needsNotificationPermission else {
            refreshAuthorizationStatus()
            return
        }
        lastContext?.preferences = preferences
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            DispatchQueue.main.async {
                self.refreshAuthorizationStatus()
                self.rescheduleLast()
            }
        }
    }

    /// Called when the user turns the night alarm on. On iOS 26 and later asks for AlarmKit
    /// permission; then asks for notification permission, which is the fallback.
    func nightAlarmTurnedOn(preferences: AlertPreferences) {
        guard isEnabled else { return }
        lastContext?.preferences = preferences
        Task { @MainActor in
            _ = await NightAlarmBridge.requestAuthorization()
            self.requestAuthorizationIfNeeded(preferences: preferences)
        }
    }

    /// Updates `isDenied` from the current notification settings.
    func refreshAuthorizationStatus() {
        guard isEnabled else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            DispatchQueue.main.async {
                self.setDenied(denied)
            }
        }
    }

    /// The prayer days to plan for: as many as the pending limit allows for these preferences
    /// (`NotificationHorizon`), in the place's own time zone. A prayer day runs from Fajr to
    /// the next Fajr, so while yesterday's Isha is still ahead (Isha after midnight) that day
    /// comes first and its Isha stays in the plan. Pure, so tests can call it with any date.
    /// `schedules` is empty unless the "ends soon" reminder is on.
    static func horizon(
        service base: PrayerTimesService,
        place: Place,
        preferences: AlertPreferences,
        now: Date
    ) -> (days: [PrayerDay], schedules: [DaySchedule]) {
        let count = NotificationHorizon.dayCount(preferences)
        let days = base.prayerDays(for: place, from: now, count: count)
        var schedules: [DaySchedule] = []
        if preferences.endReminderMinutes > 0 {
            schedules = base.daySchedules(for: place, from: now, count: count)
        }
        return (days, schedules)
    }

    /// The pending limit for this plan: the horizon's limit less the slot the daily reading
    /// reminder holds while it is on (`DailyReminderPlan`).
    static func planLimit(defaults: UserDefaults = .standard) -> Int {
        max(0, NotificationHorizon.planLimit() - DailyReminderPlan.slotsUsed(defaults: defaults))
    }

    /// The whole plan for prayer alerts and reminders (no night alarm), nearest first and
    /// inside the pending limit. Pure. Used by tests to check what a phone would hold.
    static func prayerPlan(
        service base: PrayerTimesService,
        place: Place,
        preferences: AlertPreferences,
        now: Date,
        isPrivate: Bool = false
    ) -> [PlannedNotification] {
        let planned = horizon(service: base, place: place, preferences: preferences, now: now)
        return NotificationPlan.full(
            days: planned.days,
            schedules: planned.schedules,
            preferences: preferences,
            nightAlarms: [],
            now: now,
            calendar: place.calendar,
            limit: Self.planLimit(),
            isPrivate: isPrivate
        )
    }

    /// Replaces this app's pending notifications with a fresh plan for as many days ahead as
    /// the pending limit allows, and refreshes the night alarm. Days and day keys are worked
    /// out in the place's own time zone.
    /// `isPrivate` (plan N6, `AppSettings.privateReminders`) gives every alert the private wording.
    func reschedule(
        service base: PrayerTimesService,
        place: Place,
        preferences: AlertPreferences,
        now: Date,
        isPrivate: Bool = false
    ) {
        guard isEnabled else { return }
        lastContext = Context(service: base, place: place, preferences: preferences, isPrivate: isPrivate)

        let calendar = place.calendar
        let planned = Self.horizon(service: base, place: place, preferences: preferences, now: now)
        let days = planned.days
        let schedules = planned.schedules

        var nights: [PlannedNightAlarm] = []
        let nightSettings = preferences.nightAlarm
        if nightSettings.isEnabled {
            // Yesterday's night can still be ahead in the small hours; a week covers any choice of days.
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            let nightSchedules: [DaySchedule] = base.daySchedules(for: place, from: yesterday, count: 9)
            nights = NightAlarmPlan.upcoming(schedules: nightSchedules, settings: nightSettings, now: now, calendar: calendar)
        }

        // Fixed copies for the task below; captured vars are not allowed in concurrent code.
        let plannedDays = days
        let plannedSchedules = schedules
        let plannedNights = nights

        generation += 1
        let current = generation
        let previous = alarmTask
        alarmTask = Task { @MainActor in
            // One refresh at a time, and only the newest one runs.
            await previous?.value
            guard current == self.generation else { return }
            let usesAlarmKit = await NightAlarmBridge.sync(
                plannedNights,
                enabled: nightSettings.isEnabled,
                isPrivate: isPrivate
            )
            guard current == self.generation else { return }
            let ordinary = NotificationPlan.full(
                days: plannedDays,
                schedules: plannedSchedules,
                preferences: preferences,
                nightAlarms: usesAlarmKit ? [] : plannedNights,
                now: now,
                calendar: calendar,
                limit: Self.planLimit(),
                isPrivate: isPrivate
            )
            // Prayers the adhan module announces itself leave this plan; it gets the same days
            // and no more slots than the alerts it replaced.
            let adhanSettings = AdhanAlarmStore.shared.settings(legacy: preferences)
            let plan = AdhanAlarmPlan.removingOwnedPrayers(from: ordinary, settings: adhanSettings)
            AdhanAlarmScheduler.shared.sync(
                times: plannedDays,
                settings: adhanSettings,
                now: now,
                calendar: calendar,
                isPrivate: isPrivate,
                slots: ordinary.count - plan.count
            )
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                self.apply(plan) {
                    continuation.resume()
                }
            }
        }
    }

    /// Plans again with the current time: from `refreshSource` when the app has set one and it
    /// knows the place, otherwise from the last place and preferences. Called on app open and
    /// on the clock, time zone and day change notices.
    func refreshNow(now: Date = Date()) {
        guard isEnabled else { return }
        if let input = refreshSource?() {
            reschedule(
                service: input.service,
                place: input.place,
                preferences: input.preferences,
                now: now,
                isPrivate: input.isPrivate
            )
        } else {
            rescheduleLast()
        }
    }

    /// `refreshNow()`, returning once the requests have been handed to the notification center.
    /// For the background refresh, which must say when it is done.
    @MainActor
    func refreshAndWait(now: Date = Date()) async {
        refreshNow(now: now)
        await alarmTask?.value
    }

    /// Adds `plan` to the notification center and removes our pending requests that are not in it.
    /// `completion` runs once, after the requests have been handed over.
    private func apply(_ plan: [PlannedNotification], completion: @escaping () -> Void = {}) {
        let requests = plan.map(Self.request(for:))
        let wanted = Set(plan.map { $0.id })

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let status = settings.authorizationStatus
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            DispatchQueue.main.async {
                self.setDenied(status == .denied)
            }
            center.getPendingNotificationRequests { pending in
                // Requests added with an id that is already pending replace it,
                // so only ids that are no longer in the plan need removing.
                let stale = pending
                    .map { $0.identifier }
                    .filter { NotificationPlan.isOwned($0) && (!allowed || !wanted.contains($0)) }
                if !stale.isEmpty {
                    center.removePendingNotificationRequests(withIdentifiers: stale)
                }
                guard allowed else {
                    completion()
                    return
                }
                for request in requests {
                    center.add(request, withCompletionHandler: nil)
                }
                completion()
            }
        }
    }

    /// Whether a place and preferences are known, so `rescheduleLast()` can do its work.
    var hasContext: Bool {
        lastContext != nil
    }

    /// Plans again from the last place and preferences with the current time. For the clock,
    /// time zone and day change notices and the background refresh, which have no view to ask.
    func rescheduleLast() {
        guard isEnabled, let context = lastContext else { return }
        reschedule(
            service: context.service,
            place: context.place,
            preferences: context.preferences,
            now: Date(),
            isPrivate: context.isPrivate
        )
    }

    private func setDenied(_ denied: Bool) {
        if isDenied != denied {
            isDenied = denied
        }
    }

    private static func request(for item: PlannedNotification) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.sound = item.hasSound ? UNNotificationSound.default : nil
        if item.isTimeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: item.fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
    }
}

/// Tops the alerts up in the background, so they keep coming when the app is not opened for a
/// long time. iOS decides if and when this runs; the days already scheduled do not depend on it.
///
/// Inert until the app's Info.plist declares the `fetch` background mode and lists
/// `taskIdentifier` under `BGTaskSchedulerPermittedIdentifiers` (both come from project.yml).
/// Registering an identifier that is not listed stops the app, so everything here checks first.
enum NotificationBackgroundRefresh {
    static let taskIdentifier = "app.fiveskies.ios.refresh-alerts"
    static let backgroundModesKey = "UIBackgroundModes"
    static let fetchMode = "fetch"
    static let permittedIdentifiersKey = "BGTaskSchedulerPermittedIdentifiers"
    /// Ask for a refresh no sooner than this after the app goes to the background.
    static let earliestInterval: TimeInterval = 12 * 60 * 60

    private static var isRegistered = false

    /// Whether `info` (the app's Info.plist) allows the background refresh. Pure.
    static func isDeclared(info: [String: Any]?) -> Bool {
        guard let info else { return false }
        let modes = info[backgroundModesKey] as? [String] ?? []
        let identifiers = info[permittedIdentifiersKey] as? [String] ?? []
        return modes.contains(fetchMode) && identifiers.contains(taskIdentifier)
    }

    /// Registers the handler. Call once, while the app is launching. Does nothing when the
    /// scheduler is off (tests) or the Info.plist does not declare the task.
    static func register(scheduler: NotificationScheduler, info: [String: Any]? = Bundle.main.infoDictionary) {
        guard scheduler.isEnabled, !isRegistered, isDeclared(info: info) else { return }
        isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            submitNext()
            let work = Task { @MainActor in
                await scheduler.refreshAndWait()
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = {
                work.cancel()
            }
        }
    }

    /// Asks iOS for the next refresh. Call when the app goes to the background.
    static func submitNext(now: Date = Date()) {
        guard isRegistered else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = now.addingTimeInterval(earliestInterval)
        try? BGTaskScheduler.shared.submit(request)
    }
}
