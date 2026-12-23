import Foundation
#if canImport(AlarmKit)
import AlarmKit
import SwiftUI
#endif

/// Hands the night alarm to AlarmKit on iOS 26 and later.
/// On earlier versions, or when AlarmKit is not authorized, every call reports false
/// and the scheduler falls back to a time-sensitive notification.
enum NightAlarmBridge {
    /// Asks for AlarmKit permission if it has not been asked yet. Call only when the user turns
    /// the night alarm on. Returns true when AlarmKit may schedule alarms.
    @MainActor
    static func requestAuthorization() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await NightAlarmKitScheduler.requestAuthorization()
        }
        #endif
        return false
    }

    /// Makes this app's AlarmKit alarms match `alarms`. When `enabled` is false, cancels ours.
    /// Returns the plan ids of the nights AlarmKit now holds; the others need a notification.
    /// `isPrivate` (plan N6) titles the alarm "Alarm" instead of "Night alarm".
    @MainActor
    static func sync(_ alarms: [PlannedNightAlarm], enabled: Bool, isPrivate: Bool = false) async -> Set<String> {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await NightAlarmKitScheduler.sync(alarms, enabled: enabled, isPrivate: isPrivate)
        }
        #endif
        return []
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
extension Alarm {
    /// True while the alarm is sounding.
    var isRinging: Bool {
        if case .alerting = state { return true }
        return false
    }
}

/// No extra data; AlarmKit requires a metadata type.
@available(iOS 26.0, *)
struct NightAlarmMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
enum NightAlarmKitScheduler {
    /// Our alarm ids share this prefix; the rest of the id is the ring day as digits,
    /// so the same night always gets the same id.
    static let idPrefix = "5E7A1A40-0000-4000-8000-"
    /// UserDefaults key: what each night alarm on the phone was made from (id to signature).
    static let signaturesKey = "nightAlarm.scheduledSignatures"

    /// A stable id for an alarm, from its "night-yyyy-MM-dd" plan id.
    static func alarmID(for alarm: PlannedNightAlarm) -> UUID? {
        let digits = alarm.id.filter { $0.isNumber }
        guard digits.count == 8 else { return nil }
        return UUID(uuidString: idPrefix + "0000" + digits)
    }

    static func isOurs(_ id: UUID) -> Bool {
        id.uuidString.uppercased().hasPrefix(idPrefix)
    }

    @MainActor
    static func requestAuthorization() async -> Bool {
        let manager = AlarmManager.shared
        let state = manager.authorizationState
        if state == .authorized { return true }
        if state == .denied { return false }
        do {
            return try await manager.requestAuthorization() == .authorized
        } catch {
            return false
        }
    }

    @MainActor
    static func sync(_ alarms: [PlannedNightAlarm], enabled: Bool, isPrivate: Bool) async -> Set<String> {
        let state = AlarmManager.shared.authorizationState
        // Never asked: nothing of ours can exist, and asking happens only from settings.
        if state == .notDetermined { return [] }

        var items: [UUID: PlannedNightAlarm] = [:]
        var wanted: [WantedAlarm] = []
        for item in alarms {
            guard let id = alarmID(for: item) else { continue }
            items[id] = item
            wanted.append(WantedAlarm(id: id, signature: NightAlarmPlan.signature(for: item, isPrivate: isPrivate)))
        }
        let planned = items
        let book = AlarmBook(
            entries: {
                ((try? AlarmManager.shared.alarms) ?? [])
                    .filter { isOurs($0.id) }
                    .map { AlarmBook.Entry(id: $0.id, isRinging: $0.isRinging) }
            },
            cancel: { try? AlarmManager.shared.cancel(id: $0) },
            add: { id in
                guard let item = planned[id] else { return }
                _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration(for: item, isPrivate: isPrivate))
            }
        )
        guard enabled, state == .authorized else {
            AlarmKeeper.clear(book, defaults: .standard, signaturesKey: signaturesKey)
            return []
        }
        let held = await AlarmKeeper.sync(wanted, in: book, defaults: .standard, signaturesKey: signaturesKey)
        return Set(held.compactMap { planned[$0]?.id })
    }

    private static func configuration(for item: PlannedNightAlarm, isPrivate: Bool) -> AlarmManager.AlarmConfiguration<NightAlarmMetadata> {
        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        // Literal titles, as AlarmKit takes a LocalizedStringResource. Private mode says only "Alarm".
        let alert: AlarmPresentation.Alert
        if isPrivate {
            alert = AlarmPresentation.Alert(title: "Alarm", stopButton: stop)
        } else {
            alert = AlarmPresentation.Alert(title: "Night alarm", stopButton: stop)
        }
        let attributes = AlarmAttributes<NightAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: NightAlarmMetadata(),
            tintColor: Color(hex: 0xFFD27A)
        )
        return AlarmManager.AlarmConfiguration<NightAlarmMetadata>.alarm(
            schedule: .fixed(item.fireDate),
            attributes: attributes
        )
    }
}
#endif
