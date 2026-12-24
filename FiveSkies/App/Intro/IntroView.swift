import SwiftUI

/// The sky behind the opening moment: what the app's own background shows now, so nothing jumps when
/// the cover goes. Before any page has framed that background it is the sky of the hour.
struct IntroSky: Equatable {
    /// nil until a page has framed the background.
    let numbers: WorldNumbers?
    let phase: Prayer
    let isDayGround: Bool

    init(numbers: WorldNumbers?, phase: Prayer, isDayGround: Bool) {
        self.numbers = numbers
        self.phase = phase
        self.isDayGround = isDayGround
    }

    @MainActor
    init(camera: WorldCamera, isDayGround: Bool) {
        self.init(
            numbers: camera.shot == WorldShot() ? nil : camera.numbers(),
            phase: camera.phase,
            isDayGround: isDayGround
        )
    }

    func numbers(in size: CGSize) -> WorldNumbers {
        if let numbers { return numbers }
        let stage = WorldStage(
            width: Double(size.width), height: Double(size.height), topInset: 0, bottomInset: 0,
            phase: phase, isDayGround: isDayGround)
        return WorldShot.page(
            stage, sunY: stage.height * 0.3, radius: stage.width * 0.24, groundTop: stage.height * 0.46).numbers
    }
}

/// Where things stand in the opening moment. Pure geometry, so it is unit tested.
enum IntroLayout {
    /// How far the lantern screen is closed when it starts to open: it still covers every corner, so
    /// not a frame of the opening goes by unseen.
    static let closed = 0.56

    /// The opening in the lantern screen: a small lit point at 0, wide enough for the words at 1.
    static func hole(in size: CGSize, share: Double) -> WorldHole {
        let open = min(1, max(0, share))
        let halfWidth = min(Double(size.width) * 0.37, 170)
        let halfHeight = min(Double(size.height) * 0.13, 112)
        return WorldHole(
            midX: Double(size.width) / 2,
            midY: Double(size.height) * 0.42,
            halfWidth: 10 + (halfWidth - 10) * open,
            halfHeight: 10 + (halfHeight - 10) * open
        )
    }

    /// The background's numbers with the lantern screen laid over them. `progress` lights the opening,
    /// `exit` then draws the screen back into it. At `exit` 1 only the sky is left.
    static func numbers(over sky: WorldNumbers, size: CGSize, progress: Double, exit: Double) -> WorldNumbers {
        let lit = IntroTimeline.eased(progress, in: IntroTimeline.opening)
        let gone = IntroTimeline.easeInOut(IntroTimeline.share(exit, in: IntroTimeline.screenOpens))
        let hole = Self.hole(in: size, share: lit)
        var numbers = sky
        numbers[WorldNumbers.Slot.lantern] = Float(exit > 0 ? closed * (1 - gone) : 1)
        numbers[WorldNumbers.Slot.glow] = Float(0.1 + 0.65 * lit + 0.25 * gone)
        numbers[WorldNumbers.Slot.irisX] = Float(hole.midX)
        numbers[WorldNumbers.Slot.irisY] = Float(hole.midY)
        numbers[WorldNumbers.Slot.hole] = Float(hole.midX)
        numbers[WorldNumbers.Slot.hole + 1] = Float(hole.midY)
        numbers[WorldNumbers.Slot.hole + 2] = Float(hole.halfWidth)
        numbers[WorldNumbers.Slot.hole + 3] = Float(hole.halfHeight)
        return numbers
    }
}

/// The opening moment: the carved lantern screen of the lessons, closed over the sky, with the name
/// and a greeting in its lit opening. `progress` builds the picture from 0 to 1; `exit` then opens the
/// screen onto the sky from 0 to 1. Both animate, and the view holds no state and starts no timer: at
/// `progress` 1 and `exit` 0 it is the still frame.
struct IntroView: View, Animatable {
    let sky: IntroSky
    /// The system launch screen is black when the iPhone is in dark mode and white otherwise.
    let launchIsDark: Bool
    let greeting: String
    /// False shows only the launch screen colour, for the instant before the decision is made.
    let showsArt: Bool
    var progress: Double
    var exit: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(progress, exit) }
        set {
            progress = newValue.first
            exit = newValue.second
        }
    }

    /// The colour the system launch screen shows: the plain system background.
    static func launchColor(isDark: Bool) -> Color {
        isDark ? Color.black : Color.white
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Self.launchColor(isDark: launchIsDark)
                    .opacity(exit > 0 ? 0 : 1)
                if showsArt {
                    WorldPicture(
                        numbers: IntroLayout.numbers(over: sky.numbers(in: size), size: size, progress: progress, exit: exit),
                        // The background of the app rests at this same moment while the cover is up.
                        time: 4,
                        size: size
                    )
                    .opacity(IntroTimeline.eased(progress, in: IntroTimeline.ground))
                    words(in: IntroLayout.hole(in: size, share: 1))
                        .opacity(1 - IntroTimeline.share(exit, in: IntroTimeline.wordsLeave))
                }
            }
            .frame(width: size.width, height: size.height)
            .opacity(1 - IntroTimeline.share(exit, in: IntroTimeline.coverLeaves))
        }
        .ignoresSafeArea()
    }

    private func words(in hole: WorldHole) -> some View {
        let name = IntroTimeline.eased(progress, in: IntroTimeline.name)
        let hello = IntroTimeline.eased(progress, in: IntroTimeline.greeting)
        return VStack(spacing: 6) {
            Text(verbatim: IntroText.appName)
                .font(FSFont.display(.mihrab, size: 42, relativeTo: .largeTitle))
                .foregroundStyle(FSSkin.mihrab.accentBright)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .opacity(name)
                .offset(y: 10 * CGFloat(1 - name))
            Text(verbatim: greeting)
                .font(.title3)
                .foregroundStyle(FSSkin.mihrab.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .opacity(hello)
                .offset(y: 8 * CGFloat(1 - hello))
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(width: CGFloat(hole.halfWidth * 2 - 44), height: CGFloat(hole.halfHeight * 2 - 40))
        .position(x: CGFloat(hole.midX), y: CGFloat(hole.midY))
    }
}

/// The words on the opening moment.
enum IntroText {
    static let appName = "Five Skies"
    static let settingTitle = "Opening screen"
    static let settingCaption = "A short greeting when you open the app, at most once every four hours. Tap anywhere to skip it."
    static let settingIdentifier = "introToggle"
    static let screenIdentifier = "introScreen"
}

/// The switch for the opening moment, as one card. Drop it into any settings screen.
struct IntroSettingsRow: View {
    @AppStorage(IntroStore.enabledKey) private var isEnabled = IntroStore.enabledByDefault

    // Written out because the private property above would make the memberwise init private.
    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $isEnabled) {
                Text(verbatim: IntroText.settingTitle)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
            }
            .tint(FSColor.accent)
            .accessibilityIdentifier(IntroText.settingIdentifier)
            Text(verbatim: IntroText.settingCaption)
                .font(.footnote)
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: FSCardPadding.regular, cornerRadius: FSRadius.large)
    }
}

#if DEBUG
struct IntroView_Previews: PreviewProvider {
    static var previews: some View {
        let sky = IntroSky(numbers: nil, phase: .maghrib, isDayGround: false)
        Group {
            IntroView(sky: sky, launchIsDark: true, greeting: IntroGreeting.evening, showsArt: true, progress: 1, exit: 0)
                .previewDisplayName("Still")
            IntroView(sky: sky, launchIsDark: true, greeting: IntroGreeting.evening, showsArt: true, progress: 1, exit: 0.4)
                .previewDisplayName("Opening")
        }
    }
}
#endif
