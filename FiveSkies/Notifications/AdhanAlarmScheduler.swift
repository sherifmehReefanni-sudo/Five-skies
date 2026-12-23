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
            return "Alarms need iOS 26 or later."
        case .notAllowed:
            return "Not allowed. Check alarms and notifications for Five Skies in iPhone Settings."
        case .soundMissing:
            return "This voice has no sound file for that test."
        case .failed:
            return "The iPhone could not set the test."
        }
    }
}

/// Sets the AlarmKit alarms for the `full` choice (iOS 26 and later) and works out the
/// notifications with the short clip for the `opening` choice and every fallback, which
/// `NotificationScheduler` hands to the notification center together with its own.
/// It cancels only alarms whose ids it owns (see `AdhanAlarmPlan.isOurs`).
/// When disabled (fixed phase UI tests or the unit test host) every method does nothing.
final class AdhanAlarmScheduler: ObservableObject {
    static let shared = AdhanAlarmScheduler(launch: LaunchOptions())

    /// What each prayer really gets after the last sync, for the settings screen.
    @Published private(set) var resolutions: [Prayer: AdhanResolution] = [:]
    @Published private(set) var alarmAccess: AdhanCapability.AlarmAccess = .unsupported

    let isEnabled: Bool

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

    /// Makes the phone's adhan alarms match `settings` for the prayer times in `days` and returns
    /// the notifications to schedule for the other prayers this module owns. Only
    /// `NotificationScheduler` calls it, one refresh at a time, with the days it plans itself.
    /// `calendar` is the place's calendar, used for the day in each id. `slots` is how many
    /// ordinary prayer notifications were displaced, so this module plans no more than that.
    @MainActor
    func sync(
        times days: [PrayerDay],
        settings: AdhanAlarmSettings,
        now: Date,
        calendar: Calendar,
        isPrivate: Bool,
        slots: Int?
    ) async -> [PlannedAdhanAlert] {
        guard isEnabled else { return [] }
        let access = AdhanAlarmKitBridge.access()
        let wanted = AdhanAlarmPlan.plan(
            days: days,
            settings: settings,
            capability: AdhanCapability(alarmAccess: access),
            now: now,
            calendar: calendar,
            slots: slots
        )
        let held = await AdhanAlarmKitBridge.sync(wanted.alarms, isPrivate: isPrivate)
        // Alarms the phone refused become notifications, so no prayer goes unannounced.
        let plan = AdhanAlarmPlan.keepingAlarms(
            in: wanted,
            openingFile: settings.sounds.opening,
            reason: .schedulingFailed,
            where: { held.contains($0.id) }
        )
        alarmAccess = access
        resolutions = plan.resolutions
        return plan.notifications
    }

    /// Cancels the alarms of prayers that were switched off or made silent, and sets nothing. For while the phone
    /// is somewhere the app has no place for yet (`NotificationScheduler`).
    @MainActor
    func cancelUnwantedAlarms(settings: AdhanAlarmSettings) {
        guard isEnabled else { return }
        AdhanAlarmKitBridge.cancel { AdhanAlarmPlan.keepsAlarm($0, settings: settings) == false }
    }

    /// Reads the alarm permission again, for when the adhan screen opens.
    @MainActor
    func refreshAccess() {
        guard isEnabled else { return }
        alarmAccess = AdhanAlarmKitBridge.access()
    }

    /// Asks for the alarm permission (the same one the night alarm uses). Returns true when
    /// alarms are allowed. Call only after the person has read what an alarm does.
    @MainActor
    func requestAlarmAccess() async -> Bool {
        guard isEnabled else { return false }
        let allowed = await NightAlarmBridge.requestAuthorization()
        alarmAccess = AdhanAlarmKitBridge.access()
        return allowed
    }

    /// Schedules one test alarm, one minute from `now`, with the whole file of the chosen voice.
    @MainActor
    func scheduleTestAlarm(settings: AdhanAlarmSettings, now: Date) async -> AdhanTestResult {
        guard isEnabled else { return .failed }
        guard Self.alarmsSupported else { return .needsNewerSystem }
        guard let file = settings.sounds.full else { return .soundMissing }
        guard await requestAlarmAccess() else { return .notAllowed }
        let fire = AdhanAlarmPlan.testFireDate(now: now)
        return await AdhanAlarmKitBridge.scheduleTest(at: fire, soundFile: file) ? .scheduled(fire) : .failed
    }

    /// Schedules one test notification, one minute from `now`, with the short clip.
    func scheduleTestNotification(settings: AdhanAlarmSettings, now: Date) async -> AdhanTestResult {
        guard isEnabled else { return .failed }
        guard let file = settings.sounds.opening else { return .soundMissing }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return .notAllowed }

        let content = UNMutableNotificationContent()
        content.title = "Alert test"
        content.body = "This is how the short sound plays."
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

    /// Makes this module's AlarmKit alarms match `alarms` (nearest first). Returns the plan ids of
    /// the ones the phone now holds.
    @MainActor
    static func sync(_ alarms: [PlannedAdhanAlert], isPrivate: Bool) async -> Set<String> {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await AdhanAlarmKit.sync(alarms, isPrivate: isPrivate)
        }
        #endif
        return []
    }

    /// Cancels this module's alarms that match, but never the one ringing now.
    @MainActor
    static func cancel(where matches: (UUID) -> Bool) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let book = AdhanAlarmKit.book { _ in }
            for entry in book.entries() where !entry.isRinging && matches(entry.id) {
                book.cancel(entry.id)
            }
        }
        #endif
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

/// Runs when the person taps Open on a ringing adhan alarm: stops the alarm and brings the app
/// forward. A custom button does not stop an alarm by itself (Apple: "without mutating the alarm
/// state"), so without the stop the alarm would keep sounding over the player.
@available(iOS 26.0, *)
struct AdhanAlarmOpenIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open Five Skies"
    static var openAppWhenRun: Bool = true

    /// The prayer's raw value, or an empty string for the test alarm.
    @Parameter(title: "Prayer")
    var prayer: String

    /// The AlarmKit id of the alarm the button belongs to.
    @Parameter(title: "Alarm")
    var alarmID: String

    init(prayer: String, alarmID: String) {
        self.prayer = prayer
        self.alarmID = alarmID
    }

    init() {
        self.prayer = ""
        self.alarmID = ""
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: id)
        }
        let raw = prayer
        await MainActor.run {
            AdhanAlarmRouter.shared.openFromAlarm(prayerRawValue: raw)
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

    /// Our alarms on the phone, never the test alarm.
    @MainActor
    static func book(add: @escaping @MainActor (UUID) async throws -> Void) -> AlarmBook {
        AlarmBook(
            entries: {
                ((try? AlarmManager.shared.alarms) ?? [])
                    .filter { AdhanAlarmPlan.isOurs($0.id) && !AdhanAlarmPlan.isTestAlarm($0.id) }
                    .map { AlarmBook.Entry(id: $0.id, isRinging: $0.isRinging) }
            },
            cancel: { try? AlarmManager.shared.cancel(id: $0) },
            add: add
        )
    }

    @MainActor
    static func sync(_ alarms: [PlannedAdhanAlert], isPrivate: Bool) async -> Set<String> {
        let state = AlarmManager.shared.authorizationState
        // Never asked: nothing of ours can exist, and asking happens only from the adhan screen.
        if state == .notDetermined { return [] }

        var items: [UUID: PlannedAdhanAlert] = [:]
        var wanted: [WantedAlarm] = []
        for item in alarms {
            guard let id = AdhanAlarmPlan.alarmID(for: item), item.soundFile != nil else { continue }
            items[id] = item
            wanted.append(WantedAlarm(id: id, signature: AdhanAlarmPlan.signature(for: item, isPrivate: isPrivate)))
        }
        let planned = items
        let book = Self.book { id in
            guard let item = planned[id], let file = item.soundFile else { return }
            _ = try await AlarmManager.shared.schedule(
                id: id,
                configuration: configuration(
                    id: id,
                    fireDate: item.fireDate,
                    prayer: item.prayer,
                    soundFile: file,
                    isPrivate: isPrivate
                )
            )
        }
        guard state == .authorized else {
            AlarmKeeper.clear(book, defaults: .standard, signaturesKey: AdhanAlarmKitBridge.signaturesKey)
            return []
        }
        let held = await AlarmKeeper.sync(
            wanted, in: book, defaults: .standard, signaturesKey: AdhanAlarmKitBridge.signaturesKey
        )
        return Set(held.compactMap { planned[$0]?.id })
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
                configuration: configuration(id: id, fireDate: fireDate, prayer: nil, soundFile: soundFile, isPrivate: false)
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
        id: UUID,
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
        // A fixed moment. AlarmKit's other schedule is an hour and a minute with no date ("the time at
        // which the alarm will alert", once or on weekdays), so it cannot say "5:52 on the 26th".
        // After a flight these ring at the old place's moment until the app is opened there.
        // The name keeps its extension: without it the system has been seen to play its default tone.
        let sound: AlertConfiguration.AlertSound = .named(soundFile)
        return AlarmManager.AlarmConfiguration<AdhanAlarmMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            secondaryIntent: AdhanAlarmOpenIntent(prayer: prayer?.rawValue ?? "", alarmID: id.uuidString),
            sound: sound
        )
    }

    /// Literal titles, as AlarmKit takes a LocalizedStringResource. Private mode says only "Alarm".
    private static func alert(prayer: Prayer?, isPrivate: Bool) -> AlarmPresentation.Alert {
        guard let prayer else { return alert(title: "Alert test") }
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
