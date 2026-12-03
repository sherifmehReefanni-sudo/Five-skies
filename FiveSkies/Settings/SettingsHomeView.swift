import SwiftUI

/// The one settings screen. The gear on Today opens it as a sheet (`isSheet: true`) and the
/// Settings tile in You pushes it. It only links to the two existing screens:
/// prayer and alerts (`SettingsView`) and app, privacy and backup (`AppPreferencesView`).
/// `place` is passed on to `SettingsView` for "Match your mosque".
struct SettingsHomeView: View {
    private let place: Place?
    private let isSheet: Bool

    @Environment(\.dismiss) private var dismiss

    init(place: Place? = nil, isSheet: Bool = false) {
        self.place = place
        self.isSheet = isSheet
    }

    var body: some View {
        if isSheet {
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Close") {
                                dismiss()
                            }
                            .accessibilityIdentifier("settingsHomeClose")
                        }
                    }
            }
            .tint(FSColor.accent)
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ShellScreenTitle(text: "Settings", identifier: "settingsHomeTitle")
                    .padding(.horizontal, 4)

                ForEach(SettingsHomeSection.allCases) { section in
                    Text(section.header)
                        .fsSectionHeader()
                        .padding(.horizontal, 4)
                        .padding(.top, 12)
                    NavigationLink {
                        destination(for: section)
                    } label: {
                        row(for: section)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier(section.identifier)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func destination(for section: SettingsHomeSection) -> some View {
        switch section {
        case .prayer:
            SettingsView(place: place, isPushed: true)
        case .app:
            AppPreferencesView()
        }
    }

    private func row(for section: SettingsHomeSection) -> some View {
        HStack(spacing: 14) {
            Image(systemName: section.symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FSColor.accent)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(section.title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                Text(section.caption)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, FSCardPadding.regular)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .fsCard(padding: 0, cornerRadius: FSRadius.medium)
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
    }
}

/// The two parts of settings, in display order. Words kept apart so tests can check them.
enum SettingsHomeSection: String, CaseIterable, Identifiable {
    case prayer
    case app

    var id: String { rawValue }

    /// The small line above the row.
    var header: String {
        switch self {
        case .prayer: return "Prayer"
        case .app: return "App"
        }
    }

    var title: String {
        switch self {
        case .prayer: return "Prayer and alerts"
        case .app: return "App, privacy and backup"
        }
    }

    var caption: String {
        switch self {
        case .prayer: return "Alerts, reminders, night alarm, calculation method, New to Islam"
        case .app: return "Your name, iCloud backup, feedback, our promise, what's new"
        }
    }

    var symbol: String {
        switch self {
        case .prayer: return "bell"
        case .app: return "gearshape"
        }
    }

    var identifier: String {
        switch self {
        case .prayer: return "settingsHomePrayer"
        case .app: return "settingsHomeApp"
        }
    }
}

/// A large screen title in the current skin's display font, for screens on the skin ground.
struct ShellScreenTitle: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(text)
            .fsDisplayFont(size: 40, relativeTo: .largeTitle)
            .foregroundStyle(FSColor.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }
}
