import CoreLocation
import SwiftUI
import UIKit

/// The "Prayer alerts" screen: New to Islam, per prayer alerts, reminders, the night alarm,
/// and calculation settings. Reads AppSettings and NotificationScheduler from the environment.
/// `place` is where Today shows times for, when Today opened this screen. The place used for
/// "Match your mosque" comes from `SettingsPlace.resolve`, so it is the same from Today and from You.
/// `SettingsHomeView` pushes it with `isPushed: true`: then it uses the stack it is in and its
/// header button goes back. On its own it brings its own stack and the button closes it.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: NotificationScheduler
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    // Today's LocationProvider is not shared, so this screen owns one, like Ramadan and Qibla.
    // It is started only when location is already allowed, so settings never shows the prompt.
    @StateObject private var location: LocationProvider
    /// Whether the "Advanced" group in Calculation is open (the high latitude choices).
    @State private var showsAdvancedCalculation = false

    private let passedPlace: Place?
    private let isPushed: Bool
    private let launch: LaunchOptions

    init(place: Place? = nil, isPushed: Bool = false) {
        self.passedPlace = place
        self.isPushed = isPushed
        launch = LaunchOptions()
        _location = StateObject(wrappedValue: LocationProvider())
    }

    /// Where "Match your mosque" shows times for. This screen's own place wins over the one Today
    /// passed in when it opened settings: it follows a city chosen, or given up, on this screen.
    private var place: Place {
        SettingsPlace.resolve(
            passed: passedPlace,
            coordinate: location.coordinate,
            prefersCoordinate: true,
            zone: location.knownPlace?.timeZone ?? TimeZone.current
        )
    }

    /// True when Today handed this screen a real place (not the Makkah default).
    private var hasPassedPlace: Bool {
        guard let passedPlace else { return false }
        return !passedPlace.isFallback
    }

    var body: some View {
        if isPushed {
            content
                .toolbar(.hidden, for: .navigationBar)
        } else {
            NavigationStack {
                content
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
    }

    private var content: some View {
        ZStack {
            FSColor.ground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.top, 12)

                    if scheduler.isDenied {
                        permissionCard
                            .padding(.top, 20)
                    }

                    newToIslamSection

                    sectionTitle("Each prayer")
                    SettingsCard {
                        ForEach(Prayer.allCases) { prayer in
                            alertRow(for: prayer)
                            if prayer != Prayer.allCases.last {
                                SettingsDivider()
                            }
                        }
                    }

                    Group {
                        footnote("Silent shows a banner with no sound. Sound plays a short tone, or what you pick under \(AdhanSettingsText.title).")
                        adhanSettingsLink
                            .padding(.top, 12)

                        sectionTitle("Reminders")
                        SettingsCard {
                            menuRow(
                                "Before prayer starts",
                                accessibilityName: "Reminder before prayer",
                                selection: $settings.reminderMinutesBefore,
                                options: AppSettings.reminderOptions,
                                label: Self.reminderLabel
                            )
                            SettingsDivider()
                            menuRow(
                                "Before prayer time ends",
                                accessibilityName: "Reminder before prayer time ends",
                                selection: $settings.endReminderMinutes,
                                options: AppSettings.endReminderOptions,
                                label: Self.reminderLabel
                            )
                        }
                        footnote("Reminders come for prayers with alerts on, with the same sound choice.")
                    }

                    Group {
                        sectionTitle("Night alarm")
                        SettingsCard {
                            HStack(spacing: 12) {
                                Text("Night alarm")
                                    .font(.subheadline.weight(.bold))
                                Spacer(minLength: 8)
                                Toggle("Night alarm", isOn: $settings.nightAlarmEnabled)
                                    .labelsHidden()
                                    .tint(FSColor.accent)
                                    .accessibilityIdentifier("nightAlarmToggle")
                            }
                            .frame(minHeight: 50)

                            if settings.nightAlarmEnabled {
                                SettingsDivider()
                                SettingsAdaptiveRow {
                                    Text("Wake for")
                                        .font(.subheadline.weight(.bold))
                                    Spacer(minLength: 8)
                                    Picker("Wake for", selection: $settings.nightAlarmAnchor) {
                                        ForEach(NightAlarmAnchor.allCases) { anchor in
                                            Text(anchor.displayName).tag(anchor)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .labelsHidden()
                                    .tint(FSColor.accent)
                                    .frame(minHeight: 44)
                                }
                                .frame(minHeight: 50)
                                SettingsDivider()
                                menuRow(
                                    "When",
                                    accessibilityName: "Night alarm time",
                                    selection: $settings.nightAlarmOffsetMinutes,
                                    options: NightAlarmSettings.offsetOptions,
                                    label: NightAlarmSettings.offsetLabel
                                )
                                SettingsDivider()
                                weekdayRow
                            }
                        }
                        footnote("On iOS 26 this uses a real alarm. On earlier versions it is a notification and follows your Focus settings.")
                        placeSection
                    }

                    sectionTitle("Calculation")
                    SettingsCard {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Calculation method")
                                .font(.subheadline.weight(.bold))
                                .padding(.top, 10)
                            Picker("Calculation method", selection: $settings.calculationMethod) {
                                ForEach(PrayerCalculationMethod.allCases) { method in
                                    Text(method.displayName).tag(method)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(FSColor.accent)
                            .frame(minHeight: 44)
                            cardNote(Self.notSureNote)
                        }
                        SettingsDivider()
                        matchMosqueLink
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Asr time")
                                .font(.subheadline.weight(.bold))
                                .padding(.top, 10)
                            Picker("Asr time", selection: $settings.asrRule) {
                                ForEach(AsrRule.allCases) { rule in
                                    Text(rule.displayName).tag(rule)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(FSColor.accent)
                            .frame(minHeight: 44)
                            cardNote(Self.notSureNote)
                        }
                        SettingsDivider()
                        if SettingsPlace.showsHighLatitudeChoices(for: place) {
                            highLatitudeRows
                        } else {
                            // Rarely needed below about 45 degrees of latitude, so it is tucked away.
                            DisclosureGroup(isExpanded: $showsAdvancedCalculation) {
                                highLatitudeRows
                            } label: {
                                Text("Advanced")
                                    .font(.subheadline.weight(.bold))
                                    .frame(minHeight: 50)
                            }
                            .tint(FSColor.accent)
                            .accessibilityIdentifier("advancedCalculationDisclosure")
                        }
                    }

                    // Keeps the room the old closing note gave under the last card.
                    Color.clear
                        .frame(height: 32)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
            }
        }
        .foregroundStyle(FSColor.text)
        .onAppear {
            scheduler.requestAuthorizationIfNeeded(preferences: settings.alertPreferences)
            let status = location.authorizationStatus
            if launch.requestsLocation, status == .authorizedWhenInUse || status == .authorizedAlways {
                location.start()
            }
        }
        .onChange(of: settings.alertModes) { _, _ in
            scheduler.requestAuthorizationIfNeeded(preferences: settings.alertPreferences)
        }
        .onChange(of: settings.nightAlarmEnabled) { _, isOn in
            if isOn {
                scheduler.nightAlarmTurnedOn(preferences: settings.alertPreferences)
            }
        }
    }

    /// Plan N5: the same plain line under the calculation method and the Asr choice.
    static let notSureNote = "If you are not sure, keep this and ask your mosque."

    // MARK: - New to Islam

    /// Plan N1 and N6, near the top so it is easy to find again.
    private var newToIslamSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("New to Islam")
            SettingsCard {
                switchRow(
                    "I am new to Islam or new to prayer",
                    isOn: $settings.newToIslam,
                    identifier: "settingsNewToIslam"
                )
                cardNote("We will explain terms and keep things simple.")
                    .padding(.bottom, 10)
                SettingsDivider()
                switchRow(
                    "Private reminders",
                    isOn: $settings.privateReminders,
                    identifier: "settingsPrivateReminders"
                )
                cardNote("Alerts say only Reminder, with no prayer name. For when others may see your screen.")
                    .padding(.bottom, 10)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settingsNewToIslamSection")
    }

    /// A bold title with a switch on the right, like the night alarm row.
    private func switchRow(_ title: String, isOn: Binding<Bool>, identifier: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(FSColor.accent)
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: 50)
    }

    /// A short help line inside a card.
    private func cardNote(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 8)
    }

    /// The high latitude rule and the polar day choice, with the engine's own names and notes.
    @ViewBuilder
    private var highLatitudeRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("High latitudes")
                .font(.subheadline.weight(.bold))
                .padding(.top, 10)
            Picker("High latitudes", selection: $settings.highLatitude) {
                ForEach(HighLatitudeSetting.allCases) { choice in
                    Text(choice.displayName).tag(choice)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(FSColor.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("highLatitudePicker")
            cardNote(settings.highLatitude.summary)
        }
        SettingsDivider()
        switchRow(
            PolarFallback.nearestLatitude.displayName,
            isOn: Binding(
                get: { settings.polarFallback == .nearestLatitude },
                set: { settings.polarFallback = $0 ? PolarFallback.nearestLatitude : PolarFallback.off }
            ),
            identifier: "polarFallbackToggle"
        )
    }

    /// Opens the list of methods with today's Fajr and Isha (plan N5).
    private var matchMosqueLink: some View {
        NavigationLink {
            MatchMosqueView(place: place, cityName: location.chosenCityName)
                .miniPlayer()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Match your mosque")
                        .font(.subheadline.weight(.bold))
                    Text("Compare Fajr and Isha for each method")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FSColor.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.accent)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("matchMosqueLink")
    }

    // MARK: - Place

    /// Which place the times are for, with the way to choose a city or go back to the
    /// phone's location. Says plainly when the times are the Makkah default.
    private var placeSection: some View {
        let awaiting = launch.requestsLocation && location.isAwaitingFix
        let note = PlaceStatusText.note(
            source: location.source,
            hasPassedPlace: hasPassedPlace,
            isAwaitingFix: awaiting,
            permissionRefused: location.permissionRefused,
            isOnAnotherClock: launch.requestsLocation && location.isOnAnotherClock
        )
        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle("Place")
            SettingsCard {
                NavigationLink {
                    CityPickerView(location: location)
                        .miniPlayer()
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(PlaceStatusText.rowTitle)
                                .font(.subheadline.weight(.bold))
                            Text(PlaceStatusText.value(
                                source: location.source,
                                cityName: location.chosenCityName,
                                hasPassedPlace: hasPassedPlace,
                                isAwaitingFix: awaiting
                            ))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FSColor.secondary)
                            .accessibilityIdentifier("settingsPlaceValue")
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FSColor.accent)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settingsPlaceLink")
            }
            if let note {
                footnote(note)
                    .accessibilityIdentifier("settingsPlaceNote")
            }
            if let zoneNote = location.cityZoneNote {
                footnote(zoneNote)
                    .accessibilityIdentifier("settingsPlaceZoneNote")
            }
        }
    }

    /// Opens the alert sound choices (AdhanSettingsView): what each prayer plays and how.
    private var adhanSettingsLink: some View {
        SettingsCard {
            NavigationLink {
                AdhanSettingsView()
                    .miniPlayer()
            } label: {
                HStack(spacing: 12) {
                    Text(AdhanSettingsText.title)
                        .font(.subheadline.weight(.bold))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FSColor.accent)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("adhanSettingsLink")
        }
    }

    /// A row with a bold title and a menu picker on the right.
    private func menuRow(
        _ title: String,
        accessibilityName: String,
        selection: Binding<Int>,
        options: [Int],
        label: @escaping (Int) -> String
    ) -> some View {
        SettingsAdaptiveRow {
            Text(title)
                .font(.subheadline.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Picker(accessibilityName, selection: selection) {
                ForEach(options, id: \.self) { value in
                    Text(label(value)).tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(FSColor.accent)
            .frame(minHeight: 44)
        }
        .frame(minHeight: 50)
    }

    /// Seven day chips in the order of the user's calendar. At least one stays on.
    private var weekdayRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Rings on")
                .font(.subheadline.weight(.bold))
            HStack(spacing: 6) {
                ForEach(Self.orderedWeekdays, id: \.self) { weekday in
                    weekdayChip(weekday)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func weekdayChip(_ weekday: Int) -> some View {
        let isOn = settings.nightAlarmWeekdays.contains(weekday)
        return Button {
            var days = settings.nightAlarmWeekdays
            if isOn {
                guard days.count > 1 else { return }
                days.remove(weekday)
            } else {
                days.insert(weekday)
            }
            settings.nightAlarmWeekdays = days
        } label: {
            Text(Self.shortWeekdayName(weekday))
                .font(.caption.weight(.heavy))
                .foregroundStyle(isOn ? FSColor.onAccent : FSColor.text)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Capsule())
                .background(
                    Capsule().fill(isOn ? FSColor.accent : FSColor.emphasisFill)
                )
                .overlay(
                    Capsule().strokeBorder(FSColor.hairline.opacity(isOn ? 0 : 1), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.fullWeekdayName(weekday))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Calendar weekday numbers starting from the user's first day of the week.
    private static var orderedWeekdays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { ((first - 1 + $0) % 7) + 1 }
    }

    private static func shortWeekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        return symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "\(weekday)"
    }

    private static func fullWeekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.standaloneWeekdaySymbols
        return symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "\(weekday)"
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.top, 8)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                dismiss()
            } label: {
                Image(systemName: isPushed ? "chevron.left" : "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .background(Circle().fill(FSColor.panel))
                    .overlay(Circle().strokeBorder(FSColor.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPushed ? "Back" : "Close")
            .accessibilityIdentifier("settingsBack")

            Text("Prayer alerts")
                .font(.title.weight(.heavy))
                .kerning(-0.8)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var permissionCard: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Alerts are turned off for Five Skies in iPhone Settings. Turn on notifications there to get prayer alerts.")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("Open iPhone Settings")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.onAccent)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(FSColor.accent))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 12)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.heavy))
            .tracking(2)
            .foregroundStyle(FSColor.secondary)
            .padding(.leading, 4)
            .padding(.top, 24)
            .padding(.bottom, 8)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isHeader)
    }

    private func alertRow(for prayer: Prayer) -> some View {
        SettingsAdaptiveRow {
            VStack(alignment: .leading, spacing: 1) {
                Text(prayer.displayName)
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if settings.newToIslam {
                    Text(prayer.plainLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 8)
            Picker("\(prayer.displayName) alert", selection: alertBinding(for: prayer)) {
                ForEach(AlertMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 196)
            .frame(minHeight: 44)
        }
        .frame(minHeight: 50)
    }

    private func alertBinding(for prayer: Prayer) -> Binding<AlertMode> {
        Binding(
            get: { settings.alertMode(for: prayer) },
            set: { settings.setAlertMode($0, for: prayer) }
        )
    }

    private static func reminderLabel(_ minutes: Int) -> String {
        minutes == 0 ? "Off" : "\(minutes) min"
    }
}

/// The one rule for which place the prayer settings use, whichever screen opened them.
enum SettingsPlace {
    /// Above this latitude (north or south) the high latitude choices are shown in the open.
    static let highLatitudeChoicesAbove: Double = 45

    /// Whether the high latitude choices matter for `place`. Below the line they sit under
    /// "Advanced". The Makkah default never shows them in the open.
    static func showsHighLatitudeChoices(for place: Place) -> Bool {
        !place.isFallback && abs(place.coordinate.latitude) > highLatitudeChoicesAbove
    }

    /// A real place passed in by Today wins. Without one, the device coordinate is used.
    /// With neither, it is the labelled Makkah fallback.
    /// `prefersCoordinate` is true when the caller's coordinate is at least as new as the place
    /// Today passed in, and then wins over it.
    /// `zone` is the time zone that goes with the coordinate (a chosen city's own zone);
    /// it is the phone's unless the caller knows better.
    static func resolve(
        passed: Place?,
        coordinate: Coordinate?,
        prefersCoordinate: Bool = false,
        zone: TimeZone = .current
    ) -> Place {
        if prefersCoordinate, let coordinate {
            return Place(coordinate: coordinate, timeZone: zone, isFallback: false)
        }
        if let passed, !passed.isFallback {
            return passed
        }
        if let coordinate {
            return Place(coordinate: coordinate, timeZone: zone, isFallback: false)
        }
        return Place.makkahFallback
    }
}

/// A title with its control on the right. At the accessibility text sizes the control moves
/// under the title, so neither is squeezed.
struct SettingsAdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A rounded card on the skin ground.
private struct SettingsCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(FSColor.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(FSColor.hairline, lineWidth: 1)
        )
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(FSColor.hairline)
            .frame(height: 1)
    }
}
