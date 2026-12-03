import SwiftUI

/// Where things sit in the opening moment. Pure geometry, so it is unit tested.
enum IntroLayout {
    static let starCount = 9
    /// How far the arch grows as it opens into Today.
    static let doorGrowth: CGFloat = 6.5
    /// The share of the arch outline, from the bottom left corner, that reaches a little past the
    /// tip. Drawn twice, once mirrored, so both sides trace up from the ground and meet at the top.
    static let halfArchTrim: CGFloat = 0.385

    /// The arch: a little above the middle of the screen, never wider than 280 points.
    static func archRect(in size: CGSize) -> CGRect {
        let width = max(1, min(size.width * 0.6, 280))
        let height = width * 1.3
        let midY = size.height * 0.4
        return CGRect(x: (size.width - width) / 2, y: midY - height / 2, width: width, height: height)
    }

    /// `rect` grown by `scale` around its own centre.
    static func scaled(_ rect: CGRect, by scale: CGFloat) -> CGRect {
        let width = rect.width * scale
        let height = rect.height * scale
        return CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    /// The arch as it opens: its own size at 0, far larger than the screen at 1.
    static func doorRect(arch: CGRect, exit: Double) -> CGRect {
        scaled(arch, by: 1 + doorGrowth * CGFloat(IntroTimeline.easeInOut(exit)))
    }

    /// A fixed place for star `index`, inside the straight and lower curved part of the arch.
    static func starPoint(_ index: Int, in arch: CGRect) -> CGPoint {
        let x = 0.2 + 0.6 * MotionWave.hash(index, salt: 3)
        let y = 0.24 + 0.68 * MotionWave.hash(index, salt: 7)
        return CGPoint(x: arch.minX + arch.width * CGFloat(x), y: arch.minY + arch.height * CGFloat(y))
    }

    /// Star sizes repeat 1.6, 2.2, 2.8 points.
    static func starSize(_ index: Int) -> CGFloat {
        1.6 + 0.6 * CGFloat(index % 3)
    }

    /// The centre and radius of the small arc the sun travels on (Iznik).
    static func sunArcCenter(in arch: CGRect) -> CGPoint {
        CGPoint(x: arch.midX, y: arch.minY + arch.height * 0.74)
    }

    static func sunArcRadius(in arch: CGRect) -> CGFloat {
        arch.width * 0.4
    }

    /// The sun starts low on the left (190 degrees) and ends at the top of the arc (270 degrees).
    static func sunAngle(share: Double) -> Double {
        190 + 80 * min(1, max(0, share))
    }

    static func sunPoint(in arch: CGRect, share: Double) -> CGPoint {
        let center = sunArcCenter(in: arch)
        let radius = sunArcRadius(in: arch)
        let angle = CGFloat(sunAngle(share: share) * Double.pi / 180)
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
}

/// The whole screen with a pointed arch cut out of it. Filled with the even-odd rule, so
/// whatever is behind shows through the arch.
struct IntroArchDoor: Shape {
    var arch: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addPath(FSPointedArch().path(in: arch))
        return path
    }
}

/// The upper half of a circle, from the left end over the top to the right end. Meant to be stroked.
struct IntroSunArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width / 2, rect.height)
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.maxY),
            radius: radius,
            startAngle: Angle.degrees(180),
            endAngle: Angle.degrees(360),
            clockwise: false
        )
        return path
    }
}

/// The opening moment, drawn in code with the skin's palette and ornament.
/// `progress` builds the picture from 0 to 1; `exit` then opens the arch into the screen behind
/// from 0 to 1. Both animate, and the view holds no state and starts no timer: at
/// `progress` 1 and `exit` 0 it is the still frame.
struct IntroView: View, Animatable {
    let skin: FSSkin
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

    /// Night ink in Mihrab; pure white in Iznik, the same white as the light launch screen.
    static func groundColor(for skin: FSSkin) -> Color {
        skin.isDark ? skin.ground : skin.panel
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let arch = IntroLayout.archRect(in: size)
            ZStack {
                ground(arch: arch)
                if showsArt {
                    art(size: size, arch: arch)
                        .opacity(1 - IntroTimeline.share(exit, in: IntroTimeline.Span(start: 0, end: 0.45)))
                }
            }
            .frame(width: size.width, height: size.height)
            .opacity(1 - IntroTimeline.share(exit, in: IntroTimeline.Span(start: 0.5, end: 1)))
        }
        .ignoresSafeArea()
    }

    // MARK: - Ground and the opening arch

    @ViewBuilder
    private func ground(arch: CGRect) -> some View {
        let launch = Self.launchColor(isDark: launchIsDark)
        let fillColor = Self.groundColor(for: skin)
        if !showsArt {
            Rectangle().fill(launch)
        } else if exit <= 0 {
            ZStack {
                Rectangle().fill(launch)
                Rectangle().fill(fillColor)
                    .opacity(IntroTimeline.eased(progress, in: IntroTimeline.ground))
            }
        } else {
            let door = IntroLayout.doorRect(arch: arch, exit: exit)
            let veil = 1 - IntroTimeline.share(exit, in: IntroTimeline.Span(start: 0, end: 0.5))
            ZStack {
                IntroArchDoor(arch: door)
                    .fill(fillColor, style: FillStyle(eoFill: true))
                FSPointedArch()
                    .fill(fillColor)
                    .opacity(veil)
                    .frame(width: door.width, height: door.height)
                    .position(x: door.midX, y: door.midY)
                FSPointedArch()
                    .stroke(skin.accent, lineWidth: 1.5)
                    .opacity(skin.isDark ? 1 : min(1, exit * 5) * 0.7)
                    .frame(width: door.width, height: door.height)
                    .position(x: door.midX, y: door.midY)
            }
        }
    }

    // MARK: - Art

    @ViewBuilder
    private func art(size: CGSize, arch: CGRect) -> some View {
        ZStack {
            if skin.isDark {
                mihrabArt(arch: arch)
            } else {
                iznikArt(size: size, arch: arch)
            }
            words(size: size, arch: arch)
        }
    }

    /// Mihrab: a gold arch line traces itself, a rosette opens from the centre, the crescent
    /// rises out of it and the stars come out.
    private func mihrabArt(arch: CGRect) -> some View {
        let line = IntroTimeline.eased(progress, in: IntroTimeline.line)
        let open = IntroTimeline.eased(progress, in: IntroTimeline.rosette)
        let rise = IntroTimeline.eased(progress, in: IntroTimeline.celestial)
        let rosetteSize = arch.width * 0.46
        let rosetteY = arch.minY + arch.height * 0.58
        let crescentSize = arch.width * 0.17
        let crescentY = arch.minY + arch.height * (0.27 + 0.31 * CGFloat(1 - rise))
        return ZStack {
            ForEach(0..<IntroLayout.starCount, id: \.self) { index in
                Circle()
                    .fill(skin.text)
                    .frame(width: IntroLayout.starSize(index), height: IntroLayout.starSize(index))
                    .opacity(0.85 * IntroTimeline.staggered(
                        progress,
                        in: IntroTimeline.stars,
                        index: index,
                        count: IntroLayout.starCount
                    ))
                    .position(IntroLayout.starPoint(index, in: arch))
            }

            FSRosette()
                .stroke(skin.accent.opacity(0.6), lineWidth: 1)
                .frame(width: rosetteSize, height: rosetteSize)
                .scaleEffect(0.12 + 0.88 * CGFloat(open))
                .rotationEffect(Angle.degrees(45 * (1 - open)))
                .opacity(open)
                .position(x: arch.midX, y: rosetteY)

            Circle()
                .fill(RadialGradient(
                    colors: [skin.accent.opacity(0.22), skin.accent.opacity(0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: crescentSize * 1.6
                ))
                .frame(width: crescentSize * 3.2, height: crescentSize * 3.2)
                .opacity(rise)
                .position(x: arch.midX, y: crescentY)

            FSCrescent()
                .fill(skin.accentBright)
                .frame(width: crescentSize, height: crescentSize)
                .opacity(rise)
                .position(x: arch.midX, y: crescentY)

            halfArchLine(line: line, arch: arch)
            halfArchLine(line: line, arch: arch)
                .scaleEffect(x: -1, y: 1)
        }
    }

    /// One side of the arch outline, drawn from the ground up to the tip.
    private func halfArchLine(line: Double, arch: CGRect) -> some View {
        FSPointedArch()
            .trim(from: 0, to: IntroLayout.halfArchTrim * CGFloat(line))
            .stroke(skin.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            .frame(width: arch.width, height: arch.height)
            .position(x: arch.midX, y: arch.midY)
    }

    /// Iznik: a tile frieze assembles from the centre, the sun climbs a small arc into a
    /// rosette, and a cobalt arch row rises along the bottom edge.
    private func iznikArt(size: CGSize, arch: CGRect) -> some View {
        let line = IntroTimeline.eased(progress, in: IntroTimeline.line)
        let open = IntroTimeline.eased(progress, in: IntroTimeline.rosette)
        let rise = IntroTimeline.eased(progress, in: IntroTimeline.celestial)
        let center = IntroLayout.sunArcCenter(in: arch)
        let radius = IntroLayout.sunArcRadius(in: arch)
        let sun = IntroLayout.sunPoint(in: arch, share: rise)
        let top = IntroLayout.sunPoint(in: arch, share: 1)
        let sunSize = arch.width * 0.2
        let rosetteSize = arch.width * 0.5
        let friezeWidth = max(1, min(size.width - 48, 340))
        let friezeHeight: CGFloat = 26
        let rowHeight: CGFloat = 56
        return ZStack {
            IntroSunArc()
                .trim(from: 0, to: CGFloat(line))
                .stroke(skin.accentBright, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: radius * 2, height: radius)
                .position(x: center.x, y: center.y - radius / 2)

            FSRosette()
                .stroke(skin.accent.opacity(0.5), lineWidth: 1)
                .frame(width: rosetteSize, height: rosetteSize)
                .scaleEffect(0.12 + 0.88 * CGFloat(open))
                .rotationEffect(Angle.degrees(45 * (1 - open)))
                .opacity(open)
                .position(top)

            Circle()
                .fill(RadialGradient(
                    colors: [FSSkin.mihrab.accentBright, FSSkin.mihrab.accent],
                    center: .center,
                    startRadius: 0,
                    endRadius: sunSize / 2
                ))
                .overlay(Circle().strokeBorder(skin.panel, lineWidth: 2))
                .frame(width: sunSize, height: sunSize)
                .opacity(min(1, rise * 3))
                .position(sun)

            FSTileStrip(height: friezeHeight)
                .frame(width: friezeWidth)
                .mask(Rectangle().scaleEffect(x: CGFloat(line), y: 1))
                .position(x: size.width / 2, y: center.y + friezeHeight / 2)

            FSArchRow(archWidth: 78, closed: true)
                .fill(skin.accent)
                .frame(width: size.width, height: rowHeight)
                .position(x: size.width / 2, y: size.height - rowHeight / 2 + rowHeight * CGFloat(1 - rise))
        }
        .environment(\.fsSkin, skin)
    }

    // MARK: - Name, greeting and the five skies

    private func words(size: CGSize, arch: CGRect) -> some View {
        let name = IntroTimeline.eased(progress, in: IntroTimeline.name)
        let hello = IntroTimeline.eased(progress, in: IntroTimeline.greeting)
        return VStack(spacing: 0) {
            Color.clear
                .frame(height: max(0, arch.maxY + 26))
            VStack(spacing: 10) {
                Text(verbatim: IntroText.appName)
                    .font(FSFont.display(skin, size: 44, relativeTo: .largeTitle))
                    .foregroundStyle(skin.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .opacity(name)
                    .offset(y: 10 * CGFloat(1 - name))
                Text(verbatim: greeting)
                    .font(.title3)
                    .foregroundStyle(skin.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .opacity(hello)
                    .offset(y: 8 * CGFloat(1 - hello))
                skyBands
                    .padding(.top, 6)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.horizontal, 28)
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    /// The signature: five thin bands, one for each prayer sky, sweeping in once from the left.
    private var skyBands: some View {
        HStack(spacing: 6) {
            ForEach(Array(Prayer.allCases.enumerated()), id: \.offset) { index, prayer in
                let shown = IntroTimeline.staggered(
                    progress,
                    in: IntroTimeline.bands,
                    index: index,
                    count: Prayer.allCases.count
                )
                Capsule()
                    .fill(LinearGradient(
                        stops: SkyStyle.style(for: prayer).skyStops,
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .overlay(Capsule().strokeBorder(skin.hairline, lineWidth: 0.5))
                    .frame(width: 28, height: 5)
                    .scaleEffect(x: CGFloat(shown), y: 1, anchor: .leading)
                    .opacity(shown)
            }
        }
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

struct IntroView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            IntroView(skin: .mihrab, launchIsDark: true, greeting: IntroGreeting.evening, showsArt: true, progress: 1, exit: 0)
                .previewDisplayName("Mihrab, still")
            IntroView(skin: .iznik, launchIsDark: false, greeting: IntroGreeting.morning, showsArt: true, progress: 1, exit: 0)
                .previewDisplayName("Iznik, still")
            IntroView(skin: .mihrab, launchIsDark: true, greeting: IntroGreeting.evening, showsArt: true, progress: 1, exit: 0.4)
                .background(Color.blue)
                .previewDisplayName("Mihrab, opening")
        }
    }
}
