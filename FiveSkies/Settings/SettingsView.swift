import CoreLocation
import SwiftUI
import UIKit

/// The "Adhan and alerts" screen: New to Islam, per prayer alerts, reminders, the night alarm,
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

    private let passedPlace: Place?
    private let isPushed: Bool
    private let launch: LaunchOptions

    init(place: Place? = nil, isPushed: Bool = false) {
        self.passedPlace = place
        self.isPushed = isPushed
        launch = LaunchOptions()
        _location = StateObject(wrappedValue: LocationProvider())
    }

    /// Where "Match your mosque" shows times for.
    private var place: Place {
        SettingsPlace.resolve(passed: passedPlace, coordinate: location.coordinate)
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

                    sectionTitle("Prayer alerts")
                    SettingsCard {
                        ForEach(Prayer.allCases) { prayer in
                            alertRow(for: prayer)
                            if prayer != Prayer.allCases.last {
                                SettingsDivider()
                            }
                        }
                    }

                    Group {
                        footnote("Silent shows a banner with no sound. Sound adds a short alert tone.")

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
                                HStack(spacing: 12) {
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
                        adhanLabLink
                            .padding(.top, 12)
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
                    }

                    Text("On iPhone the lock screen plays a short alert. Full adhan audio is coming later.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.top, 16)
                        .padding(.bottom, 32)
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

    /// Opens the list of methods with today's Fajr and Isha (plan N5).
    private var matchMosqueLink: some View {
        NavigationLink {
            MatchMosqueView(place: place)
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

    /// Opens the adhan sound test (AdhanLabView), a test screen for the owner.
    private var adhanLabLink: some View {
        SettingsCard {
            NavigationLink {
                AdhanLabView()
            } label: {
                HStack(spacing: 12) {
                    Text("Adhan sound test")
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
            .accessibilityIdentifier("adhanLabLink")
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
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            Picker(accessibilityName, selection: selection) {
                ForEach(options, id: \.self) { value in
                    Text(label(value)).tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(FSColor.accent)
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
                .frame(maxWidth: .infinity, minHeight: 36)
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
                    .background(Circle().fill(FSColor.panel))
                    .overlay(Circle().strokeBorder(FSColor.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPushed ? "Back" : "Close")
            .accessibilityIdentifier("settingsBack")

            Text("Adhan and alerts")
                .font(.system(size: 28, weight: .heavy))
                .kerning(-0.8)
                .lineLimit(1)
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
        HStack(spacing: 12) {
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
    /// A real place passed in by Today wins. Without one, the device coordinate is used.
    /// With neither, it is the labelled Makkah fallback.
    static func resolve(passed: Place?, coordinate: Coordinate?) -> Place {
        if let passed, !passed.isFallback {
            return passed
        }
        if let coordinate {
            return Place.device(coordinate)
        }
        return Place.makkahFallback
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
