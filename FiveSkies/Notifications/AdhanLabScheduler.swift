import Foundation
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
import ActivityKit
import SwiftUI
#endif

// The "Adhan sound test" lab. It answers one question on a real iPhone: does an AlarmKit alarm
// play a long custom sound in full, locked and on silent? Nothing here is a real adhan.
// The two sound files are synthetic chimes made by a script (sine beeps, no voice):
// 16 bit Linear PCM, mono, 8000 Hz, in a .caf file, in FiveSkies/Resources/Sounds.
// XcodeGen copies them flat into the main bundle root, which is where both
// UNNotificationSound and AlarmKit's AlertSound.named look.

/// One bundled test sound. Each segment starts with a group of short beeps (segment 1 has
/// one beep, segment 2 has two, and so on) and then holds a quiet steady tone.
struct AdhanLabSound: Equatable {
    /// The file name with its extension, as it sits in the main bundle.
    let fileName: String
    let totalSeconds: Double
    /// How many segments, which is also how many beep groups, the file has.
    let groups: Int

    /// The 3 minute file for the alarm test: six 30 second segments.
    static let long = AdhanLabSound(fileName: "adhanlab-long.caf", totalSeconds: 180, groups: 6)
    /// The 29 second file for the notification test: two segments.
    static let short = AdhanLabSound(fileName: "adhanlab-short.caf", totalSeconds: 29, groups: 2)

    /// Seconds from the start of a segment to its first beep.
    static let beepLeadIn = 1.0
    /// Seconds from the start of one beep to the start of the next in a group.
    static let beepSpacing = 0.6

    var segmentSeconds: Double {
        groups > 0 ? totalSeconds / Double(groups) : totalSeconds
    }

    /// "adhanlab-long" for Bundle lookups.
    var resourceName: String {
        (fileName as NSString).deletingPathExtension
    }

    /// "caf" for Bundle lookups.
    var resourceExtension: String {
        (fileName as NSString).pathExtension
    }

    /// When segment `group` (1 based) starts, in seconds; nil when there is no such group.
    func segmentStart(group: Int) -> Double? {
        guard group >= 1, group <= groups else { return nil }
        return Double(group - 1) * segmentSeconds
    }

    /// The start time of every beep in `group` (1 based), in seconds. Group k has k beeps.
    func beepStarts(group: Int) -> [Double] {
        guard let start = segmentStart(group: group) else { return [] }
        return (0..<group).map { start + Self.beepLeadIn + Double($0) * Self.beepSpacing }
    }

    /// Which group's segment is playing at `seconds`; nil before the start or after the end.
    func group(at seconds: Double) -> Int? {
        guard seconds >= 0, seconds < totalSeconds, segmentSeconds > 0 else { return nil }
        return min(groups, Int(seconds / segmentSeconds) + 1)
    }

    /// Roughly how many seconds played when the last beep group heard was `group`:
    /// at least up to that group's last beep, and less than the next group's first beep.
    func secondsHeard(lastGroup group: Int) -> ClosedRange<Double>? {
        guard let last = beepStarts(group: group).last else { return nil }
        let upper = beepStarts(group: group + 1).first ?? totalSeconds
        return last...upper
    }
}

/// What the owner heard in one test.
enum AdhanLabOutcome: Equatable {
    case notTested
    case playedAll
    /// The sound stopped early; `lastGroup` is the last beep group heard.
    case stoppedEarly(lastGroup: Int)
    case noSound
    case defaultTone

    /// A short code for UserDefaults.
    var storageValue: String {
        switch self {
        case .notTested: return ""
        case .playedAll: return "all"
        case .stoppedEarly(let lastGroup): return "early-\(lastGroup)"
        case .noSound: return "none"
        case .defaultTone: return "default"
        }
    }

    init(storageValue: String) {
        switch storageValue {
        case "all": self = .playedAll
        case "none": self = .noSound
        case "default": self = .defaultTone
        default:
            let prefix = "early-"
            if storageValue.hasPrefix(prefix),
               let group = Int(storageValue.dropFirst(prefix.count)),
               group >= 1 {
                self = .stoppedEarly(lastGroup: group)
            } else {
                self = .notTested
            }
        }
    }

    /// The outcome in plain words, for a test that used `sound`.
    func text(for sound: AdhanLabSound) -> String {
        switch self {
        case .notTested:
            return "not tested yet"
        case .playedAll:
            return "played all \(sound.groups) beep groups"
        case .stoppedEarly(let lastGroup):
            var line = "stopped early, last heard group \(lastGroup) of \(sound.groups)"
            if let range = sound.secondsHeard(lastGroup: lastGroup) {
                line += " (about \(Int(range.lowerBound)) to \(Int(range.upperBound)) seconds)"
            }
            return line
        case .noSound:
            return "no sound"
        case .defaultTone:
            return "only the default tone"
        }
    }
}

/// Pure parts of the lab: ids, delays, keys and the summary text.
enum AdhanLabPlan {
    /// The lab's AlarmKit ids share this prefix. It differs from the night alarm prefix
    /// ("5E7A1A40-..."), so the night alarm sync, which only touches ids it owns, never
    /// cancels the lab alarm, and the lab never cancels a night alarm.
    static let alarmIDPrefix = "AD4A71AB-0000-4000-8000-"
    /// The one lab alarm. Scheduling again replaces it.
    static let alarmIDString = alarmIDPrefix + "000000000001"

    static var alarmID: UUID? {
        UUID(uuidString: alarmIDString)
    }

    static func isLabAlarm(_ id: UUID) -> Bool {
        id.uuidString.uppercased().hasPrefix(alarmIDPrefix)
    }

    /// The lab's notification id. It does not start with any prefix NotificationPlan owns,
    /// so a prayer reschedule leaves it alone.
    static let notificationID = "adhanlab-notification"

    /// Minutes from now the owner can pick.
    static let delayOptions = [1, 2, 5]
    static let defaultDelay = 1

    static let alarmResultKey = "adhanLab.alarmResult"
    static let notificationResultKey = "adhanLab.notificationResult"

    static func fireDate(minutes: Int, now: Date) -> Date {
        now.addingTimeInterval(Double(max(1, minutes)) * 60)
    }

    /// The lines the owner reads back to us.
    static func summary(alarm: AdhanLabOutcome, notification: AdhanLabOutcome) -> String {
        let alarmLine = "Alarm test (3 minute sound): " + alarm.text(for: .long) + "."
        let notificationLine = "Notification test (29 second sound): " + notification.text(for: .short) + "."
        return alarmLine + "\n" + notificationLine
    }
}

/// How a scheduling tap went.
enum AdhanLabScheduleResult: Equatable {
    case scheduled(Date)
    case needsNewerSystem
    case notAllowed
    case soundMissing
    case failed

    var isScheduled: Bool {
        if case .scheduled = self { return true }
        return false
    }
}

/// Schedules and cancels the lab's one alarm and one notification.
enum AdhanLabScheduler {
    /// True when this iPhone can run the alarm test (iOS 26 or later).
    static var alarmTestSupported: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return true
        }
        #endif
        return false
    }

    static func isBundled(_ sound: AdhanLabSound) -> Bool {
        Bundle.main.url(forResource: sound.resourceName, withExtension: sound.resourceExtension) != nil
    }

    /// Schedules one AlarmKit alarm `minutes` from `now` that plays the long test sound.
    /// Asks for alarm permission through the same path as the night alarm.
    @MainActor
    static func scheduleAlarm(minutes: Int, now: Date) async -> AdhanLabScheduleResult {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard isBundled(.long) else { return .soundMissing }
            guard await NightAlarmBridge.requestAuthorization() else { return .notAllowed }
            return await AdhanLabAlarmKit.schedule(at: AdhanLabPlan.fireDate(minutes: minutes, now: now))
        }
        #endif
        return .needsNewerSystem
    }

    /// Schedules one local notification `minutes` from `now` that plays the short test sound.
    static func scheduleNotification(minutes: Int, now: Date) async -> AdhanLabScheduleResult {
        guard isBundled(.short) else { return .soundMissing }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return .notAllowed }

        let content = UNMutableNotificationContent()
        content.title = "Sound test"
        content.body = "Count the beep groups. This is the 29 second test sound."
        content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: AdhanLabSound.short.fileName))
        let fire = AdhanLabPlan.fireDate(minutes: minutes, now: now)
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, fire.timeIntervalSince(now)),
            repeats: false
        )
        let request = UNNotificationRequest(identifier: AdhanLabPlan.notificationID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return .scheduled(fire)
        } catch {
            return .failed
        }
    }

    /// Cancels the lab alarm and the lab notification. Touches nothing else.
    @MainActor
    static func cancelAll() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [AdhanLabPlan.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [AdhanLabPlan.notificationID])
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            AdhanLabAlarmKit.cancel()
        }
        #endif
    }
}

#if canImport(AlarmKit)
/// No extra data; AlarmKit requires a metadata type.
@available(iOS 26.0, *)
struct AdhanLabMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
enum AdhanLabAlarmKit {
    @MainActor
    static func schedule(at fireDate: Date) async -> AdhanLabScheduleResult {
        guard let id = AdhanLabPlan.alarmID else { return .failed }
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else { return .notAllowed }
        // Replace an earlier lab alarm; night alarms have another prefix and are not touched.
        cancel()
        do {
            _ = try await manager.schedule(id: id, configuration: configuration(fireDate: fireDate))
            return .scheduled(fireDate)
        } catch {
            return .failed
        }
    }

    @MainActor
    static func cancel() {
        let manager = AlarmManager.shared
        let existing = ((try? manager.alarms) ?? []).filter { AdhanLabPlan.isLabAlarm($0.id) }
        for alarm in existing {
            try? manager.cancel(id: alarm.id)
        }
    }

    private static func configuration(fireDate: Date) -> AlarmManager.AlarmConfiguration<AdhanLabMetadata> {
        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        let alert = AlarmPresentation.Alert(title: "Sound test", stopButton: stop)
        let attributes = AlarmAttributes<AdhanLabMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: AdhanLabMetadata(),
            tintColor: Color(hex: 0xFFD27A)
        )
        // The name keeps its ".caf": without the extension the system has been seen to
        // play its default tone instead.
        let sound: AlertConfiguration.AlertSound = .named(AdhanLabSound.long.fileName)
        return AlarmManager.AlarmConfiguration<AdhanLabMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            sound: sound
        )
    }
}
#endif
