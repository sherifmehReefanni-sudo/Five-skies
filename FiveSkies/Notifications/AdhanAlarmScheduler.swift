import Foundation
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
import ActivityKit
import AppIntents
import SwiftUI
#endif

/// How a "Test in one minute" tap went.
enum AdhanTestResult: Equatable {
    case scheduled(Date)
    case needsNewerSystem
    case notAllowed
    case soundMissing
    case failed

    var message: String {
        switch self {
        case .scheduled:
            return "Set for one minute from now. Lock the iPhone and listen."
        case .needsNewerSystem:
            return "Full adhan needs iOS 26 or later."
        case .notAllowed:
            return "Not allowed. Check alarms and notifications for Five Skies in iPhone Settings."
        case .soundMissing:
            return "This voice has no sound file for that test."
        case .failed:
            return "The iPhone could not set the test."
        }
    }
}

/// Schedules the adhan alerts: AlarmKit alarms for "Full adhan" (iOS 26 and later) and
/// notifications with the opening clip for "Adhan opening" and for every fallback.
/// It cancels only alarms and notifications whose ids it owns (see `AdhanAlarmPlan.isOurs`).
/// When disabled (fixed phase UI tests or the unit test host) every method does nothing.
final class AdhanAlarmScheduler: ObservableObject {
    static let shared = AdhanAlarmScheduler(launch: LaunchOptions())

    /// What each prayer really gets after the last sync, for the settings screen.
    @Published private(set) var resolutions: [Prayer: AdhanResolution] = [:]
    @Published private(set) var alarmAccess: AdhanCapability.AlarmAccess = .unsupported

    let isEnabled: Bool

    private struct Context {
        let days: [PrayerDay]
        var settings: AdhanAlarmSettings
        let calendar: Calendar
        let isPrivate: Bool
        let slots: Int?
    }

    private var lastContext: Context?
    /// Counts syncs so a slower, older one never overwrites a newer one.
    private var generation = 0
    private var syncTask: Task<Void, Never>?

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    convenience init(launch: LaunchOptions) {
        self.init(isEnabled: launch.fixedPhase == nil && !launch.isUnitTestHost)
    }

    /// True when this iPhone can show app alarms at all (iOS 26 or later).
    static var alarmsSupported: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return true
        }
        #endif
        return false
    }

    /// The one entry point. Makes the phone's adhan alarms and adhan notifications match
    /// `settings` for the prayer times in `times`. Call it whenever times, place, method or
    /// settings change; NotificationScheduler does, with the same days it plans itself.
    /// `calendar` is the place's calendar, used for the day in each id. `slots` is how many
    /// ordinary prayer notifications were displaced, so this module plans no more than that.
    func sync(
        times days: [PrayerDay],
        settings: AdhanAlarmSettings,
        now: Date = Date(),
        calendar: Calendar = .current,
        isPrivate: Bool = false,
        slots: Int? = nil
    ) {
        guard isEnabled else { return }
        lastContext = Context(days: days, settings: settings, calendar: calendar, isPrivate: isPrivate, slots: slots)

        generation += 1
        let current = generation
        let previous = syncTask
        syncTask = Task { @MainActor in
            // One sync at a time, and only the newest one runs.
            await previous?.value
            guard current == self.generation else { return }
            let access = AdhanAlarmKitBridge.access()
            let wanted = AdhanAlarmPlan.plan(
                days: days,
                settings: settings,
                capability: AdhanCapability(alarmAccess: access),
                now: now,
                calendar: calendar,
                slots: slots
            )
            let made = await AdhanAlarmKitBridge.sync(wanted.alarms, isPrivate: isPrivate)
            // Alarms the phone refused become opening notifications, so no prayer goes unannounced.
            let plan = AdhanAlarmPlan.keepingAlarms(
                made,
                in: wanted,
                openingFile: settings.sounds.opening,
                reason: .schedulingFailed
            )
            self.alarmAccess = access
            self.resolutions = plan.resolutions
            guard current == self.generation else { return }
            self.apply(plan.notifications, isPrivate: isPrivate)
        }
    }

    /// Runs the last sync again with new settings (a voice or a choice changed on the adhan screen).
    func settingsChanged(_ settings: AdhanAlarmSettings) {
        guard let context = lastContext else { return }
        // The old slot count is kept, so this never plans more than before. The ordinary plan
        // runs again right after a change and brings the new count.
        sync(
            times: context.days,
            settings: settings,
            now: Date(),
            calendar: context.calendar,
            isPrivate: context.isPrivate,
            slots: context.slots
        )
    }

    /// Reads the alarm permission again, for when the adhan screen opens.
    @MainActor
    func refreshAccess() {
        guard isEnabled else { return }
        alarmAccess = AdhanAlarmKitBridge.access()
    }

    /// Asks for the alarm permission (the same one the night alarm uses). Returns true when
    /// alarms are allowed. Call only after the person has read the Full adhan explanation.
    @MainActor
    func requestAlarmAccess() async -> Bool {
        guard isEnabled else { return false }
        let allowed = await NightAlarmBridge.requestAuthorization()
        alarmAccess = AdhanAlarmKitBridge.access()
        return allowed
    }

    /// Schedules one test alarm, one minute from `now`, with the whole recording of the chosen voice.
    @MainActor
    func scheduleTestAlarm(settings: AdhanAlarmSettings, now: Date) async -> AdhanTestResult {
        guard isEnabled else { return .failed }
        guard Self.alarmsSupported else { return .needsNewerSystem }
        guard let file = settings.sounds.full else { return .soundMissing }
        guard await requestAlarmAccess() else { return .notAllowed }
        let fire = AdhanAlarmPlan.testFireDate(now: now)
        return await AdhanAlarmKitBridge.scheduleTest(at: fire, soundFile: file) ? .scheduled(fire) : .failed
    }

    /// Schedules one test notification, one minute from `now`, with the opening clip.
    func scheduleTestNotification(settings: AdhanAlarmSettings, now: Date) async -> AdhanTestResult {
        guard isEnabled else { return .failed }
        guard let file = settings.sounds.opening else { return .soundMissing }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return .notAllowed }

        let content = UNMutableNotificationContent()
        content.title = "Adhan test"
        content.body = "This is how the opening sounds."
        content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: file))
        let fire = AdhanAlarmPlan.testFireDate(now: now)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fire.timeIntervalSince(now)), repeats: false)
        let request = UNNotificationRequest(identifier: AdhanAlarmPlan.testNotificationID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return .scheduled(fire)
        } catch {
            return .failed
        }
    }

    /// Cancels a waiting test alarm and test notification. Touches nothing else.
    @MainActor
    func cancelTests() {
        guard isEnabled else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [AdhanAlarmPlan.testNotificationID])
        AdhanAlarmKitBridge.cancelTest()
    }

    /// Adds `alerts` to the notification center and removes this module's pending requests that
    /// are not among them. The test notification is left alone.
    private func apply(_ alerts: [PlannedAdhanAlert], isPrivate: Bool) {
        let requests = alerts.map { Self.request(for: $0, isPrivate: isPrivate) }
        let wanted = Set(alerts.map { $0.id })

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let status = settings.authorizationStatus
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            center.getPendingNotificationRequests { pending in
                let stale = pending
                    .map { $0.identifier }
                    .filter { identifier in
                        AdhanAlarmPlan.isAdhanNotification(identifier)
                            && identifier != AdhanAlarmPlan.testNotificationID
                            && (!allowed || !wanted.contains(identifier))
                    }
                if !stale.isEmpty {
                    center.removePendingNotificationRequests(withIdentifiers: stale)
                }
                guard allowed else { return }
                for request in requests {
                    center.add(request, withCompletionHandler: nil)
                }
            }
        }
    }

    private static func request(for alert: PlannedAdhanAlert, isPrivate: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = AdhanAlarmPlan.title(for: alert.prayer, isPrivate: isPrivate)
        content.body = AdhanAlarmPlan.body(for: alert.prayer, isPrivate: isPrivate)
        if let file = alert.soundFile {
            // The name keeps its extension, as the sound test found the system needs.
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: file))
        } else {
            content.sound = UNNotificationSound.default
        }
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: alert.fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger)
    }
}

/// Hands the adhan alarms to AlarmKit on iOS 26 and later. On earlier versions every call
/// reports "nothing set", and the scheduler falls back to notifications.
enum AdhanAlarmKitBridge {
    /// UserDefaults key: what each of our scheduled alarms was made from (id to signature).
    static let signaturesKey = "adhanAlarm.scheduledSignatures"

    @MainActor
    static func access() -> AdhanCapability.AlarmAccess {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return AdhanAlarmKit.access()
        }
        #endif
        return .unsupported
    }

    /// Makes this module's AlarmKit alarms match `alarms` (nearest first). Returns how many of
    /// them, counted from the first, the phone now holds. It stops at the first one refused.
    @MainActor
    static func sync(_ alarms: [PlannedAdhanAlert], isPrivate: Bool) async -> Int {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await AdhanAlarmKit.sync(alarms, isPrivate: isPrivate)
        }
        #endif
        return 0
    }

    @MainActor
    static func scheduleTest(at fireDate: Date, soundFile: String) async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await AdhanAlarmKit.scheduleTest(at: fireDate, soundFile: soundFile)
        }
        #endif
        return false
    }

    @MainActor
    static func cancelTest() {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            AdhanAlarmKit.cancelTest()
        }
        #endif
    }
}

#if canImport(AlarmKit)
/// No extra data; AlarmKit requires a metadata type.
@available(iOS 26.0, *)
struct AdhanAlarmMetadata: AlarmMetadata {}

/// Runs when the person taps Open on a ringing adhan alarm: brings the app forward and asks
/// it to play the recording inside the app.
@available(iOS 26.0, *)
struct AdhanAlarmOpenIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open Five Skies"
    static var openAppWhenRun: Bool = true

    /// The prayer's raw value, or an empty string for the test alarm.
    @Parameter(title: "Prayer")
    var prayer: String

    init(prayer: String) {
        self.prayer = prayer
    }

    init() {
        self.prayer = ""
    }

    func perform() async throws -> some IntentResult {
        let raw = prayer
        await MainActor.run {
            AdhanAlarmRouter.shared.open(prayerRawValue: raw)
        }
        return .result()
    }
}

@available(iOS 26.0, *)
enum AdhanAlarmKit {
    @MainActor
    static func access() -> AdhanCapability.AlarmAccess {
        let state = AlarmManager.shared.authorizationState
        if state == .authorized { return .allowed }
        if state == .denied { return .denied }
        return .notAsked
    }

    @MainActor
    static func sync(_ alarms: [PlannedAdhanAlert], isPrivate: Bool) async -> Int {
        let manager = AlarmManager.shared
        let state = manager.authorizationState
        // Never asked: nothing of ours can exist, and asking happens only from the adhan screen.
        if state == .notDetermined { return 0 }

        let defaults = UserDefaults.standard
        var signatures = (defaults.dictionary(forKey: AdhanAlarmKitBridge.signaturesKey) as? [String: String]) ?? [:]
        // Ours only, and never the test alarm.
        let existing = ((try? manager.alarms) ?? []).filter {
            AdhanAlarmPlan.isOurs($0.id) && !AdhanAlarmPlan.isTestAlarm($0.id)
        }

        guard state == .authorized else {
            for alarm in existing {
                try? manager.cancel(id: alarm.id)
            }
            defaults.removeObject(forKey: AdhanAlarmKitBridge.signaturesKey)
            return 0
        }

        var wanted: [UUID: String] = [:]
        for item in alarms {
            if let id = AdhanAlarmPlan.alarmID(for: item) {
                wanted[id] = AdhanAlarmPlan.signature(for: item, isPrivate: isPrivate)
            }
        }

        // Keep an alarm that is ringing, and one that is already set exactly as wanted.
        var held: Set<UUID> = []
        for alarm in existing {
            if case .alerting = alarm.state {
                held.insert(alarm.id)
                continue
            }
            if let signature = wanted[alarm.id], signatures[alarm.id.uuidString] == signature {
                held.insert(alarm.id)
                continue
            }
            try? manager.cancel(id: alarm.id)
            signatures[alarm.id.uuidString] = nil
        }

        var made = 0
        for item in alarms {
            guard let id = AdhanAlarmPlan.alarmID(for: item), let file = item.soundFile else { break }
            if held.contains(id) {
                made += 1
                continue
            }
            do {
                _ = try await manager.schedule(
                    id: id,
                    configuration: configuration(
                        fireDate: item.fireDate,
                        prayer: item.prayer,
                        soundFile: file,
                        isPrivate: isPrivate
                    )
                )
                signatures[id.uuidString] = wanted[id]
                made += 1
            } catch {
                // The phone refused (for example it holds too many alarms). The nearer alarms
                // that are already set stay; the caller turns the rest into notifications.
                break
            }
        }

        // Forget signatures of alarms that are gone.
        let live = Set(wanted.keys.map { $0.uuidString }).union(held.map { $0.uuidString })
        signatures = signatures.filter { live.contains($0.key) }
        defaults.set(signatures, forKey: AdhanAlarmKitBridge.signaturesKey)
        return made
    }

    @MainActor
    static func scheduleTest(at fireDate: Date, soundFile: String) async -> Bool {
        guard let id = AdhanAlarmPlan.testAlarmID else { return false }
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else { return false }
        cancelTest()
        do {
            _ = try await manager.schedule(
                id: id,
                configuration: configuration(fireDate: fireDate, prayer: nil, soundFile: soundFile, isPrivate: false)
            )
            return true
        } catch {
            return false
        }
    }

    @MainActor
    static func cancelTest() {
        guard let id = AdhanAlarmPlan.testAlarmID else { return }
        let manager = AlarmManager.shared
        let existing = ((try? manager.alarms) ?? []).filter { $0.id == id }
        for alarm in existing {
            try? manager.cancel(id: alarm.id)
        }
    }

    /// The alarm's look: the prayer name, a Stop button and an Open button. No countdown, so no
    /// widget extension is needed. `prayer` nil is the test alarm.
    private static func configuration(
        fireDate: Date,
        prayer: Prayer?,
        soundFile: String,
        isPrivate: Bool
    ) -> AlarmManager.AlarmConfiguration<AdhanAlarmMetadata> {
        let attributes = AlarmAttributes<AdhanAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert(prayer: prayer, isPrivate: isPrivate)),
            metadata: AdhanAlarmMetadata(),
            tintColor: Color(hex: 0xE3C27A)
        )
        // The name keeps its extension: without it the system has been seen to play its default tone.
        let sound: AlertConfiguration.AlertSound = .named(soundFile)
        return AlarmManager.AlarmConfiguration<AdhanAlarmMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            secondaryIntent: AdhanAlarmOpenIntent(prayer: prayer?.rawValue ?? ""),
            sound: sound
        )
    }

    /// Literal titles, as AlarmKit takes a LocalizedStringResource. Private mode says only "Alarm".
    private static func alert(prayer: Prayer?, isPrivate: Bool) -> AlarmPresentation.Alert {
        guard let prayer else { return alert(title: "Adhan test") }
        if isPrivate { return alert(title: "Alarm") }
        switch prayer {
        case .fajr: return alert(title: "Fajr")
        case .dhuhr: return alert(title: "Dhuhr")
        case .asr: return alert(title: "Asr")
        case .maghrib: return alert(title: "Maghrib")
        case .isha: return alert(title: "Isha")
        }
    }

    private static func alert(title: LocalizedStringResource) -> AlarmPresentation.Alert {
        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        let open = AlarmButton(text: "Open", textColor: .white, systemImageName: "arrow.up.forward.app")
        return AlarmPresentation.Alert(
            title: title,
            stopButton: stop,
            secondaryButton: open,
            secondaryButtonBehavior: .custom
        )
    }
}
#endif
