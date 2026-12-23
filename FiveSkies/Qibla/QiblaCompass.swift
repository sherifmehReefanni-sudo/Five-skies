import SwiftUI

/// A 300 point compass: a dial with degree ticks that turns with the device, a tinted disc,
/// a needle toward the Kaaba, and a fixed mark at the top for the way the iPhone points.
/// It is drawn on a sky, so its colours stay light in both skins.
struct QiblaCompass: View {
    /// Degrees from true north, or nil when the location is unknown.
    let bearing: Double?
    /// Device heading in degrees from north, or nil without a compass.
    let heading: Double?
    let guidance: QiblaGuidance.State

    /// Diameter in points.
    private static let size: CGFloat = 300

    @Environment(\.motionEnabled) private var motionEnabled

    /// Accumulated, unwrapped rotations actually drawn, so springs always take the short way round.
    @State private var dialRotation: Double
    @State private var needleRotation: Double
    /// Whole numbers at rest; animating to the next one pulses the mint ring once.
    @State private var alignedPulse: Double = 0
    /// Counts each time the user comes to face the Qibla, for the success haptic.
    @State private var alignedCount = 0

    init(bearing: Double?, heading: Double?, guidance: QiblaGuidance.State) {
        self.bearing = bearing
        self.heading = heading
        self.guidance = guidance
        _dialRotation = State(initialValue: Self.dialTarget(heading: heading))
        _needleRotation = State(initialValue: Self.needleTarget(bearing: bearing, heading: heading))
    }

    private var isAligned: Bool {
        guidance == .aligned
    }

    private static func dialTarget(heading: Double?) -> Double {
        QiblaGuidance.dialRotation(heading: heading)
    }

    private static func needleTarget(bearing: Double?, heading: Double?) -> Double {
        guard let bearing = bearing else { return 0 }
        return QiblaGuidance.needleRotation(bearing: bearing, heading: heading)
    }

    private var turnAnimation: Animation? {
        motionEnabled ? .spring(response: 0.6, dampingFraction: 0.85) : nil
    }

    var body: some View {
        let dialGoal = Self.dialTarget(heading: heading)
        let needleGoal = Self.needleTarget(bearing: bearing, heading: heading)
        return ZStack {
            glow
            alignedRing
            dial
                .rotationEffect(.degrees(dialRotation))
            disc
            needle
                .rotationEffect(.degrees(needleRotation))
                .opacity(bearing == nil ? 0.4 : 1)
            headingMark
        }
        .frame(width: Self.size, height: Self.size)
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

    private var glow: some View {
        let inner = isAligned ? QiblaPalette.mint.opacity(0.4) : Color(hex: 0xFFDE96, opacity: 0.32)
        let middle = isAligned ? QiblaPalette.mint.opacity(0.18) : Color(hex: 0x968CE6, opacity: 0.18)
        return Circle()
            .fill(
                RadialGradient(
                    gradient: Gradient(stops: [
                        Gradient.Stop(color: inner, location: 0),
                        Gradient.Stop(color: middle, location: 0.42),
                        Gradient.Stop(color: middle.opacity(0), location: 0.7)
                    ]),
                    center: .center,
                    startRadius: 0,
                    endRadius: 180
                )
            )
            .frame(width: 360, height: 360)
            .allowsHitTesting(false)
    }

    /// A soft mint ring that swells and fades once when the user comes to face the Qibla.
    private var alignedRing: some View {
        FSSoftOutline(shape: Circle().inset(by: 6), color: QiblaPalette.mint, lineWidth: 8)
            .frame(width: Self.size, height: Self.size)
            .modifier(PulseEffect(progress: alignedPulse, growth: 0.08))
            .allowsHitTesting(false)
    }

    private var dial: some View {
        let ringColor = isAligned ? QiblaPalette.mint : FSColor.onSky.opacity(0.55)
        return ZStack {
            // Two thin rings at the rim.
            if isAligned {
                FSSoftOutline(shape: Circle().inset(by: 3), color: QiblaPalette.mint, lineWidth: 5)
            }
            Circle()
                .inset(by: 3)
                .stroke(ringColor, lineWidth: 1.5)
            Circle()
                .inset(by: 8)
                .stroke(FSColor.onSky.opacity(0.22), lineWidth: 1)
            // Degree ticks: every 5, 10 and 30 degrees, and the four cardinal points.
            CompassTicks(every: 5, outerInset: 13, length: 5, skippingMultiplesOf: 10)
                .stroke(FSColor.onSky.opacity(0.32), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            CompassTicks(every: 10, outerInset: 13, length: 9, skippingMultiplesOf: 30)
                .stroke(FSColor.onSky.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            CompassTicks(every: 30, outerInset: 13, length: 13, skippingMultiplesOf: 90)
                .stroke(FSColor.onSky.opacity(0.75), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            CompassTicks(every: 90, outerInset: 13, length: 15)
                .stroke(FSColor.onSky.opacity(0.95), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            ForEach(Self.degreeMarks, id: \.self) { mark in
                degreeLabel(mark)
            }
            cardinal("N", at: 0, color: QiblaPalette.gold)
            cardinal("E", at: 90, color: FSColor.onSky)
            cardinal("S", at: 180, color: FSColor.onSky)
            cardinal("W", at: 270, color: FSColor.onSky)
        }
        .frame(width: Self.size, height: Self.size)
    }

    /// The numbered marks between the cardinal letters.
    private static let degreeMarks = [30, 60, 120, 150, 210, 240, 300, 330]
    /// How far from the centre the letters and numbers sit.
    private static let labelRadius: CGFloat = 107

    /// A letter on the dial that stays upright as the dial turns.
    private func cardinal(_ letter: String, at degrees: Double, color: Color) -> some View {
        let radians = degrees * Double.pi / 180
        return Text(letter)
            .font(.footnote.weight(.heavy))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(color)
            .rotationEffect(.degrees(-dialRotation))
            .offset(x: Self.labelRadius * CGFloat(sin(radians)), y: -Self.labelRadius * CGFloat(cos(radians)))
    }

    /// A small degree number on the dial that stays upright as the dial turns.
    private func degreeLabel(_ degrees: Int) -> some View {
        let radians = Double(degrees) * Double.pi / 180
        return Text(verbatim: String(degrees))
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .dynamicTypeSize(...DynamicTypeSize.large)
            .foregroundStyle(FSColor.onSky.opacity(0.85))
            .rotationEffect(.degrees(-dialRotation))
            .offset(x: Self.labelRadius * CGFloat(sin(radians)), y: -Self.labelRadius * CGFloat(cos(radians)))
    }

    private var disc: some View {
        // A plain see-through fill. A system material would blur the moving sky again on every frame.
        Circle()
            .fsFill(
                QiblaPalette.ink.opacity(0.3),
                shadow: Color(hex: 0x071433, opacity: 0.45),
                radius: 22,
                y: 18
            )
            .overlay(Circle().fill(FSColor.onSky.opacity(0.1)))
            .overlay(
                // A faint eight point star at the centre, under the needle.
                FSRosette(ring: 0)
                    .stroke(FSColor.onSky.opacity(0.16), lineWidth: 1)
                    .padding(26)
            )
            .overlay(Circle().strokeBorder(FSColor.onSky.opacity(0.22), lineWidth: 1))
            .frame(width: 178, height: 178)
    }

    /// A fixed mark above the dial: the way the top of the iPhone points.
    /// The Kaaba marker sits under it when the user faces the Qibla.
    private var headingMark: some View {
        HeadingMark()
            .fsFill(
                isAligned ? QiblaPalette.mint : FSColor.onSky,
                shadow: Color(hex: 0x071433, opacity: 0.5),
                radius: 4,
                y: 2
            )
            .frame(width: 16, height: 11)
            .offset(y: -(Self.size / 2 + 9))
            .allowsHitTesting(false)
    }

    private var needle: some View {
        let main = isAligned ? QiblaPalette.mint : QiblaPalette.gold
        let highlight = isAligned ? Color(hex: 0xD6FFEE) : QiblaPalette.goldLight
        return ZStack {
            NeedleHead()
                .fill(main)
            NeedleHeadHighlight()
                .fill(highlight)
            NeedleTail()
                .fill(FSColor.onSky.opacity(0.35))
            NeedleStem()
                .stroke(main.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            Circle()
                .fill(QiblaPalette.ink)
                .overlay(Circle().strokeBorder(main, lineWidth: 3))
                .frame(width: 21, height: 21)
            KaabaGlyph(band: main)
                .rotationEffect(.degrees(-needleRotation))
                .offset(y: -134)
        }
        .frame(width: Self.size, height: Self.size)
    }
}

/// A dark rounded square with a thin gold band, drawn upright at the needle tip.
private struct KaabaGlyph: View {
    let band: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(QiblaPalette.ink)
            .overlay(
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .strokeBorder(FSColor.onSky.opacity(0.6), lineWidth: 1)
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(band)
                    .frame(height: 3)
                    .padding(.top, 5)
            }
            .frame(width: 22, height: 22)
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

/// Needle shapes in a 300 by 300 design space, scaled to the rect.
private func designPoint(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + x * rect.width / 300, y: rect.minY + y * rect.height / 300)
}

private struct NeedleHead: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: designPoint(150, 66, in: rect))
        path.addLine(to: designPoint(162, 150, in: rect))
        path.addLine(to: designPoint(138, 150, in: rect))
        path.closeSubpath()
        return path
    }
}

private struct NeedleHeadHighlight: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: designPoint(150, 66, in: rect))
        path.addLine(to: designPoint(150, 150, in: rect))
        path.addLine(to: designPoint(138, 150, in: rect))
        path.closeSubpath()
        return path
    }
}

private struct NeedleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: designPoint(138, 150, in: rect))
        path.addLine(to: designPoint(150, 222, in: rect))
        path.addLine(to: designPoint(162, 150, in: rect))
        path.closeSubpath()
        return path
    }
}

/// A thin line from the needle tip out to the Kaaba marker at the rim.
private struct NeedleStem: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: designPoint(150, 66, in: rect))
        path.addLine(to: designPoint(150, 30, in: rect))
        return path
    }
}

/// A small triangle pointing down at the dial.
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
