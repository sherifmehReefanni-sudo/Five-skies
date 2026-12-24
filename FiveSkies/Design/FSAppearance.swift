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
        case .auto: return "Auto: follows the sky outside"
        case .light: return "Light: always day"
        case .dark: return "Dark: always night"
        }
    }

    /// Auto is the day page from Dhuhr until Maghrib and the night page after it.
    func skin(phase: Prayer) -> FSSkin {
        switch self {
        case .auto: return WorldSky.isDay(phase) ? .iznik : .mihrab
        case .light: return .iznik
        case .dark: return .mihrab
        }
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

/// Works out the skin from the stored appearance and the prayer period, and hands it to everything
/// below, with the window's colour scheme to match. Applied once, at the root of the window.
struct FSSkinEnvironment: ViewModifier {
    @AppStorage(FSAppearance.storageKey) private var appearance: FSAppearance = FSAppearance.defaultAppearance
    @Environment(WorldCamera.self) private var camera

    // Written out because the private properties above would make the memberwise init private.
    init() {}

    func body(content: Content) -> some View {
        let skin = FSSkin.effective(
            appearance: appearance,
            phase: camera.phase,
            arguments: LaunchOptions.processArguments
        )
        return content
            .environment(\.fsSkin, skin)
            .preferredColorScheme(skin.isDark ? ColorScheme.dark : ColorScheme.light)
    }
}
