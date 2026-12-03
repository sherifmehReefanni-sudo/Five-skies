import SwiftUI
import UIKit

/// The words on the location pill, shared by the Today and Qibla tabs.
enum LocationPillText {
    static let locating = "Locating\u{2026}"
    static let fallback = "Makkah \u{00B7} Set location"
    static let currentLocation = "Current location"

    /// What the pill says when a real place is in use: the chosen city's name ("Edison, US")
    /// when the person picked one, otherwise "Current location". Screenshots and tests never
    /// read the saved city.
    static var current: String {
        guard LaunchOptions().requestsLocation,
              let name = SavedPlaceStore.standard.chosenCity()?.cityName,
              !name.isEmpty
        else {
            return currentLocation
        }
        return name
    }
}

/// The capsule in the top row that says where the times are for.
/// Tapping it opens the app's page in iPhone Settings when location permission was refused,
/// and otherwise runs `request`, which asks for permission or tries for a fresh fix.
struct LocationPill: View {
    let text: String
    let opensSettings: Bool
    let identifier: String
    let request: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if opensSettings {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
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
        .accessibilityHint(Text(opensSettings ? "Opens iPhone Settings to allow location" : "Uses your location"))
        .accessibilityIdentifier(identifier)
    }
}
