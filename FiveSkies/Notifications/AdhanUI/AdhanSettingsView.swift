import SwiftUI
import UIKit

/// The words on the adhan screen, in one place so tests can read them.
enum AdhanSettingsText {
    static let title = "Adhan sound"
    static let comingNote = "Adhan recordings are coming. For now you can use the chime."
    static let fullTitle = "About full adhan"
    static let fullExplanation = "Full adhan plays the whole recording at the prayer time, like an alarm. "
        + "It sounds even when the iPhone is on silent or in a Focus. "
        + "It shows on the screen as an alarm and stays there until you tap Stop. "
        + "The sound may repeat until you stop it. It needs iOS 26 or later."
    static let fajrNote = "Fajr can use its own recording. When a voice has one, it plays at Fajr."
    static let reminderNote = "Reminders before a prayer are set under Reminders on the screen before this one."
    static let turnOn = "Turn on full adhan"
    static let notNow = "Not now"

    /// The line about alarm permission under the explanation.
    static func accessLine(_ access: AdhanCapability.AlarmAccess) -> String {
        switch access {
        case .unsupported: return "This iPhone is on an earlier iOS. Full adhan plays the opening instead."
        case .notAsked: return "Five Skies has not asked to set alarms yet."
        case .denied: return "Alarms are turned off for Five Skies in iPhone Settings."
        case .allowed: return "Alarms are allowed."
        }
    }
}

/// The adhan screen: what each prayer does, which voice, the Full adhan explanation and
/// permission, and the tests. Pushed from the "Adhan and alerts" screen.
/// Reads AppSettings and NotificationScheduler from the environment, like SettingsView.
struct AdhanSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: NotificationScheduler
    @Environment(\.openURL) private var openURL

    @ObservedObject private var store = AdhanAlarmStore.shared
    @ObservedObject private var adhanScheduler = AdhanAlarmScheduler.shared
    @StateObject private var preview = AdhanAlarmPlayer()

    /// The prayer waiting for a yes to the Full adhan explanation.
    @State private var pendingFullPrayer: Prayer?
    @State private var testStatus = ""
    @State private var isBusy = false
    @State private var playerRequest: AdhanPlaybackRequest?

    init() {}

    private var hasAdhanRecording: Bool {
        store.voices.contains { $0.isAdhan }
    }

    var body: some View {
        ZStack {
            FSColor.ground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(AdhanSettingsText.title)
                        .fsDisplayFont(size: 34, relativeTo: .largeTitle)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("adhanSettingsTitle")
                        .padding(.top, 8)

                    if !hasAdhanRecording {
                        AdhanCard {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "bell")
                                    .foregroundStyle(FSColor.accent)
                                    .accessibilityHidden(true)
                                Text(AdhanSettingsText.comingNote)
                                    .font(.subheadline.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 12)
                        }
                        .padding(.top, 16)
                        .accessibilityIdentifier("adhanComingNote")
                    }

                    sectionTitle("At each prayer")
                    AdhanCard {
                        ForEach(Prayer.allCases) { prayer in
                            prayerRow(prayer)
                            if prayer != Prayer.allCases.last {
                                AdhanDivider()
                            }
                        }
                    }
                    footnote(AdhanSettingsText.fajrNote)
                    footnote(AdhanSettingsText.reminderNote)

                    sectionTitle(AdhanSettingsText.fullTitle)
                    fullAdhanCard

                    sectionTitle("Voice")
                    AdhanCard {
                        ForEach(store.voices) { voice in
                            voiceRow(voice)
                            if voice.id != store.voices.last?.id {
                                AdhanDivider()
                            }
                        }
                    }

                    sectionTitle("Try it")
                    tryCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .foregroundStyle(FSColor.text)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            adhanScheduler.refreshAccess()
        }
        .onDisappear {
            preview.stop()
        }
        .sheet(item: $pendingFullPrayer) { prayer in
            explanationSheet(for: prayer)
        }
        .fullScreenCover(item: $playerRequest) { request in
            AdhanPlayerView(request: request) {
                playerRequest = nil
            }
        }
    }

    // MARK: - Each prayer

    private func choice(for prayer: Prayer) -> AdhanAlertChoice {
        store.choice(for: prayer, legacy: settings.alertMode(for: prayer))
    }

    private func resolution(for prayer: Prayer) -> AdhanResolution {
        let picked = choice(for: prayer)
        let local = AdhanAlarmPlan.resolve(
            choice: picked,
            prayer: prayer,
            sounds: store.sounds,
            capability: AdhanCapability(alarmAccess: adhanScheduler.alarmAccess)
        )
        // The last sync knows one more thing: whether the phone refused the alarm.
        if picked == .full, local.fallback == nil,
           let synced = adhanScheduler.resolutions[prayer], synced.fallback == .schedulingFailed {
            return synced
        }
        return local
    }

    private func choiceBinding(for prayer: Prayer) -> Binding<AdhanAlertChoice> {
        Binding(
            get: { choice(for: prayer) },
            set: { newValue in
                if newValue == .full, !store.fullAdhanExplained {
                    pendingFullPrayer = prayer
                } else {
                    setChoice(newValue, for: prayer)
                }
            }
        )
    }

    private func prayerRow(_ prayer: Prayer) -> some View {
        let picked = choice(for: prayer)
        let fallback = resolution(for: prayer).fallback
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(prayer.displayName)
                        .font(.subheadline.weight(.heavy))
                    if settings.newToIslam {
                        Text(prayer.plainLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                    }
                }
                Spacer(minLength: 8)
                Picker("\(prayer.displayName) alert", selection: choiceBinding(for: prayer)) {
                    ForEach(AdhanAlertChoice.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .tint(FSColor.accent)
                .accessibilityIdentifier("adhanChoice-\(prayer.rawValue)")
            }
            Text(picked.detail)
                .font(.caption.weight(.medium))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let fallback {
                Text(fallback.message)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("adhanFallback-\(prayer.rawValue)")
            }
        }
        .padding(.vertical, 10)
    }

    @MainActor
    private func setChoice(_ newValue: AdhanAlertChoice, for prayer: Prayer) {
        store.setChoice(newValue, for: prayer)
        // The older setting follows, so reminders and the "Adhan and alerts" screen agree.
        if settings.alertMode(for: prayer) != newValue.legacyMode {
            settings.setAlertMode(newValue.legacyMode, for: prayer)
        }
        settingsChanged()
    }

    /// Makes both schedulers plan again with the new choices.
    @MainActor
    private func settingsChanged() {
        let preferences = settings.alertPreferences
        // Asks for notification permission when needed, then plans the ordinary alerts again
        // (which also calls AdhanAlarmScheduler.sync through the hook in NotificationScheduler).
        scheduler.requestAuthorizationIfNeeded(preferences: preferences)
        adhanScheduler.settingsChanged(store.settings(legacy: preferences))
    }

    // MARK: - Full adhan

    private var fullAdhanCard: some View {
        let access = adhanScheduler.alarmAccess
        return AdhanCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(AdhanSettingsText.fullExplanation)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("adhanFullExplanation")
                Text(AdhanSettingsText.accessLine(access))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("adhanAccessLine")
                if access == .notAsked {
                    accentButton("Allow alarms", identifier: "adhanAllowAlarms") {
                        Task { @MainActor in
                            _ = await adhanScheduler.requestAlarmAccess()
                            settingsChanged()
                        }
                    }
                } else if access == .denied {
                    accentButton("Open iPhone Settings", identifier: "adhanOpenSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func explanationSheet(for prayer: Prayer) -> some View {
        ZStack {
            FSColor.ground
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("Full adhan for \(prayer.displayName)")
                    .fsDisplayFont(size: 28, relativeTo: .title)
                    .accessibilityAddTraits(.isHeader)
                Text(AdhanSettingsText.fullExplanation)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                if !hasAdhanRecording {
                    Text(AdhanSettingsText.comingNote)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                accentButton(AdhanSettingsText.turnOn, identifier: "adhanFullConfirm") {
                    pendingFullPrayer = nil
                    store.setFullAdhanExplained(true)
                    setChoice(.full, for: prayer)
                    Task { @MainActor in
                        _ = await adhanScheduler.requestAlarmAccess()
                        settingsChanged()
                    }
                }
                Button {
                    pendingFullPrayer = nil
                } label: {
                    Text(AdhanSettingsText.notNow)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("adhanFullCancel")
            }
            .padding(24)
        }
        .foregroundStyle(FSColor.text)
        .presentationDetents([.medium, .large])
    }

    // MARK: - Voice

    private func voiceRow(_ voice: AdhanVoice) -> some View {
        let isChosen = store.voice?.id == voice.id
        let sounds = store.sounds(for: voice)
        let sample = sounds.opening ?? sounds.full
        return HStack(alignment: .top, spacing: 12) {
            Button {
                store.setVoice(id: voice.id)
                settingsChanged()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isChosen ? FSColor.accent : FSColor.secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(voice.name)
                            .font(.subheadline.weight(.heavy))
                        Text(voice.isAdhan ? "Adhan recording" : "Bell tones. Not an adhan.")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                        Text(voice.credit)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(voice.licence)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voice.name)
            .accessibilityAddTraits(isChosen ? [.isSelected] : [])
            .accessibilityIdentifier("adhanVoice-\(voice.id)")

            if let sample {
                Button {
                    preview.toggle(file: sample)
                } label: {
                    Image(systemName: preview.playingFile == sample ? "stop.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FSColor.accent)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(FSColor.emphasisFill))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preview.playingFile == sample ? "Stop preview" : "Play preview")
                .accessibilityIdentifier("adhanVoicePreview-\(voice.id)")
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: - Try it

    private var tryCard: some View {
        AdhanCard {
            VStack(alignment: .leading, spacing: 10) {
                accentButton(hasAdhanRecording ? "Play adhan now" : "Play chime now", identifier: "adhanPlayNow") {
                    preview.stop()
                    playerRequest = AdhanPlaybackRequest(prayer: nil, time: nil)
                }
                outlineButton("Test opening in one minute", identifier: "adhanTestOpening") {
                    runTest(full: false)
                }
                outlineButton("Test full adhan in one minute", identifier: "adhanTestFull") {
                    runTest(full: true)
                }
                .disabled(!AdhanAlarmScheduler.alarmsSupported)
                .opacity(AdhanAlarmScheduler.alarmsSupported ? 1 : 0.5)

                Text("Tap a test, lock the iPhone, switch it to silent, and wait one minute. The opening follows silent mode. The full adhan does not.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !testStatus.isEmpty {
                    Text(testStatus)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FSColor.accentSmallText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("adhanTestStatus")
                    Button {
                        adhanScheduler.cancelTests()
                        testStatus = "Test cancelled."
                    } label: {
                        Text("Cancel the test")
                            .font(.caption.weight(.bold))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("adhanTestCancel")
                }
            }
            .padding(.vertical, 12)
        }
    }

    @MainActor
    private func runTest(full: Bool) {
        guard !isBusy else { return }
        isBusy = true
        let current = store.settings(legacy: settings.alertPreferences)
        Task { @MainActor in
            let result: AdhanTestResult
            if full {
                result = await adhanScheduler.scheduleTestAlarm(settings: current, now: Date())
            } else {
                result = await adhanScheduler.scheduleTestNotification(settings: current, now: Date())
            }
            testStatus = result.message
            isBusy = false
        }
    }

    // MARK: - Pieces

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

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.top, 8)
    }

    private func accentButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(FSColor.accent))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func outlineButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// A rounded card on the skin ground, like the cards on the "Adhan and alerts" screen.
private struct AdhanCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
                .fill(FSColor.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
                .strokeBorder(FSColor.hairline, lineWidth: 1)
        )
    }
}

private struct AdhanDivider: View {
    var body: some View {
        Rectangle()
            .fill(FSColor.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
