import Foundation

/// The words on the location pill, shared by the Today and Qibla tabs.
enum LocationPillText {
    static let locating = "Locating\u{2026}"
    static let fallback = "Makkah \u{00B7} Set location"
    static let currentLocation = "Current location"

    static let changePlaceHint = "Choose a city or use your location"
    static let useLocationHint = "Uses your location"

    /// What the pill says when a real place is in use: the chosen city's name ("Edison, US")
    /// when the person picked one, otherwise "Current location". Screenshots and tests never
    /// read the saved city.
    static var current: String {
        guard hasChosenCity, let name = SavedPlaceStore.standard.chosenCity()?.cityName, !name.isEmpty else {
            return currentLocation
        }
        return name
    }

    /// Whether the times are for a city the person picked. False in screenshots and tests.
    static var hasChosenCity: Bool {
        LaunchOptions().requestsLocation && SavedPlaceStore.standard.chosenCity() != nil
    }
}
