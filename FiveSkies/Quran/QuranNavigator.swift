import SwiftUI

/// The four tabs, so any screen can bring one forward.
/// Qibla is no longer a tab: it opens over Today (see `AppRoute`).
enum AppTab: String, Hashable, CaseIterable {
    case today
    case quran
    case learn
    case you
}

/// Where a tab name from a link, a widget or a launch argument leads now.
/// Older names still work: "qibla" opens Today with the Qibla screen on top, and "more" opens You.
struct AppRoute: Equatable {
    /// `-FSOpenTab <name>` opens the app at that place, for links kept from older builds and for UI tests.
    static let launchArgument = "-FSOpenTab"

    let tab: AppTab
    /// True when the Qibla screen should open over Today.
    let presentsQibla: Bool

    init(tab: AppTab, presentsQibla: Bool = false) {
        self.tab = tab
        self.presentsQibla = presentsQibla
    }

    /// The route for a tab name, old or new, in any letter case. nil for a name that was never a tab.
    static func named(_ name: String) -> AppRoute? {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "today":
            return AppRoute(tab: .today)
        case "quran":
            return AppRoute(tab: .quran)
        case "learn":
            return AppRoute(tab: .learn)
        case "qibla":
            return AppRoute(tab: .today, presentsQibla: true)
        case "you", "more":
            return AppRoute(tab: .you)
        default:
            return nil
        }
    }

    /// The route named after `-FSOpenTab`, if it is there and valid.
    static func launchRoute(in arguments: [String]) -> AppRoute? {
        guard let index = arguments.firstIndex(of: launchArgument), arguments.indices.contains(index + 1) else {
            return nil
        }
        return named(arguments[index + 1])
    }
}

/// App-wide requests to show a place in the app. Owned by the lead (round E1).
/// Today's continue card, the now playing bar and Go to call `open(_:)`; the app root switches
/// to the Quran tab and the Quran tab opens the reader at that ayah.
final class QuranNavigator: ObservableObject {
    @Published var selectedTab: AppTab
    /// The reader to show next. The Quran tab clears it once it has opened it.
    @Published var pending: QuranReaderTarget?
    /// True while the Qibla screen is open over Today.
    @Published var showsQibla: Bool

    init(route: AppRoute? = nil) {
        selectedTab = route?.tab ?? .today
        showsQibla = route?.presentsQibla ?? false
    }

    func open(_ target: QuranReaderTarget) {
        pending = target
        selectedTab = .quran
    }

    /// Brings a tab forward, and Qibla over Today when the route asks for it.
    func show(_ route: AppRoute) {
        selectedTab = route.tab
        showsQibla = route.presentsQibla
    }

    /// Opens the Qibla screen over Today, from anywhere.
    func openQibla() {
        show(AppRoute(tab: .today, presentsQibla: true))
    }
}
