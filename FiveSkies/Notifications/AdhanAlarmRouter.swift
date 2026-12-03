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

/// Carries "the person opened the app from an adhan alert" to the screen that shows the player.
/// It is also the notification center's delegate, so a tap on one of this module's
/// notifications is seen. Notifications that are not ours are handled exactly as before:
/// a tap just opens the app, and nothing is shown while the app is in front.
final class AdhanAlarmRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = AdhanAlarmRouter()

    /// Set when the player should open. The host clears it when the player closes.
    @Published var request: AdhanPlaybackRequest?

    private var isInstalled = false

    /// Starts listening for taps on adhan notifications. Call once, early in launch.
    /// Does nothing in the unit test host and in fixed phase UI tests.
    func install(launch: LaunchOptions = LaunchOptions()) {
        guard !isInstalled, launch.fixedPhase == nil, !launch.isUnitTestHost else { return }
        isInstalled = true
        UNUserNotificationCenter.current().delegate = self
    }

    /// Asks for the player, from the "Play adhan now" button or an alarm's Open button.
    /// Call on the main thread.
    func open(prayer: Prayer?, time: Date? = nil) {
        request = AdhanPlaybackRequest(prayer: prayer, time: time)
    }

    /// The same, from a prayer's raw value. An unknown value opens the player with no prayer name.
    func open(prayerRawValue: String) {
        open(prayer: Prayer(rawValue: prayerRawValue), time: Date())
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
        let fired = response.notification.date
        if AdhanAlarmPlan.isAdhanNotification(identifier),
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let prayer = AdhanAlarmPlan.prayer(fromNotificationID: identifier)
            DispatchQueue.main.async {
                self.open(prayer: prayer, time: fired)
            }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Ours show and sound while the app is open. Others stay hidden, as they were with no delegate.
        if AdhanAlarmPlan.isAdhanNotification(notification.request.identifier) {
            completionHandler([.banner, .list, .sound])
        } else {
            completionHandler([])
        }
    }
}
