import SwiftUI
import UIKit

/// The appearance choice in Themes. Stored as its raw value under `storageKey`.
enum FSAppearance: String, CaseIterable, Identifiable {
    case auto
    case light
    case dark

    static let storageKey = "appearance.mode"
    static let defaultAppearance = FSAppearance.auto

    var id: String { rawValue }

    /// The short name on the picker.
    var title: String {
        switch self {
        case .auto: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// The plain label under the picker.
    var label: String {
        switch self {
        case .auto: return "Auto: follows your iPhone"
        case .light: return "Light: Iznik"
        case .dark: return "Dark: Mihrab"
        }
    }

    /// Light is Iznik, Dark is Mihrab, Auto follows the iPhone.
    func skin(systemIsDark: Bool) -> FSSkin {
        switch self {
        case .auto: return systemIsDark ? .mihrab : .iznik
        case .light: return .iznik
        case .dark: return .mihrab
        }
    }
}

/// Reads and writes the stored appearance. Same key and format as `@AppStorage(FSAppearance.storageKey)`.
struct FSAppearanceStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var appearance: FSAppearance {
        defaults.string(forKey: FSAppearance.storageKey).flatMap(FSAppearance.init(rawValue:))
            ?? FSAppearance.defaultAppearance
    }

    func setAppearance(_ appearance: FSAppearance) {
        defaults.set(appearance.rawValue, forKey: FSAppearance.storageKey)
    }
}

/// The iPhone's own light or dark setting. Read from the screen, not from the window, because the
/// window is held dark while most screens are still drawn white on a dark sky.
enum FSSystemAppearance {
    static func isDark() -> Bool {
        UIScreen.main.traitCollection.userInterfaceStyle == .dark
    }
}

private struct FSSkinKey: EnvironmentKey {
    static let defaultValue = FSSkin.mihrab
}

extension EnvironmentValues {
    /// The skin to draw with. Set once at the root of the window by `FSSkinEnvironment`.
    var fsSkin: FSSkin {
        get { self[FSSkinKey.self] }
        set { self[FSSkinKey.self] = newValue }
    }
}

/// Works out the skin from the stored appearance and the iPhone setting, and hands it to
/// everything below. Applied once, at the root of the window.
///
/// The window itself stays in the dark colour scheme in both skins for now: every screen that
/// has not been converted to the skin tokens draws white text on a dark sky, and its sheets,
/// forms and navigation bars rely on the dark scheme. Converted screens read `fsSkin` and
/// colour everything themselves. When all screens are converted, set `windowFollowsSkin` to true.
struct FSSkinEnvironment: ViewModifier {
    static let windowFollowsSkin = false

    @AppStorage(FSAppearance.storageKey) private var appearance: FSAppearance = FSAppearance.defaultAppearance
    @Environment(\.scenePhase) private var scenePhase
    @State private var systemIsDark = FSSystemAppearance.isDark()

    // Written out because the private properties above would make the memberwise init private.
    init() {}

    func body(content: Content) -> some View {
        let skin = FSSkin.effective(
            appearance: appearance,
            systemIsDark: systemIsDark,
            arguments: SkyTheme.processArguments
        )
        return content
            .environment(\.fsSkin, skin)
            .preferredColorScheme(Self.windowFollowsSkin && !skin.isDark ? ColorScheme.light : ColorScheme.dark)
            .onAppear {
                refresh()
            }
            .onChange(of: scenePhase) { _, _ in
                // The iPhone setting can only change while the app is away or behind Control Centre.
                refresh()
            }
    }

    private func refresh() {
        let now = FSSystemAppearance.isDark()
        if now != systemIsDark {
            systemIsDark = now
        }
    }
}
