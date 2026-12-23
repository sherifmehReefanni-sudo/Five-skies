import Foundation
import UserNotifications

/// A request to show the adhan player. `prayer` is nil for a test.
struct AdhanPlaybackRequest: Equatable, Identifiable {
    let id: UUID
    let prayer: Prayer?
    /// When the alert fired, when known.
    let time: Date?

    init(prayer: Prayer?, time: Date?, id: UUID = UUID()) {
        self.id = id
        self.prayer = prayer
        self.time = time
    }
}

/// What a tap on one of the app's alerts leads to. Pure, because a notification response
/// cannot be made in a test.
enum AlertTap: Equatable {
    /// The adhan player over the whole app. `nil` is the test alert.
    case player(Prayer?)
    /// The Today tab, where the prayer times and today's reading are.
    case today
    /// Swiped away, or an alert this version does not know: nothing to show.
    case nothing

    /// `isDefaultAction` is true when the alert itself was tapped. `hasRecording` is true when
    /// the chosen voice is a recording: with only the chime there is nothing more to hear in the
    /// player, so the tap goes to the prayer times.
    static func destination(identifier: String, isDefaultAction: Bool, hasRecording: Bool) -> AlertTap {
        guard isDefaultAction else { return .nothing }
        if AdhanAlarmPlan.isAdhanNotification(identifier) {
            return hasRecording ? .player(AdhanAlarmPlan.prayer(fromNotificationID: identifier)) : .today
        }
        if NotificationPlan.isOwned(identifier) || identifier == DailyReminderPlan.identifier {
            return .today
        }
        return .nothing
    }
}

/// Carries "the person opened the app from an alert" to the root view, which shows the adhan
/// player or brings the right tab forward (`AdhanPlaybackHost`).
/// It is the app's only notification center delegate, so it answers for every alert the app
/// sends: prayer alerts, reminders, "ends soon" alerts, the night alarm and the daily reading.
final class AdhanAlarmRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = AdhanAlarmRouter()

    /// Set when the player should open. The host clears it when the player closes.
    @Published var request: AdhanPlaybackRequest?
    /// Set when a tap should bring a tab forward. The host clears it once it has.
    @Published var tab: AppTab?

    private var isInstalled = false

    /// Starts listening for taps on the app's alerts. Call once, early in launch: a tap that
    /// starts the app is delivered only if the delegate is set before launching ends.
    /// Does nothing in the unit test host and in fixed phase UI tests.
    func install(launch: LaunchOptions = LaunchOptions()) {
        guard !isInstalled, launch.fixedPhase == nil, !launch.isUnitTestHost else { return }
        isInstalled = true
        UNUserNotificationCenter.current().delegate = self
    }

    /// Asks for the player.
    /// Call on the main thread.
    func open(prayer: Prayer?, time: Date? = nil) {
        request = AdhanPlaybackRequest(prayer: prayer, time: time)
    }

    /// The Open button of a ringing alarm. An unknown or empty value is the test alarm.
    /// Call on the main thread.
    func openFromAlarm(prayerRawValue: String, hasRecording: Bool = AdhanAlarmStore.shared.voiceKind == .adhan) {
        // An alarm's button brings nothing with the launch, so the opening moment is told here.
        IntroLaunchRecorder.shared.note(.notification)
        if hasRecording {
            open(prayer: Prayer(rawValue: prayerRawValue), time: Date())
        } else {
            tab = .today
        }
    }

    /// Acts on a tap. Call on the main thread.
    func follow(_ tap: AlertTap, time: Date?) {
        switch tap {
        case .player(let prayer): open(prayer: prayer, time: time)
        case .today: tab = .today
        case .nothing: break
        }
    }

    func close() {
        request = nil
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        let isDefaultAction = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let fired = response.notification.date
        DispatchQueue.main.async {
            let tap = AlertTap.destination(
                identifier: identifier,
                isDefaultAction: isDefaultAction,
                hasRecording: AdhanAlarmStore.shared.voiceKind == .adhan
            )
            self.follow(tap, time: fired)
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Every alert also shows while the app is open: someone reading when the time for a prayer
        // comes needs it as much as someone whose phone is locked. A silent alert has no sound of
        // its own, so `.sound` adds none.
        completionHandler([.banner, .list, .sound])
    }
}
