import SwiftUI
import UIKit

/// The words on the "Choose your city" screen and on its row in prayer settings.
/// Kept apart from the views so tests can check them.
enum PlaceStatusText {
    static let rowTitle = "Place for prayer times"
    static let pickerTitle = "Choose your city"
    static let intro = "Search the city list built into the app. Nothing you type leaves your iPhone. Times are shown in the city's own time zone."
    static let searchPrompt = "City name"
    static let useMyLocation = "Use my location"
    static let allowInSettings = "Allow location in iPhone Settings"
    static let noMatches = "No city with that name in the list. Try the nearest larger city."
    static let listMissing = "The city list is not in this build."
    static let yourLocation = "Your location"
    static let lastKnown = "Last known location"
    static let finding = "Finding your location"
    static let makkahDefault = "Makkah (default)"
    /// Shown under the row whenever the times are for Makkah because no place is known.
    static let makkahNote = "No place is set, so these are Makkah times. Choose your city or allow location."
    static let lastKnownNote = "Location is off. Times are for the last place this iPhone reported. Choose your city if you have moved."

    /// Shown while alerts wait for a new location after the phone changed clocks.
    static let movedNote = "Your iPhone's clock has changed and your new location is not known yet. New alerts wait for it. Choose your city in Settings to set them now."

    /// Shown on Today when the first location has not arrived: the times are Makkah's, and no alert
    /// is planned for them.
    static let noAlertsYetNote = "Your location is not known yet, so prayer alerts are not set for where you are. Tap the place above to try again, or choose your city in Settings."

    /// Shown while a chosen city's own time zone is not known, naming the zone in use.
    static func zoneNote(deviceZone: TimeZone) -> String {
        "The time zone of this city is not known yet. Times are shown on your iPhone's clock (\(deviceZone.identifier))."
    }

    /// The small line under the row title: which place the times are for.
    /// `hasPassedPlace` is true when Today handed this screen a real place.
    static func value(source: PlaceSource, cityName: String?, hasPassedPlace: Bool, isAwaitingFix: Bool) -> String {
        switch source {
        case .chosenCity:
            if let cityName, !cityName.isEmpty {
                return cityName
            }
            return yourLocation
        case .device:
            return yourLocation
        case .lastKnown:
            return lastKnown
        case .unknown:
            if hasPassedPlace {
                return yourLocation
            }
            return isAwaitingFix ? finding : makkahDefault
        }
    }

    /// The note under the row, or nil when nothing needs saying.
    static func note(
        source: PlaceSource,
        hasPassedPlace: Bool,
        isAwaitingFix: Bool,
        permissionRefused: Bool,
        isOnAnotherClock: Bool = false
    ) -> String? {
        if isOnAnotherClock { return movedNote }
        switch source {
        case .chosenCity, .device:
            return nil
        case .lastKnown:
            return permissionRefused ? lastKnownNote : nil
        case .unknown:
            return (hasPassedPlace || isAwaitingFix) ? nil : makkahNote
        }
    }

    /// "US · 40.5, -74.4": the country code and a rough position, to tell cities with the
    /// same name apart.
    static func detail(for city: CityRecord) -> String {
        let position = String(format: "%.1f, %.1f", city.latitude, city.longitude)
        return city.countryCode.isEmpty ? position : "\(city.countryCode) \u{00B7} \(position)"
    }
}

/// Search the bundled city list by name and pick the place prayer times are for, or go back
/// to the phone's location. Pushed from the place row in prayer settings.
/// The search runs on the device (`PlaceNameProvider`); no network call is made.
struct CityPickerView: View {
    @ObservedObject var location: LocationProvider

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var query = ""
    @State private var results: [CityRecord] = []
    @State private var searchedQuery = ""
    @State private var hasList = true
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ShellScreenTitle(text: PlaceStatusText.pickerTitle, identifier: "cityPickerTitle")

                Text(PlaceStatusText.intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                useMyLocationButton

                searchField

                if !hasList {
                    message(PlaceStatusText.listMissing)
                } else if results.isEmpty {
                    if !searchedQuery.isEmpty, searchedQuery == trimmedQuery {
                        message(PlaceStatusText.noMatches)
                    }
                } else {
                    VStack(spacing: 8) {
                        ForEach(Array(results.enumerated()), id: \.offset) { index, city in
                            cityRow(city, index: index)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(FSColor.ground.ignoresSafeArea())
        .foregroundStyle(FSColor.text)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            hasList = await PlaceNameProvider.shared.hasCityList()
        }
        .task(id: query) {
            let wanted = trimmedQuery
            guard !wanted.isEmpty else {
                results = []
                searchedQuery = ""
                return
            }
            // A short wait, so fast typing searches once.
            do {
                try await Task.sleep(nanoseconds: 200_000_000)
            } catch {
                return
            }
            let found = await PlaceNameProvider.shared.search(wanted)
            guard !Task.isCancelled else { return }
            results = found
            searchedQuery = wanted
        }
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespaces)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
            TextField(PlaceStatusText.searchPrompt, text: $query)
                .font(.body.weight(.semibold))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .accessibilityIdentifier("citySearchField")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(FSColor.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
                .accessibilityIdentifier("citySearchClear")
            }
        }
        .padding(.leading, FSCardPadding.regular)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .fsCard(padding: 0, cornerRadius: FSRadius.medium)
    }

    private var useMyLocationButton: some View {
        Button {
            if location.permissionRefused {
                // The place in use stays until location is allowed; then this row says
                // "Use my location".
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } else {
                location.useDeviceLocation()
                dismiss()
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "location")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(FSColor.accent)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                Text(location.permissionRefused ? PlaceStatusText.allowInSettings : PlaceStatusText.useMyLocation)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if !location.usesChosenCity, !location.showsMakkahDefault, !location.permissionRefused {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(FSColor.accent)
                        .accessibilityLabel("In use")
                }
            }
            .padding(.horizontal, FSCardPadding.regular)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .fsCard(padding: 0, cornerRadius: FSRadius.medium)
            .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("cityUseMyLocation")
    }

    private func cityRow(_ city: CityRecord, index: Int) -> some View {
        let isChosen = location.usesChosenCity && location.chosenCityName == city.displayName
            && location.coordinate == SavedPlace(
                latitude: city.latitude,
                longitude: city.longitude,
                timeZoneIdentifier: ""
            ).coordinate
        return Button {
            location.chooseCity(city)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(city.name)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                    Text(PlaceStatusText.detail(for: city))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if isChosen {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(FSColor.accent)
                        .accessibilityLabel("In use")
                }
            }
            .padding(.horizontal, FSCardPadding.regular)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .fsCard(padding: 0, cornerRadius: FSRadius.medium)
            .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("cityRow-\(index)")
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .accessibilityIdentifier("citySearchMessage")
    }
}

/// The city picker on its own, for the location pill on Today and Qibla: its own navigation
/// bar with Done, and its own provider (every provider follows a choice through the store).
struct CityPickerSheet: View {
    @StateObject private var location = LocationProvider()
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            CityPickerView(location: location)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .accessibilityIdentifier("cityPickerDone")
                    }
                }
        }
        .tint(FSColor.accent)
    }
}
