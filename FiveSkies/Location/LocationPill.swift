import SwiftUI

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

/// The capsule in the top row that says where the times are for.
/// When a city was picked or location permission was refused, tapping it opens the city picker,
/// which can change either. Otherwise it runs `request`, which asks for permission or tries for a
/// fresh fix.
struct LocationPill: View {
    let text: String
    /// True when location permission was refused.
    let opensSettings: Bool
    let identifier: String
    let request: () -> Void

    @State private var showsPicker = false

    init(text: String, opensSettings: Bool, identifier: String, request: @escaping () -> Void) {
        self.text = text
        self.opensSettings = opensSettings
        self.identifier = identifier
        self.request = request
    }

    private var opensPicker: Bool {
        opensSettings || LocationPillText.hasChosenCity
    }

    var body: some View {
        Button {
            if opensPicker {
                showsPicker = true
            } else {
                request()
            }
        } label: {
            // The pill sizes to its whole text and never truncates; the date beside it gives way instead.
            Text(text)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(opensPicker ? LocationPillText.changePlaceHint : LocationPillText.useLocationHint))
        .accessibilityIdentifier(identifier)
        .sheet(isPresented: $showsPicker) {
            CityPickerSheet()
        }
    }
}
