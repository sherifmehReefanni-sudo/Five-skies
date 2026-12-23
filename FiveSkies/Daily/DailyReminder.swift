import Combine
import SwiftUI
import UserNotifications

/// The reader's choice for the daily reading reminder.
struct DailyReminderSettings: Equatable, Sendable {
    var isOn: Bool
    /// Minutes after local midnight, 0...1439.
    var minuteOfDay: Int

    static let defaultMinuteOfDay = 20 * 60
    static let off = DailyReminderSettings(isOn: false, minuteOfDay: defaultMinuteOfDay)

    var hour: Int { min(23, max(0, minuteOfDay / 60)) }
    var minute: Int { min(59, max(0, minuteOfDay % 60)) }
}

/// The one notification the reminder needs.
struct DailyReminderRequest: Equatable, Sendable {
    let id: String
    let hour: Int
    let minute: Int
    let title: String
    let body: String
}

/// Works out the reminder. Pure: no system calls, no clock.
///
/// The reminder is ONE repeating local notification (a calendar trigger on hour and minute,
/// `repeats: true`), so it takes one of the 64 pending slots iOS allows, however long it runs.
/// It follows the phone's own clock, so after a flight it still rings at the same local time.
/// Its id does not start with any prefix `NotificationPlan.isOwned` knows, so the prayer
/// scheduler never removes it; the prayer plan should be capped at 64 minus `slotsUsed`.
enum DailyReminderPlan {
    static let identifier = "daily-reading"
    static let title = "Time for today's reading"
    static let body = "Your reading for today is ready."
    /// Both keys start with "dailyReading." like the days read, for the backup.
    static let isOnKey = "dailyReading.reminderOn"
    static let minuteKey = "dailyReading.reminderMinute"

    /// The saved choice.
    static func savedSettings(in defaults: UserDefaults) -> DailyReminderSettings {
        let stored = defaults.object(forKey: minuteKey) == nil
            ? DailyReminderSettings.defaultMinuteOfDay
            : defaults.integer(forKey: minuteKey)
        return DailyReminderSettings(
            isOn: defaults.bool(forKey: isOnKey),
            minuteOfDay: min(1439, max(0, stored))
        )
    }

    /// Slots of the 64 taken right now, for the prayer scheduler's budget.
    static func slotsUsed(defaults: UserDefaults = .standard) -> Int {
        slotsUsed(savedSettings(in: defaults))
    }

    /// Pending notification slots the reminder takes: 1 when on, 0 when off.
    static func slotsUsed(_ settings: DailyReminderSettings) -> Int {
        settings.isOn ? 1 : 0
    }

    /// The request to schedule, or nil when the reminder is off.
    /// `isPrivate` gives the same plain wording the prayer alerts use in private mode.
    static func request(settings: DailyReminderSettings, isPrivate: Bool) -> DailyReminderRequest? {
        guard settings.isOn else { return nil }
        return DailyReminderRequest(
            id: identifier,
            hour: settings.hour,
            minute: settings.minute,
            title: isPrivate ? NotificationPlan.privateTitle : title,
            body: isPrivate ? NotificationPlan.privateBody : body
        )
    }
}

/// The small door to the system's notifications, so the store can be tested without them.
protocol DailyReminderScheduling {
    /// Schedules the request, replacing the one before it; nil removes the reminder.
    func apply(_ request: DailyReminderRequest?)
    /// Asks for permission to show alerts when it has not been asked yet.
    func requestPermission(_ completion: @escaping (Bool) -> Void)
}

/// Schedules through UNUserNotificationCenter. Does nothing when disabled (fixed phase UI
/// tests or the unit test host), the same rule `NotificationScheduler` follows.
struct SystemDailyReminderScheduler: DailyReminderScheduling {
    let isEnabled: Bool

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    init(launch: LaunchOptions) {
        self.init(isEnabled: launch.fixedPhase == nil && !launch.isUnitTestHost)
    }

    func apply(_ request: DailyReminderRequest?) {
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        guard let request else {
            center.removePendingNotificationRequests(withIdentifiers: [DailyReminderPlan.identifier])
            return
        }
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = UNNotificationSound.default
        var components = DateComponents()
        components.hour = request.hour
        components.minute = request.minute
        // One repeating request: it replaces the pending one with the same id.
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger), withCompletionHandler: nil)
    }

    func requestPermission(_ completion: @escaping (Bool) -> Void) {
        guard isEnabled else {
            completion(false)
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }
}

/// Saves the reminder choice and keeps the one notification in step with it.
@MainActor
final class DailyReminderStore: ObservableObject {
    static let shared = DailyReminderStore(
        defaults: .standard,
        scheduler: SystemDailyReminderScheduler(launch: LaunchOptions())
    )

    @Published private(set) var settings: DailyReminderSettings
    /// True after the reader turned the reminder on but alerts are not allowed for the app.
    @Published private(set) var wasRefused = false

    private let defaults: UserDefaults
    private let scheduler: DailyReminderScheduling
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults, scheduler: DailyReminderScheduling) {
        self.defaults = defaults
        self.scheduler = scheduler
        settings = DailyReminderPlan.savedSettings(in: defaults)
        restoreObserver = RestoreObserver.observe { [weak self] in
            self?.reload()
        }
    }

    /// Reads the saved choice again after a backup was restored, and schedules it on this phone.
    func reload() {
        settings = DailyReminderPlan.savedSettings(in: defaults)
        let isPrivate = defaults.bool(forKey: AppSettings.Keys.privateReminders)
        sync(isPrivate: isPrivate)
        if settings.isOn {
            // A new phone may not allow alerts yet.
            askThenSync(isPrivate: isPrivate)
        } else {
            wasRefused = false
        }
    }

    /// Turns the reminder on or off. Turning it on asks for permission the first time.
    func setOn(_ isOn: Bool, isPrivate: Bool) {
        guard isOn else {
            wasRefused = false
            update(DailyReminderSettings(isOn: false, minuteOfDay: settings.minuteOfDay), isPrivate: isPrivate)
            return
        }
        update(DailyReminderSettings(isOn: true, minuteOfDay: settings.minuteOfDay), isPrivate: isPrivate)
        askThenSync(isPrivate: isPrivate)
    }

    /// Asks for permission when it has not been asked yet, then schedules again.
    private func askThenSync(isPrivate: Bool) {
        scheduler.requestPermission { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.wasRefused = !granted
                self.sync(isPrivate: isPrivate)
            }
        }
    }

    func setTime(minuteOfDay: Int, isPrivate: Bool) {
        let clamped = min(1439, max(0, minuteOfDay))
        guard clamped != settings.minuteOfDay else { return }
        update(DailyReminderSettings(isOn: settings.isOn, minuteOfDay: clamped), isPrivate: isPrivate)
    }

    /// Schedules or removes the notification to match the saved choice. Safe to call often:
    /// the request replaces itself. Call when the private wording setting changes.
    func sync(isPrivate: Bool) {
        scheduler.apply(DailyReminderPlan.request(settings: settings, isPrivate: isPrivate))
    }

    private func update(_ next: DailyReminderSettings, isPrivate: Bool) {
        settings = next
        defaults.set(next.isOn, forKey: DailyReminderPlan.isOnKey)
        defaults.set(next.minuteOfDay, forKey: DailyReminderPlan.minuteKey)
        sync(isPrivate: isPrivate)
    }
}

/// The reminder's switch and time, for the plan screen.
@MainActor
struct DailyReminderCard: View {
    @ObservedObject private var store: DailyReminderStore
    @EnvironmentObject private var settings: AppSettings

    private let calendar = Calendar.current

    init(store: DailyReminderStore) {
        _store = ObservedObject(wrappedValue: store)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.isOn },
                set: { store.setOn($0, isPrivate: settings.privateReminders) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily reminder")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                    Text("One quiet reminder at a time you choose.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(FSColor.accent)
            .accessibilityIdentifier("readingReminderToggle")
            if store.settings.isOn {
                DatePicker(
                    "Time",
                    selection: Binding(
                        get: { Self.date(minuteOfDay: store.settings.minuteOfDay, calendar: calendar) },
                        set: { store.setTime(minuteOfDay: Self.minuteOfDay($0, calendar: calendar), isPrivate: settings.privateReminders) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .accessibilityIdentifier("readingReminderTime")
            }
            if store.wasRefused && store.settings.isOn {
                Text("Alerts are off for Five Skies in iPhone Settings. Turn them on there to get this reminder.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("readingReminderRefused")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityIdentifier("readingReminderCard")
    }

    /// Today at that minute of the day, for the time picker.
    static func date(minuteOfDay: Int, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: Date())
        return calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: start) ?? start
    }

    static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
