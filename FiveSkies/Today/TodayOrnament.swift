import SwiftUI

// The ornament of the Today hero: the gold arc and corner rosettes of the Mihrab skin, the
// day arc, sun and clouds of the Iznik skin, and the shade that keeps the words readable.
// Continuous motion here goes through `AmbientTimeline`; the arcs draw once through `motionEnabled`.
// Moving at once, at most: the sky itself, the two rosettes (Mihrab) or the clouds (Iznik).

/// The strip at the foot of the hero that belongs to the skyline. The words end above it, so no
/// dome or minaret ever sits behind them.
enum TodayHeroLayout {
    static let tileStripHeight: CGFloat = 24
    static let archRowHeight: CGFloat = 34

    /// Points kept clear under the words.
    static func skylineFoot(for skin: FSSkin) -> CGFloat {
        switch skin {
        case .mihrab: return 66
        // The tile strip and the arch row cover the foot of the sky in this skin.
        case .iznik: return 56 + tileStripHeight + archRowHeight
        }
    }

    /// Where the sun or moon sits inside the arch: under the name, to the right of the time and
    /// the countdown.
    static let archCelestialCenter = UnitPoint(x: 0.84, y: 0.56)

    /// Whether the sun or moon is drawn inside the arch. Larger text needs its place.
    static func showsArchCelestial(at size: DynamicTypeSize, screenWidth: CGFloat) -> Bool {
        size <= .xLarge && fitsMarker(screenWidth: screenWidth)
    }

    /// Whether the sun and moon have room beside the words. Not on a small iPhone with Display Zoom.
    static func fitsMarker(screenWidth: CGFloat) -> Bool {
        screenWidth >= 350
    }

    /// Whether the day arc is drawn round the words. At the accessibility sizes they fill the panel.
    static func showsDayArc(at size: DynamicTypeSize) -> Bool {
        !size.isAccessibilitySize
    }
}

/// The maths behind the two arcs. Pure, so it is unit tested.
enum TodayArcMath {
    /// When the current stretch began: the latest prayer time at or before `now`, or last
    /// night's Isha (taken as a day before today's) when `now` is before Fajr.
    static func periodStart(now: Date, day: PrayerDay) -> Date {
        var start = day.isha.addingTimeInterval(-86_400)
        for prayer in Prayer.allCases where day.time(of: prayer) <= now {
            start = max(start, day.time(of: prayer))
        }
        return start
    }

    /// How far `now` is from the last prayer time to the next one, 0 to 1.
    static func periodProgress(now: Date, day: PrayerDay) -> Double {
        let start = periodStart(now: now, day: day)
        let end = day.nextPrayer(after: now).time
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / span))
    }

    /// Where a prayer's tick sits on the day arc. Fajr is near the left foot, Isha near the right.
    static let firstTick = 0.06
    static let lastTick = 0.94

    /// Where a time between Fajr and Isha sits along the day arc, 0 at the left foot to 1 at the right.
    static func dayShare(of date: Date, day: PrayerDay) -> Double {
        let span = day.isha.timeIntervalSince(day.fajr)
        guard span > 0 else { return 0.5 }
        let raw = min(1, max(0, date.timeIntervalSince(day.fajr) / span))
        return firstTick + (lastTick - firstTick) * raw
    }

    /// Where the sun or moon marker sits: on the arc by day, resting at a foot before Fajr and after Isha.
    static func nowShare(now: Date, day: PrayerDay) -> Double {
        if now < day.fajr {
            return 0
        }
        if now > day.isha {
            return 1
        }
        return dayShare(of: now, day: day)
    }

    /// How square the shoulders of the day arc are. 2 is a plain ellipse, which runs through the
    /// prayer name; 4 keeps to the clear band over the words and then to the sides of the panel.
    static let arcSquareness = 4.0

    /// The point at `share` along an arch with full shoulders that stands on `base` and peaks at `peak`.
    static func arcPoint(share: Double, left: CGFloat, right: CGFloat, base: CGFloat, peak: CGFloat) -> CGPoint {
        let angle = Double.pi * min(1, max(0, share))
        let across = cos(angle)
        let up = sin(angle)
        // How much further out than an ellipse the arch is in this direction: 1 at the feet and the peak.
        let reach = pow(pow(abs(across), arcSquareness) + pow(abs(up), arcSquareness), -1 / arcSquareness)
        return CGPoint(
            x: (left + right) / 2 - (right - left) / 2 * CGFloat(reach * across),
            y: base - (base - peak) * CGFloat(reach * up)
        )
    }

    /// Whether the marker on the day arc is the sun. A crescent otherwise.
    static func showsSun(phase: Prayer, isFixedTheme: Bool) -> Bool {
        if isFixedTheme {
            return false
        }
        switch phase {
        case .dhuhr, .asr, .maghrib: return true
        case .fajr, .isha: return false
        }
    }
}

// MARK: - Mihrab

/// The curved top of the pointed arch as an open line, from one shoulder over the tip to the other.
/// The same curve as `FSPointedArch`, without its sides and foot.
struct TodayArchTop: Shape {
    var rise: CGFloat = 0.54

    func path(in rect: CGRect) -> Path {
        let shoulder = min(rect.width * rise, rect.height * 0.6)
        let y = rect.minY + shoulder
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: y))
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.minX, y: y - shoulder * 0.5),
            control2: CGPoint(x: rect.minX + rect.width * 0.265, y: rect.minY + shoulder * 0.26)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: y),
            control1: CGPoint(x: rect.maxX - rect.width * 0.265, y: rect.minY + shoulder * 0.26),
            control2: CGPoint(x: rect.maxX, y: y - shoulder * 0.5)
        )
        return path
    }
}

/// The gold arc inside the arch: a faint track, and a bright part that grows from the left
/// shoulder as the time to the next prayer runs down. It draws itself once when Today opens.
struct TodayArchArc: View {
    /// 0 just after the last prayer time, 1 at the next one.
    let progress: Double
    let revealed: Bool

    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        let shown = revealed || !motionEnabled
        let amount = CGFloat(min(1, max(0, progress)))
        return ZStack {
            TodayArchTop()
                .stroke(skin.accent.opacity(0.22), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            TodayArchTop()
                .trim(from: 0, to: shown ? amount : 0)
                .stroke(skin.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .animation(motionEnabled ? .easeOut(duration: 1.4).delay(0.4) : nil, value: shown)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A 16 fold rosette for a corner of the frame. Turns once every 90 seconds while ambient
/// motion is on; at rest it stands still.
struct TodayCornerRosette: View {
    var clockwise = true
    var size: CGFloat = 40

    @Environment(\.fsSkin) private var skin

    var body: some View {
        let rosette = FSRosette16(innerStar: false).stroke(skin.accent.opacity(0.7), lineWidth: 1)
        AmbientTimeline { time in
            let turn = 360 * MotionWave.fraction((time ?? 0) / 90)
            rosette.rotationEffect(.degrees(clockwise ? turn : -turn))
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small gold crescent that sits under the tip of the arch.
struct TodayArchCrescent: View {
    @Environment(\.fsSkin) private var skin

    var body: some View {
        FSCrescent()
            .fill(skin.accentBright.opacity(0.9))
            .frame(width: 14, height: 14)
            .fsGlow(radius: 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Iznik

/// The day arc from its left foot up to `upTo` of the way round. `upTo` animates.
struct TodayDayArcShape: Shape {
    var upTo: Double = 1
    /// Points kept clear above the peak and below the feet.
    var topClear: CGFloat
    var bottomClear: CGFloat
    var sideInset: CGFloat = 22

    var animatableData: Double {
        get { upTo }
        set { upTo = newValue }
    }

    static func point(
        share: Double,
        in rect: CGRect,
        topClear: CGFloat,
        bottomClear: CGFloat,
        sideInset: CGFloat = 22
    ) -> CGPoint {
        let base = rect.maxY - bottomClear
        let peak = min(base - 40, rect.minY + topClear)
        return TodayArcMath.arcPoint(
            share: share,
            left: rect.minX + sideInset,
            right: rect.maxX - sideInset,
            base: base,
            peak: peak
        )
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let end = min(1, max(0, upTo))
        guard end > 0 else { return path }
        let steps = max(2, Int((60 * end).rounded(.up)))
        for step in 0...steps {
            let share = end * Double(step) / Double(steps)
            let spot = Self.point(
                share: share,
                in: rect,
                topClear: topClear,
                bottomClear: bottomClear,
                sideInset: sideInset
            )
            if step == 0 {
                path.move(to: spot)
            } else {
                path.addLine(to: spot)
            }
        }
        return path
    }
}

/// The day as an arc across the sky panel: a tick for each prayer, the part of the day that has
/// passed drawn brighter, and the sun (or a crescent at night) where the day has reached.
/// The passed part draws itself once when Today opens. Nothing here loops.
struct TodayDayArc: View {
    let day: PrayerDay
    let now: Date
    let next: Prayer
    let phase: Prayer
    let topClear: CGFloat
    /// The strip the skyline keeps to at the bottom of the panel. The arc stands just above it.
    let skylineFoot: CGFloat
    let revealed: Bool

    @AppStorage(SkyTheme.storageKey) private var storedTheme: SkyTheme = SkyTheme.defaultTheme
    @Environment(\.motionEnabled) private var motionEnabled

    init(
        day: PrayerDay,
        now: Date,
        next: Prayer,
        phase: Prayer,
        topClear: CGFloat,
        skylineFoot: CGFloat,
        revealed: Bool
    ) {
        self.day = day
        self.now = now
        self.next = next
        self.phase = phase
        self.topClear = topClear
        self.skylineFoot = skylineFoot
        self.revealed = revealed
    }

    var body: some View {
        let shown = revealed || !motionEnabled
        let share = TodayArcMath.nowShare(now: now, day: day)
        let theme = SkyTheme.effective(stored: storedTheme, arguments: SkyTheme.processArguments)
        let isFixedTheme = SkyStyle.style(forTheme: theme) != nil
        let showsSun = TodayArcMath.showsSun(phase: phase, isFixedTheme: isFixedTheme)
        return GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size)
            let skylineTop = SkylineLayout.top(in: rect.size, fraction: 0, foot: skylineFoot)
            let bottomClear = max(0, rect.height - skylineTop - 20)
            let markerSpot = TodayDayArcShape.point(share: share, in: rect, topClear: topClear, bottomClear: bottomClear)
            ZStack(alignment: .topLeading) {
                TodayDayArcShape(upTo: 1, topClear: topClear, bottomClear: bottomClear)
                    .stroke(FSColor.onSky.opacity(0.32), lineWidth: 1.2)
                TodayDayArcShape(upTo: shown ? share : 0, topClear: topClear, bottomClear: bottomClear)
                    .stroke(FSColor.onSky.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .animation(motionEnabled ? .easeOut(duration: 1.6).delay(0.2) : nil, value: shown)
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    let spot = TodayDayArcShape.point(
                        share: TodayArcMath.dayShare(of: day.time(of: prayer), day: day),
                        in: rect,
                        topClear: topClear,
                        bottomClear: bottomClear
                    )
                    let isNext = prayer == next
                    Circle()
                        .fill(FSColor.onSky)
                        .frame(width: isNext ? 9 : 6, height: isNext ? 9 : 6)
                        .overlay(
                            Circle()
                                .stroke(FSColor.onSky.opacity(isNext ? 0.55 : 0), lineWidth: 1.5)
                                .frame(width: 17, height: 17)
                        )
                        .position(spot)
                }
                if TodayHeroLayout.fitsMarker(screenWidth: rect.width) {
                    markerBody(showsSun: showsSun)
                        .position(markerSpot)
                        .opacity(shown ? 1 : 0)
                        .animation(motionEnabled ? .easeOut(duration: 0.8).delay(1.2) : nil, value: shown)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func markerBody(showsSun: Bool) -> some View {
        if showsSun {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(stops: [
                                Gradient.Stop(color: Color(hex: 0xFFF8DC, opacity: 0.7), location: 0),
                                Gradient.Stop(color: Color(hex: 0xFFF8DC, opacity: 0.24), location: 0.45),
                                Gradient.Stop(color: Color(hex: 0xFFF8DC, opacity: 0), location: 1)
                            ]),
                            center: .center,
                            startRadius: 0,
                            endRadius: 40
                        )
                    )
                    .frame(width: 80, height: 80)
                Circle()
                    .fill(Color(hex: 0xFFF8DC))
                    .frame(width: 28, height: 28)
            }
        } else {
            FSCrescent()
                .fill(Color(hex: 0xFBE3A1))
                .frame(width: 22, height: 22)
                .background {
                    // A round glow drawn as a gradient, so no blur runs over the moving sky.
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(hex: 0xFBE3A1, opacity: 0.4), Color(hex: 0xFBE3A1, opacity: 0)],
                            center: .center,
                            startRadius: 4,
                            endRadius: 24
                        ))
                        .frame(width: 48, height: 48)
                }
        }
    }
}

/// Three small clouds near the edges of the day sky. They drift a few points from side to side,
/// very slowly, while ambient motion is on. Shown only on the living day skies.
struct TodayClouds: View {
    let phase: Prayer

    @AppStorage(SkyTheme.storageKey) private var storedTheme: SkyTheme = SkyTheme.defaultTheme

    init(phase: Prayer) {
        self.phase = phase
    }

    private struct Cloud {
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let opacity: Double
        let period: Double
    }

    private static let clouds: [Cloud] = [
        Cloud(x: 0.8, y: 0.36, width: 78, opacity: 0.55, period: 28),
        Cloud(x: 0.12, y: 0.52, width: 50, opacity: 0.45, period: 38),
        Cloud(x: 0.88, y: 0.66, width: 54, opacity: 0.6, period: 48)
    ]

    /// Clouds belong to the two bright day skies.
    static func isShown(phase: Prayer, isFixedTheme: Bool) -> Bool {
        guard !isFixedTheme else { return false }
        switch phase {
        case .dhuhr, .asr: return true
        case .fajr, .maghrib, .isha: return false
        }
    }

    var body: some View {
        let theme = SkyTheme.effective(stored: storedTheme, arguments: SkyTheme.processArguments)
        let isFixedTheme = SkyStyle.style(forTheme: theme) != nil
        return GeometryReader { proxy in
            if Self.isShown(phase: phase, isFixedTheme: isFixedTheme) {
                AmbientTimeline(every: AmbientPace.drift) { time in
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.clouds.indices, id: \.self) { index in
                            let cloud = Self.clouds[index]
                            let sway = time.map { MotionWave.breath($0, period: cloud.period, offset: Double(index) * 0.31) } ?? 0.5
                            cloudShape(width: cloud.width)
                                .opacity(cloud.opacity)
                                .position(
                                    x: proxy.size.width * cloud.x + CGFloat(sway - 0.5) * 36,
                                    y: proxy.size.height * cloud.y
                                )
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func cloudShape(width: CGFloat) -> some View {
        ZStack {
            Capsule()
                .fill(FSColor.onSky)
                .frame(width: width, height: width * 0.12)
            Capsule()
                .fill(FSColor.onSky)
                .frame(width: width * 0.62, height: width * 0.11)
                .offset(x: width * 0.2, y: -width * 0.07)
        }
    }
}

// MARK: - Both skins

/// A soft dark oval behind the headline, so the name and time keep their contrast on the
/// warm bands of the Asr, sunset and themed skies. Invisible on the night skies.
struct TodayHeroShade: View {
    /// Strength at the middle of the oval.
    static let strength = 0.22

    var body: some View {
        Rectangle()
            .fill(
                EllipticalGradient(
                    gradient: Gradient(stops: [
                        Gradient.Stop(color: Color(hex: 0x0A0F24, opacity: Self.strength), location: 0),
                        Gradient.Stop(color: Color(hex: 0x0A0F24, opacity: Self.strength * 0.6), location: 0.5),
                        Gradient.Stop(color: Color(hex: 0x0A0F24, opacity: 0), location: 1)
                    ]),
                    center: UnitPoint(x: 0.5, y: 0.45),
                    startRadiusFraction: 0,
                    endRadiusFraction: 0.6
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
