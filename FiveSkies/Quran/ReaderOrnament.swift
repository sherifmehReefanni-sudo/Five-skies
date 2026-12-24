import SwiftUI

// What stands around the text in the surah reader: the star of an ayah number, the sun with the
// surah's name, the ground the ayahs stand on, and the sun's breath. Drawing only: nothing here
// builds, edits or measures Quran text, and nothing here moves behind it.

enum ReaderOrnament {
    /// The side of the ayah number star, in points.
    static let markerSize: CGFloat = 34
}

/// The star around an ayah number.
struct ReaderMarkerOrnament: View {
    var body: some View {
        WorldStar()
            .stroke(FSColor.accentSmallText, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
            .accessibilityHidden(true)
    }
}

/// The top of a surah: its name in the sun, standing over the horizon. The strings are handed in by
/// the reader and shown as given. On the plain background the same words stand on the page.
struct ReaderSunHeader: View {
    let sura: Sura
    let isPlain: Bool
    /// The sun is still on its way up; its words come when it is there.
    let isWaiting: Bool

    @Environment(WorldCamera.self) private var camera
    @Environment(SurahNameFlights.self) private var flights
    /// The name flies here, so it is shown the moment it lands.
    @State private var nameFlies = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest text sizes only the Arabic name fits in the sun; the rest goes to the ground.
        let wordsLeaveTheSun = typeSize.isAccessibilitySize
        VStack(spacing: 6) {
            VStack(spacing: 0) {
                SurahNameInSun(arabicName: sura.arabicName) { place in
                    flights.arrives(sura.number, at: place)
                }
                .modifier(HiddenDuringNameFlight(sura: sura.number, fades: false, isWaiting: isWaiting && !nameFlies))
                if !wordsLeaveTheSun {
                    lines
                        .modifier(HiddenDuringNameFlight(sura: sura.number, fades: true, isWaiting: isWaiting))
                }
            }
            .foregroundStyle(isPlain ? FSColor.text : Color(hex: QuranSkyInk.onSun(camera.sky)))
            .frame(maxWidth: QuranSkyLayout.nameWidth)
            .frame(height: QuranSkyLayout.readerHeroHeight, alignment: .top)
            if wordsLeaveTheSun {
                lines
                    .foregroundStyle(FSColor.text)
            }
            Text(verbatim: "Surah \(sura.number) · \(sura.revelation.title) · \(sura.ayahCount) ayahs")
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            if flights.isFlying(to: sura.number) { nameFlies = true }
        }
    }

    private var lines: some View {
        SurahNameLines(name: sura.transliteratedName, detail: sura.englishName, isTitle: true)
    }
}

/// The still ground under the ayahs, in the same colours as the ground of the background. The page
/// itself is clear, so without it the list would show through the ayahs while a page slides in or
/// out. It starts below the horizon and scrolls with the text.
struct ReaderGround: View {
    /// Below the horizon and its light, also at the sides.
    static let start = QuranSkyLayout.readerGroundTop + 60
    /// How tall the ground's gradient is in the background (`WorldShot.page`).
    static let depth: CGFloat = 620

    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motion
    /// Drawn, but not yet covering what is behind it.
    @State private var isShown = false
    /// True once the ground covers the sky, stars and all. The ayahs wait for it.
    @Binding var isUp: Bool

    /// The horizon of the background needs a moment to come up to this place.
    private static let wait: Double = 0.35
    private static let rise: Double = 0.2

    init(isUp: Binding<Bool>) {
        _isUp = isUp
    }

    var body: some View {
        let ground = skin.isDark ? WorldSky.nightGround : WorldSky.dayGround
        VStack(spacing: 0) {
            Color.clear
                .frame(height: Self.start)
            LinearGradient(stops: Self.stops(ground), startPoint: .top, endPoint: .bottom)
                .frame(height: Self.depth - Self.sunken)
            Color(hex: ground.bottom)
        }
        .opacity(isShown ? 1 : 0)
        .task {
            guard !isUp else {
                isShown = true
                return
            }
            guard motion else {
                isShown = true
                isUp = true
                return
            }
            withAnimation(.easeIn(duration: Self.rise).delay(Self.wait)) {
                isShown = true
            }
            // Cut short when the page goes away; the ayahs are never left hidden.
            try? await Task.sleep(for: .seconds(Self.wait + Self.rise + 0.05))
            isUp = true
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// How deep in the background's gradient this ground starts.
    private static let sunken: CGFloat = 60

    static func stops(_ ground: WorldGradient) -> [Gradient.Stop] {
        let half = depth / 2
        let first = FSContrast.blend(ground.middle, over: ground.top, opacity: Double(sunken / half))
        return [
            Gradient.Stop(color: Color(hex: first), location: 0),
            Gradient.Stop(color: Color(hex: ground.middle), location: (half - sunken) / (depth - sunken)),
            Gradient.Stop(color: Color(hex: ground.bottom), location: 1)
        ]
    }
}

// MARK: - The sun breathes with the reciter

/// One recited word and how long it lasts, from the recitation's own word timings.
struct ReaderBeat: Equatable {
    let ayah: Int
    let word: Int
    let seconds: Double
}

/// The rules of the breath. Pure.
enum ReaderBreath {
    /// The word being recited in this surah, or nil: nothing plays, or there are no word timings.
    /// Then the sun rests. It never moves on its own.
    static func beat(
        readerChapter: Int,
        playingChapter: Int?,
        isPlaying: Bool,
        ayah: Int?,
        word: Int?,
        timings: SurahTimings?,
        rate: Float
    ) -> ReaderBeat? {
        guard isPlaying, playingChapter == readerChapter, let ayah, let word,
              let timings, timings.chapter == readerChapter,
              let timing = timings.ayahs.first(where: { $0.ayah == ayah })?.words.first(where: { $0.position == word })
        else { return nil }
        let seconds = (timing.end - timing.start) / Double(max(rate, 0.1))
        guard seconds > 0 else { return nil }
        return ReaderBeat(ayah: ayah, word: word, seconds: seconds)
    }

    /// How far the sun swells, 0 to 1: a little for a short word, fully for a long one.
    static func swell(_ seconds: Double) -> Double {
        min(1, 0.35 + 0.4 * max(0, seconds))
    }

    /// The sun is still on the screen. Scrolled away, it needs no breath and no redrawing.
    static func isInView(scroll: Double) -> Bool {
        scroll < Double(QuranSkyLayout.readerGroundTop)
    }
}

/// Lets the sun swell with each recited word and sink again. Draws nothing. One step up and one down
/// per word, not a running timer; the background's springs do the rest.
struct ReaderSunBreath: View {
    let chapter: Int

    @EnvironmentObject private var player: ListenPlayer
    @Environment(WorldCamera.self) private var camera
    @Environment(\.ambientMotionEnabled) private var ambient

    private struct Step: Equatable {
        let beat: ReaderBeat?
        let moves: Bool
    }

    var body: some View {
        let beat = ReaderBreath.beat(
            readerChapter: chapter,
            playingChapter: player.item?.chapter,
            isPlaying: player.isPlaying,
            ayah: player.currentAyah,
            word: player.currentWord,
            timings: player.timings,
            rate: player.rate
        )
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: Step(beat: beat, moves: ambient)) {
                await breathe(beat)
            }
    }

    private func breathe(_ beat: ReaderBeat?) async {
        // Another page may be in front: the sun is its own then.
        guard camera.page == .reader else { return }
        guard ambient, let beat, ReaderBreath.isInView(scroll: camera.scroll) else {
            camera.nudge(pulse: 0, animated: ambient)
            return
        }
        camera.nudge(pulse: ReaderBreath.swell(beat.seconds), animated: true)
        try? await Task.sleep(for: .seconds(beat.seconds / 2))
        guard !Task.isCancelled, camera.page == .reader else { return }
        camera.nudge(pulse: 0, animated: true)
    }
}
