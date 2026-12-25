import SwiftUI

/// The compass, straight on the sky of the hour. The rose turns with the iPhone, a round mark on its
/// rim shows the exact direction of the Qibla, and the fixed arrow at the top is the way the iPhone
/// points. The sun (or the moon) stands in the direction of the Qibla too and comes to the middle as
/// the user turns to face it; it belongs to the background (`QiblaLayout.shot`), and what is drawn on
/// it here follows it.
struct QiblaCompass: View {
    /// Degrees from true north, or nil when the location is unknown.
    let bearing: Double?
    /// Device heading in degrees from north, or nil without a compass.
    let heading: Double?
    let guidance: QiblaGuidance.State
    let layout: QiblaLayout
    let sky: WorldSky

    @Environment(\.motionEnabled) private var motionEnabled

    /// Accumulated, unwrapped rotations actually drawn, so springs always take the short way round.
    @State private var dialRotation: Double
    @State private var needleRotation: Double
    /// Whole numbers at rest; animating to the next one pulses the ring once.
    @State private var alignedPulse: Double = 0
    /// Counts each time the user comes to face the Qibla, for the success haptic.
    @State private var alignedCount = 0

    init(bearing: Double?, heading: Double?, guidance: QiblaGuidance.State, layout: QiblaLayout, sky: WorldSky) {
        self.bearing = bearing
        self.heading = heading
        self.guidance = guidance
        self.layout = layout
        self.sky = sky
        _dialRotation = State(initialValue: Self.dialTarget(heading: heading))
        _needleRotation = State(initialValue: Self.needleTarget(bearing: bearing, heading: heading))
    }

    private var isAligned: Bool {
        guidance == .aligned
    }

    private var side: CGFloat { CGFloat(layout.side) }
    private var scale: CGFloat { CGFloat(layout.scale) }
    private var ink: Color { Color(hex: sky.ink) }

    private static func dialTarget(heading: Double?) -> Double {
        QiblaGuidance.dialRotation(heading: heading)
    }

    private static func needleTarget(bearing: Double?, heading: Double?) -> Double {
        guard let bearing = bearing else { return 0 }
        return QiblaGuidance.needleRotation(bearing: bearing, heading: heading)
    }

    /// The rose turns on this spring, and the light in the shader on the same one, so they keep together.
    private static let turnResponse = 0.6
    private static let turnDamping = 0.85
    static let sunFeel = WorldMove.Feel(stiffness: pow(2 * Double.pi / turnResponse, 2), ratio: turnDamping)

    private var turnAnimation: Animation? {
        motionEnabled ? .spring(response: Self.turnResponse, dampingFraction: Self.turnDamping) : nil
    }

    var body: some View {
        let dialGoal = Self.dialTarget(heading: heading)
        let needleGoal = Self.needleTarget(bearing: bearing, heading: heading)
        return ZStack {
            alignedRing
            if bearing != nil {
                QiblaLightMarks(layout: layout, sky: sky)
            }
            dial
                .rotationEffect(.degrees(dialRotation))
            if bearing != nil {
                rimMark
                    .rotationEffect(.degrees(needleRotation))
            }
            headingMark
        }
        .frame(width: side, height: side)
        .onChange(of: dialGoal) { _, target in
            let next = QiblaGuidance.unwrappedRotation(from: dialRotation, to: target)
            withAnimation(turnAnimation) {
                dialRotation = next
            }
        }
        .onChange(of: needleGoal) { _, target in
            let next = QiblaGuidance.unwrappedRotation(from: needleRotation, to: target)
            withAnimation(turnAnimation) {
                needleRotation = next
            }
        }
        .onChange(of: isAligned) { _, aligned in
            guard aligned else { return }
            alignedCount += 1
            if motionEnabled {
                withAnimation(.easeOut(duration: 1.1)) {
                    alignedPulse = floor(alignedPulse) + 1
                }
            }
        }
        .sensoryFeedback(.success, trigger: alignedCount)
        .sensoryFeedback(trigger: QiblaGuidance.tickStep(heading: heading, bearing: bearing)) { old, new in
            // A light tick for each step while closing in on the Qibla. Nothing when it comes
            // into or leaves range, and nothing once aligned: the success haptic covers that.
            guard old != nil, new != nil, !isAligned else { return nil }
            return .selection
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityValue(Text(accessibilityValueText))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("qiblaCompass")
    }

    private var accessibilityText: String {
        guard let bearing = bearing else {
            return "Qibla compass. Qibla direction needs your location"
        }
        return "Qibla is \(QiblaGuidance.spokenBearing(bearing))"
    }

    private var accessibilityValueText: String {
        if let detail = QiblaGuidance.spokenTurnDetail(heading: heading, bearing: bearing) {
            return "\(guidance.text), \(detail)"
        }
        return guidance.text
    }

    /// A soft ring that swells and fades once when the user comes to face the Qibla.
    private var alignedRing: some View {
        FSSoftOutline(shape: Circle().inset(by: 6), color: Color(hex: sky.sun), lineWidth: 8)
            .modifier(PulseEffect(progress: alignedPulse, growth: 0.08))
            .allowsHitTesting(false)
    }

    // MARK: The rose

    private var dial: some View {
        ZStack {
            CompassTicks(every: 5, outerInset: 4 * scale, length: 7 * scale, skippingMultiplesOf: 30)
                .stroke(ink.opacity(isAligned ? 1 : 0.6), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            CompassTicks(every: 30, outerInset: 4 * scale, length: 12 * scale, skippingMultiplesOf: 90)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            CompassTicks(every: 90, outerInset: 4 * scale, length: 16 * scale)
                .stroke(ink, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            ForEach(Self.degreeMarks, id: \.self) { mark in
                label(String(mark), at: Double(mark))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
            ForEach(Self.cardinals, id: \.self) { letter in
                label(letter, at: 90 * Double(Self.cardinals.firstIndex(of: letter) ?? 0))
                    .font(.headline.weight(.bold))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .frame(width: side, height: side)
    }

    /// The numbered marks between the cardinal letters.
    private static let degreeMarks = [30, 60, 120, 150, 210, 240, 300, 330]
    /// A quarter turn apart.
    private static let cardinals = ["N", "E", "S", "W"]

    /// A letter or number on the rose that stays upright as the rose turns.
    private func label(_ text: String, at degrees: Double) -> some View {
        let radians = degrees * Double.pi / 180
        let radius = 118 * scale
        return Text(verbatim: text)
            .fsSkyText(ink, shadow: QuranSkyInk.isLight(sky) ? 0.7 : 0, radius: 3, y: 1)
            .rotationEffect(.degrees(-dialRotation))
            .offset(x: radius * CGFloat(sin(radians)), y: -radius * CGFloat(cos(radians)))
    }

    // MARK: The two marks that meet

    /// On the rim, at the exact direction of the Qibla. It comes under the arrow when the user faces it.
    private var rimMark: some View {
        Circle()
            .fill(ink)
            .overlay(QiblaKaabaMark(side: 9, fill: Color(hex: sky.gradient.middle), band: ink))
            .frame(width: 20, height: 20)
            .offset(y: -140 * scale)
    }

    /// A fixed mark above the rose: the way the top of the iPhone points.
    private var headingMark: some View {
        HeadingMark()
            .fill(ink)
            .frame(width: 20, height: 12)
            .offset(y: -(side / 2 + 14))
            .allowsHitTesting(false)
    }
}

/// What stands on the light, and the line from the middle of the compass to it. Redrawn while the
/// background moves, so it never leaves the sun.
private struct QiblaLightMarks: View {
    let layout: QiblaLayout
    let sky: WorldSky

    @Environment(WorldCamera.self) private var camera

    var body: some View {
        WorldTimeline { numbers in
            // The sun's own place, with the scrolling taken out: the compass scrolls by itself.
            let x = CGFloat(Double(numbers[WorldNumbers.Slot.sunX]) - layout.centerX)
            let y = CGFloat(Double(numbers[WorldNumbers.Slot.sunY]) + camera.scroll - layout.centerY)
            let radius = CGFloat(numbers[WorldNumbers.Slot.sunRadius])
            let distance = hypot(x, y)
            // While it comes in from above, before the first direction, it carries nothing.
            if distance < CGFloat(layout.side) / 2 {
                ZStack {
                    pointer(x: x, y: y, distance: distance, radius: radius)
                    QiblaKaabaMark(
                        side: 8 * CGFloat(layout.scale) + radius * 0.44,
                        fill: Color(hex: QuranSkyInk.onSun(sky)),
                        band: Color(hex: sky.sun)
                    )
                    .offset(x: x, y: y)
                }
            }
        }
        .frame(width: CGFloat(layout.side), height: CGFloat(layout.side))
    }

    /// Gone once the light has reached the middle.
    @ViewBuilder
    private func pointer(x: CGFloat, y: CGFloat, distance: CGFloat, radius: CGFloat) -> some View {
        let length = distance - radius - 5
        if length > 2 {
            let ink = Color(hex: sky.ink)
            ZStack {
                PointerLine(end: CGVector(dx: x / distance * length, dy: y / distance * length))
                    .stroke(ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                Circle()
                    .fill(ink)
                    .frame(width: 12, height: 12)
            }
            .opacity(Double(min(1, (length - 2) / 12)))
        }
    }
}

/// A line from the middle of the view.
private struct PointerLine: Shape {
    let end: CGVector

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX + end.dx, y: rect.midY + end.dy))
        return path
    }
}

/// A square with a band near its top.
private struct QiblaKaabaMark: View {
    let side: CGFloat
    let fill: Color
    let band: Color

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.1, style: .continuous)
            .fill(fill)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(band)
                    .frame(height: side * 0.13)
                    .padding(.top, side * 0.22)
            }
            .frame(width: side, height: side)
    }
}

/// Radial tick marks every `every` degrees, drawn inward from `outerInset` points inside the edge.
private struct CompassTicks: Shape {
    let every: Double
    let outerInset: CGFloat
    let length: CGFloat
    var skippingMultiplesOf: Double? = nil

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2 - outerInset
        let inner = outer - length
        var degrees: Double = 0
        while degrees < 360 {
            let skip: Bool
            if let multiple = skippingMultiplesOf {
                skip = degrees.truncatingRemainder(dividingBy: multiple) == 0
            } else {
                skip = false
            }
            if !skip {
                let radians = degrees * Double.pi / 180
                let dx = CGFloat(sin(radians))
                let dy = -CGFloat(cos(radians))
                path.move(to: CGPoint(x: center.x + dx * outer, y: center.y + dy * outer))
                path.addLine(to: CGPoint(x: center.x + dx * inner, y: center.y + dy * inner))
            }
            degrees += every
        }
        return path
    }
}

/// A small triangle pointing down at the rose.
private struct HeadingMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
