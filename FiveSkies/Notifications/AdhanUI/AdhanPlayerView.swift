import SwiftUI

/// The calm full screen player: the prayer's sky, its name and time, and one Stop button.
/// Opened from an adhan alert, an alarm's Open button, or "Play now" on the alert sound screen.
/// Which file plays follows the prayer: the voice's Fajr recording at Fajr when it has one.
/// It stops the recitation and the narration before it plays, so two sounds never overlap.
struct AdhanPlayerView: View {
    let request: AdhanPlaybackRequest
    let onClose: () -> Void

    @EnvironmentObject private var listenPlayer: ListenPlayer
    @ObservedObject private var store = AdhanAlarmStore.shared
    @StateObject private var player = AdhanAlarmPlayer()
    @State private var revealed = false
    @State private var couldNotPlay = false

    init(request: AdhanPlaybackRequest, onClose: @escaping () -> Void) {
        self.request = request
        self.onClose = onClose
    }

    /// The sky behind: the prayer's own, or the night sky for a test.
    private var phase: Prayer {
        request.prayer ?? .isha
    }

    /// The whole recording when the voice has one, else its short clip.
    private var file: String? {
        let sounds = store.sounds
        if let prayer = request.prayer {
            return sounds.fullFile(for: prayer) ?? sounds.opening
        }
        return sounds.full ?? sounds.opening
    }

    private var isChime: Bool {
        store.voiceKind == .chime
    }

    private var timeText: String? {
        guard let time = request.time else { return nil }
        let format = TileTimeFormat(timeZone: SavedPlaceStore.standard.displayTimeZone())
        if let period = format.period(time) {
            return format.time(time) + " " + period
        }
        return format.time(time)
    }

    private var statusText: String {
        if couldNotPlay { return "This voice has no sound file on this iPhone." }
        if player.isPlaying { return isChime ? "Playing the chime" : "Playing the adhan" }
        if player.didFinish { return "Finished" }
        return "Stopped"
    }

    var body: some View {
        ZStack {
            SkyView(phase: phase)
            SkyLegibilityScrim(phase: phase)

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                VStack(spacing: 10) {
                    FSRosette()
                        .stroke(FSColor.onSky.opacity(0.7), lineWidth: 1)
                        .frame(width: 34, height: 34)
                        .accessibilityHidden(true)

                    Text(request.prayer?.displayName ?? (isChime ? "Chime" : "Adhan"))
                        .fsDisplayFont(size: 56, relativeTo: .largeTitle)
                        .foregroundStyle(FSColor.onSky)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("adhanPlayerTitle")

                    if let timeText {
                        Text(timeText)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(FSColor.onSkySecondary)
                            .accessibilityIdentifier("adhanPlayerTime")
                    }

                    Text(statusText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FSColor.onSkySecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                        .accessibilityIdentifier("adhanPlayerStatus")

                    if !store.hasAdhanRecording {
                        Text(AdhanSettingsText.comingNote)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FSColor.onSkySecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 28)
                .fsRise(revealed: revealed)

                Spacer(minLength: 24)

                VStack(spacing: 14) {
                    if player.isPlaying {
                        Button {
                            player.stop()
                            onClose()
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Color(hex: 0x0A0F24))
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Capsule().fill(FSColor.onSky))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("adhanPlayerStop")
                    } else {
                        if file != nil {
                            Button {
                                start()
                            } label: {
                                Label("Play again", systemImage: "play.fill")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(FSColor.onSky)
                                    .frame(maxWidth: .infinity, minHeight: 56)
                                    .background(Capsule().strokeBorder(FSColor.onSky.opacity(0.7), lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("adhanPlayerAgain")
                        }
                        Button {
                            onClose()
                        } label: {
                            Text("Close")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Color(hex: 0x0A0F24))
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Capsule().fill(FSColor.onSky))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("adhanPlayerClose")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        // Keeps the buttons on the screen, which does not scroll.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        // VoiceOver: a two finger double tap stops or starts the sound, a two finger scrub closes.
        .accessibilityAction(.magicTap) {
            if player.isPlaying {
                player.stop()
            } else {
                start()
            }
        }
        .accessibilityAction(.escape) {
            onClose()
        }
        .onAppear {
            revealed = true
            start()
        }
        .onDisappear {
            player.stop()
        }
    }

    @MainActor
    private func start() {
        // The shared audio rule: one sound at a time. Recitation pauses, narration stops.
        NarrationQueue.shared.stop()
        NarrationPlayer.shared.stop()
        listenPlayer.pause()
        guard let file else {
            couldNotPlay = true
            return
        }
        couldNotPlay = !player.play(file: file)
    }
}
