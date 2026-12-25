import SwiftUI

// The Quran tab and the reader on the living sky: where the sun and the ground are, the ring of the
// 30 juz, the words in the sun and the bar over it. Surah names are shown as stored in the surah list.

/// Sizes in points, counted from under the bars. The words in SwiftUI and the sun in the shader are
/// both placed with these, so they always meet.
enum QuranSkyLayout {
    // The surah list.
    static let ringRadius: CGFloat = 128
    static let ringLine: CGFloat = 8
    static let sunRadius: CGFloat = 102
    static let sunY: CGFloat = 140
    static let groundTop: CGFloat = 268
    /// The button stands on the horizon, half in the sky.
    static let buttonHeight: CGFloat = 52
    static let heroHeight: CGFloat = 300

    // The reader.
    static let readerSunRadius: CGFloat = 98
    static let readerSunY: CGFloat = 64
    static let readerGroundTop: CGFloat = 132
    /// The horizon is this much lower at the sides of the screen.
    static let bend: CGFloat = 22
    static let readerHeroHeight = readerGroundTop + bend + 4

    /// The width and the line of the Arabic name in a sun.
    static let nameWidth: CGFloat = 184
    static let nameLine: CGFloat = 72

    /// The surah list with the sun in the middle, or only the ground while searching or loading.
    static func listShot(_ stage: WorldStage, showsSun: Bool) -> WorldShot {
        guard showsSun else {
            return WorldShot.page(stage, sunY: 0, radius: 0, groundTop: max(0, stage.topInset - Double(bend)))
        }
        return WorldShot.page(
            stage,
            sunY: stage.topInset + Double(sunY),
            radius: Double(sunRadius),
            groundTop: stage.topInset + Double(groundTop)
        )
    }

    static func readerShot(_ stage: WorldStage) -> WorldShot {
        WorldShot.page(
            stage,
            sunY: stage.topInset + Double(readerSunY),
            radius: Double(readerSunRadius),
            groundTop: stage.topInset + Double(readerGroundTop)
        )
    }
}

/// Words on the sun and on the sky of the hour.
enum QuranSkyInk {
    /// The dark one of the hour's button colours. Every sun, and the moon, is light.
    static func onSun(_ sky: WorldSky) -> UInt32 {
        FSContrast.luminance(sky.button) < FSContrast.luminance(sky.onButton) ? sky.button : sky.onButton
    }

    static func isLight(_ sky: WorldSky) -> Bool {
        FSContrast.luminance(sky.ink) > 0.5
    }

    /// Titles and buttons in the bar: the sky's ink while the sky is behind it, the page's accent after.
    static func bar(isOverSky: Bool, sky: WorldSky) -> Color {
        isOverSky ? Color(hex: sky.ink) : FSColor.accent
    }
}

// MARK: - The buttons in a bar over the sky

/// A button of ours in a bar. Over a sky it has the quiet capsule of the sky's other buttons, because
/// the system's glass can turn light or dark there and white words were lost on light glass. Over the
/// page it is plain and the glass comes back, see `skyBarItem`.
struct SkyBarLabel: ViewModifier {
    let isOverSky: Bool
    let sky: WorldSky

    func body(content: Content) -> some View {
        let quiet = TodayLook.quietButton(on: sky)
        content
            .foregroundStyle(QuranSkyInk.bar(isOverSky: isOverSky, sky: sky))
            .frame(minWidth: 44, minHeight: 44)
            .background {
                if isOverSky {
                    Capsule().fill(Color(hex: quiet.color, opacity: quiet.opacity))
                }
            }
            .contentShape(Capsule())
    }
}

extension ToolbarContent {
    /// Takes the system's glass away while the button has a capsule of its own.
    @ToolbarContentBuilder
    func skyBarItem(isOverSky: Bool) -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            self.sharedBackgroundVisibility(isOverSky ? .hidden : .automatic)
        } else {
            self
        }
    }
}

// MARK: - The bar

/// When the bar stands on the sky. Pure.
enum QuranSkyBarRule {
    /// Before iOS 26 the bar gets a solid background as soon as the page moves. From iOS 26 on it has
    /// none, so the sky stays behind the words until the ground has come up to them.
    /// `titleDepth` is how far above the content the middle of those words is.
    static func isOverSky(offset: Double, groundTop: Double, titleDepth: Double, barIsClear: Bool) -> Bool {
        offset < (barIsClear ? groundTop + titleDepth : 8)
    }

    static var barIsClear: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

/// The bar and the clock over a sky.
struct QuranSkyBar: ViewModifier {
    let isOverSky: Bool

    @Environment(WorldCamera.self) private var camera

    func body(content: Content) -> some View {
        let isLight = QuranSkyInk.isLight(camera.sky)
        bar(content, scheme: isLight ? .dark : .light)
            .fsLightStatusBar(isOverSky && isLight)
    }

    @ViewBuilder
    private func bar(_ content: Content, scheme: ColorScheme) -> some View {
        if #available(iOS 26.0, *) {
            // The system's glass follows what is behind it.
            content
        } else {
            // The scheme is what makes the search field readable on the sky. It counts only while the
            // bar has a background, so over the sky the bar has one that is clear.
            content
                .toolbarBackground(isOverSky ? AnyShapeStyle(Color.clear) : AnyShapeStyle(Material.bar), for: .navigationBar)
                .toolbarBackgroundVisibility(isOverSky ? .visible : .automatic, for: .navigationBar)
                .toolbarColorScheme(isOverSky ? scheme : nil, for: .navigationBar)
        }
    }
}

/// The big "Quran" at the leading side of the bar.
struct QuranTitleItem: ViewModifier {
    let ink: Color

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { title }
                    .sharedBackgroundVisibility(.hidden)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { title }
            }
        }
    }

    private var title: some View {
        Text("Quran")
            .fsDisplayFont(size: 32, relativeTo: .title)
            .foregroundStyle(ink)
            .lineLimit(1)
            .fixedSize()
            // The bar has a set height.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("quranTitle")
    }
}

/// How far a page has scrolled, kept without redrawing anything.
final class QuranScrollPlace {
    var offset: Double = 0
}

// MARK: - The ring

/// Which of the 30 strokes are bright, and what that means. Pure.
struct JuzRingProgress: Equatable {
    static let count = 30

    /// The first strokes that are bright, 0 to 30.
    let lit: Int
    let label: String

    /// The reading plan is the only record of what was really read. Without one the ring shows how
    /// far into the book the reading place is, and says so.
    static func make(nextPlanPage: Int?, placeJuz: Int?) -> JuzRingProgress {
        if let nextPlanPage {
            let read = (1...count).filter { ReadingPlanLayout.madina.lastPage(ofJuz: $0) < nextPlanPage }.count
            return JuzRingProgress(lit: read, label: "\(read) of \(count) juz read in your reading plan")
        }
        guard let placeJuz else {
            return JuzRingProgress(lit: 0, label: "No reading place yet")
        }
        return JuzRingProgress(
            lit: min(max(placeJuz, 0), count),
            label: "Your place is in juz \(placeJuz) of \(count). The ring shows the place, not what you have read"
        )
    }
}

/// Some of the 30 strokes, clockwise from the top.
struct JuzRingStrokes: Shape {
    let strokes: Range<Int>

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = (min(rect.width, rect.height) - QuranSkyLayout.ringLine) / 2
        let turn = 2 * Double.pi / Double(JuzRingProgress.count)
        for index in strokes {
            let start = -Double.pi / 2 + turn * (Double(index) + 0.22)
            let end = -Double.pi / 2 + turn * (Double(index) + 0.78)
            path.move(to: CGPoint(x: center.x + radius * CGFloat(cos(start)), y: center.y + radius * CGFloat(sin(start))))
            path.addArc(center: center, radius: radius, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
        }
        return path
    }
}

struct JuzRing: View {
    let progress: JuzRingProgress
    let ink: Color

    var body: some View {
        let line = StrokeStyle(lineWidth: QuranSkyLayout.ringLine, lineCap: .round)
        let side = QuranSkyLayout.ringRadius * 2 + QuranSkyLayout.ringLine
        ZStack {
            JuzRingStrokes(strokes: progress.lit..<JuzRingProgress.count).stroke(ink.opacity(0.32), style: line)
            JuzRingStrokes(strokes: 0..<progress.lit).stroke(ink, style: line)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

// MARK: - Words in the sun

/// The Arabic name of a surah, big enough to read on a sun. `onPlace` gets where the letters are on
/// the screen.
struct SurahNameInSun: View {
    /// From the bundled surah list, shown as stored.
    let arabicName: String
    var onPlace: (CGRect) -> Void = { _ in }

    var body: some View {
        Text(verbatim: arabicName)
            .font(QuranPalette.arabicFont(size: 42))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .quranSpeechLanguage("ar")
            .arabicSpeech(arabicName)
            // Already large, and the sun has a set size.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { place in
                onPlace(place)
            }
            .frame(maxWidth: QuranSkyLayout.nameWidth)
            // The font brings much air of its own.
            .frame(height: QuranSkyLayout.nameLine)
    }
}

/// The name in letters and one line under it.
struct SurahNameLines: View {
    let name: String
    let detail: String
    let isTitle: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: name)
                .fsDisplayFont(size: 21, relativeTo: .headline)
                .accessibilityAddTraits(isTitle ? .isHeader : [])
                .accessibilityIdentifier(isTitle ? "readerTitle" : "quranSunName")
            Text(verbatim: detail)
                .font(.subheadline)
        }
        .multilineTextAlignment(.center)
    }
}

// MARK: - The top of the surah list

/// The sun of the hour with the surah you are reading, the ring around it and the button on the
/// horizon. Before anything was read it offers the first surah.
struct QuranSunHero: View {
    let sura: Sura
    let position: AyahRef?
    let progress: JuzRingProgress
    /// True while the reader comes in: the ring opens and goes.
    let isLeaving: Bool
    let onNamePlace: (CGRect) -> Void
    let onOpen: () -> Void

    @Environment(WorldCamera.self) private var camera
    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sky = camera.sky
        let onSun = Color(hex: QuranSkyInk.onSun(sky))
        let wordsLeaveTheSun = typeSize.isAccessibilitySize
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                JuzRing(progress: progress, ink: Color(hex: sky.ink))
                    .scaleEffect(isLeaving ? 1.9 : 1)
                    .rotationEffect(.degrees(isLeaving ? 50 : 0))
                    .opacity(isLeaving ? 0 : 1)
                    .animation(motion ? .spring(response: 0.8, dampingFraction: 0.9) : nil, value: isLeaving)
                    .padding(.top, QuranSkyLayout.sunY - QuranSkyLayout.ringRadius - QuranSkyLayout.ringLine / 2)
                VStack(spacing: 0) {
                    SurahNameInSun(arabicName: sura.arabicName, onPlace: onNamePlace)
                    if !wordsLeaveTheSun {
                        SurahNameLines(name: sura.transliteratedName, detail: place, isTitle: false)
                    }
                }
                .foregroundStyle(onSun)
                .frame(width: QuranSkyLayout.nameWidth, height: QuranSkyLayout.sunRadius * 2 - 20)
                .contentShape(Circle())
                .onTapGesture(perform: onOpen)
                .padding(.top, QuranSkyLayout.sunY - QuranSkyLayout.sunRadius)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(sura.transliteratedName), \(place). \(progress.label)"))
                .accessibilityIdentifier("quranSun")
                Button(action: onOpen) {
                    Text(verbatim: buttonTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .buttonStyle(WorldButtonStyle(
                    fill: skin.isDark ? FSColor.onSky : FSColor.accent,
                    ink: skin.isDark ? onSun : FSColor.onAccent
                ))
                // One line, however large the text.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .padding(.top, QuranSkyLayout.groundTop - QuranSkyLayout.buttonHeight / 2 + 4)
                .accessibilityLabel(Text(verbatim: "\(buttonTitle), \(sura.transliteratedName), \(place)"))
                .accessibilityIdentifier("continueReading")
            }
            .frame(maxWidth: .infinity, minHeight: QuranSkyLayout.heroHeight, alignment: .top)
            if wordsLeaveTheSun {
                SurahNameLines(name: sura.transliteratedName, detail: place, isTitle: false)
                    .foregroundStyle(FSColor.text)
                    .padding(.horizontal, 24)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var buttonTitle: String {
        position == nil ? "Start reading" : "Keep reading"
    }

    private var place: String {
        guard let position else { return "\(sura.ayahCount) ayahs" }
        return "Ayah \(position.aya) of \(sura.ayahCount)"
    }
}
