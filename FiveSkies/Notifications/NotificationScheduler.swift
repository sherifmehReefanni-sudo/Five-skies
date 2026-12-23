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

    /// Builds the current settings and place, or nil while the place is not known yet: then nothing
    /// is planned and nothing changes. Set once by the app at launch. It is the only way a place
    /// gets in here, so no screen can plan alerts for a place it only shows meanwhile.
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
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            DispatchQueue.main.async {
                self.refreshAuthorizationStatus()
                self.refreshNow()
            }
        }
    }

    /// Called when the user turns the night alarm on. On iOS 26 and later asks for AlarmKit
    /// permission; then asks for notification permission, which is the fallback.
    func nightAlarmTurnedOn(preferences: AlertPreferences) {
        guard isEnabled else { return }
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
    private func reschedule(
        service base: PrayerTimesService,
        place: Place,
        hasChosenCity: Bool,
        preferences: AlertPreferences,
        now: Date,
        isPrivate: Bool
    ) {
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
            nights = NightAlarmPlan.upcoming(
                schedules: nightSchedules,
                settings: nightSettings,
                now: now,
                calendar: calendar,
                limit: NightAlarmPlan.maxAlarms
            )
        }

        // Fixed copies for the task below; captured vars are not allowed in concurrent code.
        let plannedDays = days
        let plannedSchedules = schedules
        let plannedNights = nights
        let followsPhoneClock = Self.followsPhoneClock(
            place: place,
            hasChosenCity: hasChosenCity
        )

        generation += 1
        let current = generation
        let previous = alarmTask
        alarmTask = Task { @MainActor in
            // One refresh at a time, and only the newest one runs.
            await previous?.value
            guard current == self.generation else { return }
            let heldNights = await NightAlarmBridge.sync(
                plannedNights,
                enabled: nightSettings.isEnabled,
                isPrivate: isPrivate
            )
            guard current == self.generation else { return }
            let ordinary = NotificationPlan.full(
                days: plannedDays,
                schedules: plannedSchedules,
                preferences: preferences,
                nightAlarms: NightAlarmPlan.notifications(for: plannedNights, held: heldNights),
                now: now,
                calendar: calendar,
                limit: Self.planLimit(),
                isPrivate: isPrivate
            )
            // Prayers the adhan module announces itself leave this plan; it gets the same days
            // and no more slots than the alerts it replaced, sets its alarms, and gives back the
            // notifications it wants.
            let adhanSettings = AdhanAlarmStore.shared.settings(legacy: preferences)
            let kept = AdhanAlarmPlan.removingOwnedPrayers(from: ordinary, settings: adhanSettings)
            let adhan = await AdhanAlarmScheduler.shared.sync(
                times: plannedDays,
                settings: adhanSettings,
                now: now,
                calendar: calendar,
                isPrivate: isPrivate,
                slots: ordinary.count - kept.count
            )
            guard current == self.generation else { return }
            let plan = kept + adhan.map { AdhanAlarmPlan.notification(for: $0, isPrivate: isPrivate) }
            await self.apply(NotificationPlan.notingTheEnd(of: plan), followsPhoneClock: followsPhoneClock)
        }
    }

    /// What a refresh may do. Pure, so the rule is tested without a phone.
    enum RefreshAction: Equatable {
        /// No place is known: leave everything as it is.
        case nothing
        /// The phone changed clocks and nobody knows where it is now. Alerts keep the moments they
        /// have; only what was switched off or made quieter in settings is applied.
        case hold
        case plan
    }

    /// A place that was found on another clock than the phone's is where the phone was, not where it
    /// is, so its times are never planned: the alerts would jump to another city's moments. The
    /// new location (`LocationProvider`), a chosen city or the old clock coming back ends the wait.
    static func action(place: Place?, hasChosenCity: Bool, now: Date, phoneZone: TimeZone = .current) -> RefreshAction {
        guard let place else { return .nothing }
        let isElsewhere = PlaceResolver.isOnAnotherClock(
            place: place, hasChosenCity: hasChosenCity, now: now, phoneZone: phoneZone
        )
        return isElsewhere ? .hold : .plan
    }

    /// Plans again with the settings and place of this moment, as far as `action` allows. Called on
    /// app open, on a change of settings or place, on the clock, time zone and day change notices
    /// and in the background.
    func refreshNow(now: Date = Date()) {
        guard isEnabled, let input = refreshSource?() else { return }
        let hasChosenCity = SavedPlaceStore.standard.chosenCity() != nil
        switch Self.action(place: input.place, hasChosenCity: hasChosenCity, now: now) {
        case .nothing:
            break
        case .hold:
            hold(preferences: input.preferences, isPrivate: input.isPrivate)
        case .plan:
            reschedule(
                service: input.service,
                place: input.place,
                hasChosenCity: hasChosenCity,
                preferences: input.preferences,
                now: now,
                isPrivate: input.isPrivate
            )
        }
    }

    /// Sets nothing new and moves nothing: takes away alerts and alarms that were switched off, and
    /// makes the waiting ones silent or private when settings say so.
    private func hold(preferences: AlertPreferences, isPrivate: Bool) {
        generation += 1
        let current = generation
        let previous = alarmTask
        alarmTask = Task { @MainActor in
            await previous?.value
            guard current == self.generation else { return }
            if !preferences.nightAlarm.isEnabled {
                _ = await NightAlarmBridge.sync([], enabled: false)
            }
            AdhanAlarmScheduler.shared.cancelUnwantedAlarms(
                settings: AdhanAlarmStore.shared.settings(legacy: preferences)
            )
            let center = UNUserNotificationCenter.current()
            self.setDenied(await center.notificationSettings().authorizationStatus == .denied)
            let pending = await center.pendingNotificationRequests().filter { Self.isManaged($0.identifier) }
            for request in pending {
                switch NotificationPlan.heldChange(id: request.identifier, preferences: preferences) {
                case .remove:
                    center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                case .keep(let isSilent):
                    let words = isPrivate ? NotificationPlan.privateWords(id: request.identifier) : nil
                    let isQuieter = isSilent && request.content.sound != nil
                    let isPlainer = words.map { $0.title != request.content.title } ?? false
                    guard isQuieter || isPlainer,
                          let content = request.content.mutableCopy() as? UNMutableNotificationContent
                    else { continue }
                    if isSilent {
                        content.sound = nil
                    }
                    if let words {
                        content.title = words.title
                        content.body = words.body
                    }
                    // The same trigger, so the moment stays exactly as it was.
                    try? await center.add(UNNotificationRequest(
                        identifier: request.identifier, content: content, trigger: request.trigger
                    ))
                }
            }
        }
    }

    /// `refreshNow()`, returning once the alarms are set and the notification center has every
    /// request. For the background refresh, which must say when it is done.
    @MainActor
    func refreshAndWait(now: Date = Date()) async {
        refreshNow(now: now)
        await alarmTask?.value
    }

    /// Whether an identifier is written by this scheduler: the ordinary alerts and the adhan
    /// module's. The adhan test and the daily reading reminder are not, and are left alone.
    static func isManaged(_ identifier: String) -> Bool {
        NotificationPlan.isOwned(identifier)
            || (AdhanAlarmPlan.isAdhanNotification(identifier) && identifier != AdhanAlarmPlan.testNotificationID)
    }

    /// Makes the pending notifications match `plan`: first removes ours that are not in it, then
    /// adds the rest, so the phone never holds two sets at once and drops the far end of both.
    /// Returns once the notification center has taken every request.
    @MainActor
    private func apply(_ plan: [PlannedNotification], followsPhoneClock: Bool) async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        setDenied(status == .denied)
        let allowed = status == .authorized || status == .provisional || status == .ephemeral

        // Requests added with an id that is already pending replace it,
        // so only ids that are no longer in the plan need removing.
        let wanted = Set(plan.map { $0.id })
        let pending = await center.pendingNotificationRequests().map { $0.identifier }
        let stale = pending.filter { Self.isManaged($0) && (!allowed || !wanted.contains($0)) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        guard allowed else { return }
        for item in plan {
            try? await center.add(Self.request(for: item, followsPhoneClock: followsPhoneClock))
        }
    }

    private func setDenied(_ denied: Bool) {
        if isDenied != denied {
            isDenied = denied
        }
    }

    private static func request(for item: PlannedNotification, followsPhoneClock: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        if item.hasSound {
            // The file name keeps its extension, as a test on an iPhone found the system needs.
            content.sound = item.soundFile.map { UNNotificationSound(named: UNNotificationSoundName(rawValue: $0)) }
                ?? UNNotificationSound.default
        }
        if item.isTimeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        let components = triggerComponents(for: item.fireDate, followsPhoneClock: followsPhoneClock)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
    }

    /// Whether a notification for `place` moves with the phone's clock when the person travels. True
    /// when the times are for where the phone is: planned for 5:30, it comes at 5:30 on the new
    /// clock too. That is still a home time, so it is only a stand in until the app is opened there
    /// and plans again (`action`). False for a chosen city, or a place under another time zone name
    /// than the phone's: those are fixed moments. Alarms are always fixed moments (`AdhanAlarmKit`).
    static func followsPhoneClock(place: Place, hasChosenCity: Bool, phoneZone: TimeZone = .current) -> Bool {
        !hasChosenCity && place.timeZone.identifier == phoneZone.identifier
    }

    /// The date parts of a one-time trigger. Without a time zone in them iOS matches the phone's
    /// own clock at that time; with one the trigger is fixed to that zone. A local time that
    /// comes twice (the night the clocks go back) would ring at the first one, so when the parts
    /// do not lead back to `date` they are fixed too.
    static func triggerComponents(
        for date: Date,
        followsPhoneClock: Bool,
        calendar: Calendar = .current
    ) -> DateComponents {
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        if followsPhoneClock {
            let local = calendar.dateComponents(parts, from: date)
            if let back = calendar.date(from: local), abs(back.timeIntervalSince(date)) < 1 {
                return local
            }
        }
        var fixed = calendar
        fixed.timeZone = .gmt
        var moment = fixed.dateComponents(parts, from: date)
        moment.timeZone = .gmt
        return moment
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
                // When time ran out iOS has its answer already, from the handler below.
                guard !Task.isCancelled else { return }
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = {
                // Cancelling does not stop the refresh under way, so iOS is answered at once: an app
                // that keeps it waiting is stopped and gets fewer refreshes later.
                work.cancel()
                task.setTaskCompleted(success: false)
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
