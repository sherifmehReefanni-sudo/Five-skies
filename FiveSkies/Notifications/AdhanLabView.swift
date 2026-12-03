import SwiftUI
import AVFoundation

/// Plays a bundled test sound inside the app, so the owner knows what to listen for.
final class AdhanLabPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    /// The file name of the sound playing now, or nil.
    @Published private(set) var playingFileName: String?

    private var player: AVAudioPlayer?

    func toggle(_ sound: AdhanLabSound) {
        if playingFileName == sound.fileName {
            stop()
        } else {
            play(sound)
        }
    }

    func stop() {
        player?.stop()
        player = nil
        playingFileName = nil
    }

    private func play(_ sound: AdhanLabSound) {
        stop()
        guard let url = Bundle.main.url(forResource: sound.resourceName, withExtension: sound.resourceExtension),
              let newPlayer = try? AVAudioPlayer(contentsOf: url) else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        newPlayer.delegate = self
        player = newPlayer
        if newPlayer.play() {
            playingFileName = sound.fileName
        } else {
            player = nil
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            if self.player === player {
                self.player = nil
                self.playingFileName = nil
            }
        }
    }
}

/// The "Adhan sound test" screen. The owner schedules a test alarm and a test notification,
/// listens with the phone locked, and taps what he heard. Pushed from SettingsView.
struct AdhanLabView: View {
    @AppStorage(AdhanLabPlan.alarmResultKey) private var alarmResult = ""
    @AppStorage(AdhanLabPlan.notificationResultKey) private var notificationResult = ""

    @StateObject private var player = AdhanLabPlayer()
    @EnvironmentObject private var recitation: ListenPlayer
    @State private var delayMinutes = AdhanLabPlan.defaultDelay
    @State private var alarmStatus = ""
    @State private var notificationStatus = ""
    @State private var isBusy = false

    private var alarmOutcome: AdhanLabOutcome {
        AdhanLabOutcome(storageValue: alarmResult)
    }

    private var notificationOutcome: AdhanLabOutcome {
        AdhanLabOutcome(storageValue: notificationResult)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: MoreTone.color(dark: 0x050B24, light: FSSkin.iznik.palette.ground), location: 0),
                    .init(color: MoreTone.color(dark: 0x141E55, light: FSSkin.iznik.palette.panel), location: 0.45),
                    .init(color: MoreTone.color(dark: 0x3A2A6A, light: FSSkin.iznik.palette.ground), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MoreScreenTitle(text: "Adhan sound test", identifier: "adhanLabTitle")

                    note("This checks how long a sound an alert can play. The test sounds are plain beeps, not an adhan. Each part starts with a group of beeps: 1 beep, then 2, then 3, and so on.")

                    delayCard
                    alarmCard
                    notificationCard
                    summaryCard

                    Button {
                        AdhanLabScheduler.cancelAll()
                        alarmStatus = "Tests cancelled."
                        notificationStatus = ""
                    } label: {
                        Text("Cancel waiting tests")
                            .font(.subheadline.weight(.heavy))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().strokeBorder(FSColor.secondary.opacity(0.6), lineWidth: 1))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("adhanLabCancel")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .foregroundStyle(MorePalette.primaryText)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            player.stop()
        }
    }

    // MARK: - Cards

    private var delayCard: some View {
        card {
            Text("1. Pick a delay")
                .font(.headline.weight(.heavy))
            Picker("Delay", selection: $delayMinutes) {
                ForEach(AdhanLabPlan.delayOptions, id: \.self) { minutes in
                    Text(minutes == 1 ? "1 minute" : "\(minutes) minutes").tag(minutes)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("adhanLabDelay")
        }
    }

    private var alarmCard: some View {
        card {
            Text("2. Alarm test")
                .font(.headline.weight(.heavy))
            if AdhanLabScheduler.alarmTestSupported {
                note("Tap the button, lock the phone, and flip the silent switch on. Wait. When the sound starts, do not touch the phone. Count the beep groups. It should reach a group of 6 beeps after about two and a half minutes.")
                note("If it starts again from 1 beep after the group of 6, it played in full. Then tap Stop.")
                playButton(for: .long, title: "Play in app (3 minutes)")
                actionButton("Test alarm (3 minutes of sound)", identifier: "adhanLabAlarmButton") {
                    let result = await AdhanLabScheduler.scheduleAlarm(minutes: delayMinutes, now: Date())
                    alarmStatus = Self.statusText(result, what: "Alarm")
                }
                statusLine(alarmStatus)
                Text("What did you hear?")
                    .font(.subheadline.weight(.heavy))
                    .padding(.top, 4)
                resultRows(for: .long, stored: $alarmResult, idPrefix: "adhanLabAlarm")
            } else {
                note("The alarm test needs iOS 26 or later. This iPhone can only run the notification test.")
                playButton(for: .long, title: "Play in app (3 minutes)")
            }
        }
    }

    private var notificationCard: some View {
        card {
            Text("3. Notification test")
                .font(.headline.weight(.heavy))
            note("Tap the button and lock the phone. Leave the silent switch off for this one. The sound is 29 seconds long with 2 beep groups: 1 beep, then 2 beeps about 15 seconds later.")
            playButton(for: .short, title: "Play in app (29 seconds)")
            actionButton("Test notification (29 seconds of sound)", identifier: "adhanLabNotificationButton") {
                let result = await AdhanLabScheduler.scheduleNotification(minutes: delayMinutes, now: Date())
                notificationStatus = Self.statusText(result, what: "Notification")
            }
            statusLine(notificationStatus)
            Text("What did you hear?")
                .font(.subheadline.weight(.heavy))
                .padding(.top, 4)
            resultRows(for: .short, stored: $notificationResult, idPrefix: "adhanLabNotification")
        }
    }

    private var summaryCard: some View {
        card {
            Text("4. Read this back to us")
                .font(.headline.weight(.heavy))
            Text(AdhanLabPlan.summary(alarm: alarmOutcome, notification: notificationOutcome))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityIdentifier("adhanLabSummary")
        }
    }

    // MARK: - Pieces

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(16)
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

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(MorePalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func statusLine(_ text: String) -> some View {
        if !text.isEmpty {
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.goldLight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func playButton(for sound: AdhanLabSound, title: String) -> some View {
        let isPlaying = player.playingFileName == sound.fileName
        return Button {
            if !isPlaying {
                // Nothing else of ours plays over the test sound.
                recitation.pause()
                if NarrationPlayer.shared.state != .idle {
                    NarrationPlayer.shared.stop()
                }
            }
            player.toggle(sound)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .accessibilityHidden(true)
                Text(isPlaying ? "Stop" : title)
            }
            .font(.subheadline.weight(.heavy))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(FSColor.emphasisFill))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func actionButton(_ title: String, identifier: String, action: @escaping @MainActor () async -> Void) -> some View {
        Button {
            guard !isBusy else { return }
            isBusy = true
            player.stop()
            Task { @MainActor in
                await action()
                isBusy = false
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(MorePalette.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(MorePalette.gold))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityIdentifier(identifier)
    }

    /// The four answers. "Stopped early" shows one chip per beep group that could be the last one heard.
    private func resultRows(for sound: AdhanLabSound, stored: Binding<String>, idPrefix: String) -> some View {
        let current = AdhanLabOutcome(storageValue: stored.wrappedValue)
        let earlyGroups = Array(1..<max(2, sound.groups))
        var isEarly = false
        if case .stoppedEarly = current {
            isEarly = true
        }
        return VStack(alignment: .leading, spacing: 8) {
            resultRow("Played all \(sound.groups) beep groups", isOn: current == .playedAll, identifier: idPrefix + "All") {
                stored.wrappedValue = AdhanLabOutcome.playedAll.storageValue
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: isEarly ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isEarly ? MorePalette.gold : MorePalette.secondaryText)
                        .accessibilityHidden(true)
                    Text("Stopped early. Tap the last beep group you heard:")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    ForEach(earlyGroups, id: \.self) { group in
                        groupChip(group, isOn: current == .stoppedEarly(lastGroup: group), identifier: idPrefix + "Early\(group)") {
                            stored.wrappedValue = AdhanLabOutcome.stoppedEarly(lastGroup: group).storageValue
                        }
                    }
                }
            }
            .padding(.vertical, 6)
            resultRow("No sound", isOn: current == .noSound, identifier: idPrefix + "None") {
                stored.wrappedValue = AdhanLabOutcome.noSound.storageValue
            }
            resultRow("Only the default tone", isOn: current == .defaultTone, identifier: idPrefix + "Default") {
                stored.wrappedValue = AdhanLabOutcome.defaultTone.storageValue
            }
        }
    }

    private func resultRow(_ title: String, isOn: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? MorePalette.gold : MorePalette.secondaryText)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func groupChip(_ group: Int, isOn: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(group)")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(isOn ? MorePalette.ink : MorePalette.primaryText)
                .frame(minWidth: 44, minHeight: 44)
                .background(Capsule().fill(isOn ? MorePalette.gold : FSColor.emphasisFill))
                .overlay(Capsule().strokeBorder(FSColor.hairline.opacity(isOn ? 0 : 1), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Last heard group \(group)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    /// The line shown under a test button after a tap.
    static func statusText(_ result: AdhanLabScheduleResult, what: String) -> String {
        switch result {
        case .scheduled(let date):
            let time = date.formatted(date: .omitted, time: .standard)
            return "\(what) set for \(time). Lock the phone now."
        case .needsNewerSystem:
            return "The alarm test needs iOS 26 or later."
        case .notAllowed:
            return "\(what) permission is off. Turn it on for Five Skies in iPhone Settings, then try again."
        case .soundMissing:
            return "The test sound file is missing from this build. Tell us."
        case .failed:
            return "\(what) could not be set. Try again, and tell us if it keeps failing."
        }
    }
}
