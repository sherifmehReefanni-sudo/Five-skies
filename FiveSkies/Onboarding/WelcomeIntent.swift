import Foundation

/// The answer to "What brings you here?" on the first screen. Optional: no answer is fine.
/// Other features can read it through `WelcomeIntentStore` to decide how much to explain.
///
/// It maps onto the existing "New to Islam" setting instead of adding a second switch:
/// `exploring` turns that setting on, the other two leave it off. The setting stays the
/// truth if the user later changes it in Settings (see `resolved(storedRawValue:newToIslam:)`).
enum WelcomeIntent: String, CaseIterable, Identifiable, Codable {
    /// New to Islam, or looking around.
    case exploring
    /// Coming back to practice after time away.
    case returning
    /// Prays and reads regularly.
    case regular

    /// In the "settings." prefix, so it travels with the settings backup.
    static let storageKey = "settings.welcomeIntent"

    /// The question the three choices answer.
    static let question = "What brings you here?"

    /// The line under the choices.
    static let note = "This only changes how much the app explains. You can change it in Settings."

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exploring: return "I am new to Islam or exploring"
        case .returning: return "I am coming back to my practice"
        case .regular: return "I pray and read regularly"
        }
    }

    var symbol: String {
        switch self {
        case .exploring: return "sunrise"
        case .returning: return "arrow.uturn.backward"
        case .regular: return "book"
        }
    }

    /// The first choice keeps the identifier of the switch it replaced.
    var identifier: String {
        switch self {
        case .exploring: return "firstRunNewToIslam"
        case .returning, .regular: return "welcomeChoice-\(rawValue)"
        }
    }

    /// Whether choosing this turns on the "New to Islam" setting (plain labels, tap to explain).
    var turnsOnNewToIslam: Bool {
        self == .exploring
    }

    /// Whether features should start small and explain themselves: true for people who are
    /// new and for people who are coming back.
    var prefersGentleStart: Bool {
        switch self {
        case .exploring, .returning: return true
        case .regular: return false
        }
    }

    /// The intent to act on, from what was stored and the "New to Islam" setting as it is now.
    /// - The setting on always means `exploring`, whatever was stored.
    /// - The setting off with `exploring` stored means the user switched it off later: unknown.
    /// - Otherwise the stored answer, or nil when there is none or it is not a known value.
    static func resolved(storedRawValue: String?, newToIslam: Bool) -> WelcomeIntent? {
        if newToIslam {
            return .exploring
        }
        guard let stored = storedRawValue.flatMap(WelcomeIntent.init(rawValue:)) else {
            return nil
        }
        return stored == .exploring ? nil : stored
    }
}

/// Reads and writes the stored answer. Reading also looks at the "New to Islam" setting.
struct WelcomeIntentStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The answer exactly as stored, or nil.
    var storedIntent: WelcomeIntent? {
        defaults.string(forKey: WelcomeIntent.storageKey).flatMap(WelcomeIntent.init(rawValue:))
    }

    /// The answer to act on now. See `WelcomeIntent.resolved(storedRawValue:newToIslam:)`.
    var intent: WelcomeIntent? {
        WelcomeIntent.resolved(
            storedRawValue: defaults.string(forKey: WelcomeIntent.storageKey),
            newToIslam: defaults.object(forKey: AppSettings.Keys.newToIslam) as? Bool ?? false
        )
    }

    /// Stores the answer, or clears it with nil. Does not touch the "New to Islam" setting:
    /// the caller sets that through `AppSettings`, so the rest of the app hears about it.
    func setIntent(_ intent: WelcomeIntent?) {
        if let intent = intent {
            defaults.set(intent.rawValue, forKey: WelcomeIntent.storageKey)
        } else {
            defaults.removeObject(forKey: WelcomeIntent.storageKey)
        }
    }
}
