import SwiftUI

/// The calm full screen player: the sky of the prayer that is called, its name and time, and one Stop
/// button on the horizon. The sun or moon breathes softly while the sound plays.
/// Opened from an adhan alert, an alarm's Open button, or "Play now" on the alert sound screen.
/// Which file plays follows the prayer: the voice's Fajr recording at Fajr when it has one.
/// `AudioCoordinator` pauses the recitation and stops the narration when it plays.
struct AdhanPlayerView: View {
    let request: AdhanPlaybackRequest
    let onClose: () -> Void

    @ObservedObject private var store = AdhanAlarmStore.shared
    @StateObject private var player = AdhanAlarmPlayer()
    @State private var revealed = false
    @State private var couldNotPlay = false
    @State private var wordHeight: Double = 200
    @State private var footHeight: Double = 92
    /// Its own camera: the page behind keeps its picture.
    @State private var camera = WorldCamera()

    @Environment(\.motionEnabled) private var motionEnabled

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

    /// What the picture is framed from.
    private struct Framing: Equatable {
        let prayer: Prayer
        let words: Double
        let foot: Double
        let isUp: Bool

        func shot(on stage: WorldStage) -> WorldShot {
            let footTop = stage.height - stage.bottomInset - foot
            return StandingSky(
                prayer: prayer, wordsBottom: min(stage.topInset + words, footTop), footTop: footTop,
                sun: .middle, isUp: isUp
            ).shot(on: stage)
        }
    }

    var body: some View {
        let framing = Framing(prayer: phase, words: wordHeight, foot: footHeight, isUp: revealed || !motionEnabled)
        ZStack {
            AdhanSky(breathes: player.isPlaying)
            VStack(spacing: 0) {
                words
                    .fsRise(revealed: revealed)
                Spacer(minLength: 0)
                foot
            }
            .worldPage(.other("adhan"), value: framing) { stage in
                framing.shot(on: stage)
            }
        }
        .environment(camera)
        // Every sky here has a dark top, so the clock is light. See `StandingSky.keepsClockStrip`.
        .fsLightStatusBar()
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

    private var words: some View {
        let ink = Color(hex: WorldSky.of(phase).ink)
        // Dark words need no shadow.
        let shade: Double = StandingSky.keepsClockStrip(phase) ? 0 : 1
        return VStack(alignment: .leading, spacing: 2) {
            Text(request.prayer?.displayName ?? (isChime ? "Chime" : "Adhan"))
                .fsDisplayFont(size: 84, relativeTo: .largeTitle)
                .fsCloseLines()
                .fsSkyText(ink, shadow: 0.3 * shade, radius: 12, y: 4)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("adhanPlayerTitle")
            if let timeText {
                Text(timeText)
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                    .fsSkyText(ink, shadow: 0.5 * shade, radius: 5, y: 1)
                    .accessibilityIdentifier("adhanPlayerTime")
            }
            Text(statusText)
                .font(.body)
                .fsSkyText(ink, shadow: 0.6 * shade, radius: 5, y: 1)
                .accessibilityIdentifier("adhanPlayerStatus")
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 44)
        .onGeometryChange(for: Double.self) { proxy in
            Double(proxy.size.height)
        } action: { height in
            wordHeight = height.rounded(.up)
        }
    }

    /// In the colours of the next sky, which the buttons stand on.
    private var foot: some View {
        let sky = WorldSky.of(StandingSky.next(after: phase))
        let quiet = TodayLook.quietButton(on: sky)
        let main = WorldButtonStyle(fill: Color(hex: sky.button), ink: Color(hex: sky.onButton), isWide: true)
        return StandingSkyFoot(measured: { footHeight = $0 }) {
            if player.isPlaying {
                Button {
                    player.stop()
                    onClose()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(main)
                .accessibilityIdentifier("adhanPlayerStop")
            } else {
                Button {
                    onClose()
                } label: {
                    Text("Close")
                }
                .buttonStyle(main)
                .accessibilityIdentifier("adhanPlayerClose")
                if file != nil {
                    Button {
                        start()
                    } label: {
                        Label("Play again", systemImage: "play.fill")
                    }
                    .buttonStyle(WorldButtonStyle(fill: Color(hex: quiet.color, opacity: quiet.opacity), ink: Color(hex: sky.ink)))
                    .accessibilityIdentifier("adhanPlayerAgain")
                }
            }
        }
    }

    @MainActor
    private func start() {
        guard let file else {
            couldNotPlay = true
            return
        }
        couldNotPlay = !player.play(file: file)
    }
}

/// The living background with a sun or moon that breathes. It is drawn at the pace of drifting clouds,
/// also for the breath, and rests with them: with Reduce Motion, in Low Power Mode and off screen.
private struct AdhanSky: View {
    let breathes: Bool

    @State private var breath = AdhanBreath()
    @Environment(WorldCamera.self) private var camera
    @Environment(\.ambientMotionEnabled) private var ambient

    // Written out because the private @State above would make the memberwise init private.
    init(breathes: Bool) {
        self.breathes = breathes
    }

    var body: some View {
        let isMoving = camera.isMoving
        let rest = camera.rest
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: isMoving ? nil : AmbientPace.drift, paused: !isMoving && !ambient)) { context in
                WorldPicture(
                    numbers: breathing(isMoving ? camera.numbers(at: max(context.date, Date.now)) : rest, at: context.date),
                    time: camera.skyTime(at: context.date, drifts: ambient),
                    size: proxy.size
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func breathing(_ numbers: WorldNumbers, at date: Date) -> WorldNumbers {
        var numbers = numbers
        numbers[WorldNumbers.Slot.pulse] = Float(breath.pulse(at: camera.clock(at: date), isOn: breathes, moves: ambient))
        return numbers
    }
}

/// How far the sun has swelled. Swells and sinks evenly while the sound plays, and comes to rest softly
/// when it stops.
final class AdhanBreath {
    /// Seconds for one breath, in and out.
    static let period: Double = 6
    /// The deepest breath. 1 is a twentieth of the sun's size.
    static let depth: Double = 1.6
    /// About how long it takes to come to life and to rest, in seconds.
    static let ease: Double = 1

    /// Time spent moving. It stands still with everything else, so a breath goes on where it was.
    private var time: Double = 0
    private var strength: Double = 0
    private var last: Double?

    func pulse(at now: Double, isOn: Bool, moves: Bool) -> Double {
        let step = min(max(now - (last ?? now), 0), 0.2)
        last = max(last ?? now, now)
        if moves {
            time += step
            strength += ((isOn ? 1 : 0) - strength) * min(1, step / Self.ease * 3)
        }
        return Self.depth * strength * MotionWave.breath(time, period: Self.period)
    }
}
