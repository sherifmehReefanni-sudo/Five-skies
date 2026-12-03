import SwiftUI

/// The line work of every guide figure, drawn in a 100 by 100 square. No image assets.
/// Figures are faceless stick shapes or plain marks: a head is only a ring, and a part of it
/// is pointed out by a heavier stretch of that ring with a water drop beside it.
enum GuideFigureArt {
    enum Layer: Equatable, Sendable {
        /// The thin lines of the figure.
        case line
        /// The few heavier strokes that point out a part.
        case bold
        /// The faint floor line under a whole body.
        case ground
    }

    /// The side of the square every figure is drawn in.
    static let side: CGFloat = 100

    static func path(_ figure: GuideFigure, layer: Layer) -> Path {
        switch layer {
        case .line: return linePath(figure)
        case .bold: return boldPath(figure)
        case .ground: return groundPath(figure)
        }
    }

    // MARK: - Small tools

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    /// A broken line through the points, as its own stroke.
    private static func addLine(_ path: inout Path, _ points: [CGPoint]) {
        guard let first = points.first else { return }
        path.move(to: first)
        for next in points.dropFirst() {
            path.addLine(to: next)
        }
    }

    private static func addRing(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    /// Part of a ring, from one angle to the other in degrees (0 is the right side, 90 is the bottom).
    private static func addArc(
        _ path: inout Path,
        _ x: CGFloat,
        _ y: CGFloat,
        _ radius: CGFloat,
        from: Double,
        to: Double
    ) {
        var arc = Path()
        arc.addArc(
            center: point(x, y),
            radius: radius,
            startAngle: Angle(degrees: from),
            endAngle: Angle(degrees: to),
            clockwise: false
        )
        path.addPath(arc)
    }

    /// A water drop about 15 tall, centred on (x, y).
    private static func addDrop(_ path: inout Path, _ x: CGFloat, _ y: CGFloat) {
        path.move(to: point(x, y - 8))
        path.addCurve(to: point(x, y + 7), control1: point(x + 8, y), control2: point(x + 7, y + 7))
        path.addCurve(to: point(x, y - 8), control1: point(x - 7, y + 7), control2: point(x - 8, y))
        path.closeSubpath()
    }

    /// A head ring with a neck and the line of the shoulders. No features.
    private static func addBust(_ path: inout Path) {
        addRing(&path, headX, headY, headRadius)
        addLine(&path, [point(50, 60), point(50, 68)])
        path.move(to: point(22, 90))
        path.addQuadCurve(to: point(50, 68), control: point(24, 70))
        path.addQuadCurve(to: point(78, 90), control: point(76, 70))
    }

    private static let headX: CGFloat = 50
    private static let headY: CGFloat = 40
    private static let headRadius: CGFloat = 20

    /// Two legs seen from the front, from the hip down.
    private static func addFrontLegs(_ path: inout Path) {
        addLine(&path, [point(50, 58), point(42, 92)])
        addLine(&path, [point(50, 58), point(58, 92)])
    }

    // MARK: - The figures

    private static func linePath(_ figure: GuideFigure) -> Path {
        var path = Path()
        switch figure {
        case .stand:
            addRing(&path, 50, 14, 8)
            addLine(&path, [point(50, 22), point(50, 58)])
            addLine(&path, [point(50, 30), point(38, 54)])
            addLine(&path, [point(50, 30), point(62, 54)])
            addFrontLegs(&path)
        case .raiseHands:
            addRing(&path, 50, 16, 8)
            addLine(&path, [point(50, 24), point(50, 58)])
            addLine(&path, [point(50, 31), point(36, 34), point(33, 16)])
            addLine(&path, [point(50, 31), point(64, 34), point(67, 16)])
            addFrontLegs(&path)
        case .bow:
            addLine(&path, [point(46, 92), point(36, 92), point(36, 54), point(70, 52)])
            addRing(&path, 79, 53, 7)
            addLine(&path, [point(64, 52), point(42, 72)])
        case .rise:
            addRing(&path, 46, 14, 8)
            addLine(&path, [point(46, 22), point(46, 92), point(56, 92)])
            addLine(&path, [point(46, 30), point(49, 54)])
        case .prostrate:
            addLine(&path, [point(14, 90), point(38, 90), point(34, 62), point(64, 74)])
            addRing(&path, 75, 83, 7)
            addLine(&path, [point(62, 74), point(64, 90)])
        case .sit:
            addRing(&path, 34, 30, 8)
            addLine(&path, [point(34, 38), point(32, 72), point(60, 76), point(26, 88)])
            addLine(&path, [point(34, 45), point(50, 72)])
        case .salam:
            addRing(&path, 50, 44, 16)
            addLine(&path, [point(50, 60), point(50, 68)])
            path.move(to: point(22, 90))
            path.addQuadCurve(to: point(50, 68), control: point(24, 70))
            path.addQuadCurve(to: point(78, 90), control: point(76, 70))
            // A two way arrow over the head: it turns to one side, then the other.
            path.move(to: point(30, 22))
            path.addQuadCurve(to: point(70, 22), control: point(50, 8))
            addLine(&path, [point(62, 15), point(70, 22), point(61, 24)])
            addLine(&path, [point(38, 15), point(30, 22), point(39, 24)])
        case .washHands:
            path.addRoundedRect(in: CGRect(x: 34, y: 42, width: 30, height: 40), cornerSize: CGSize(width: 10, height: 10))
            addLine(&path, [point(39, 42), point(39, 24)])
            addLine(&path, [point(46, 42), point(46, 18)])
            addLine(&path, [point(53, 42), point(53, 18)])
            addLine(&path, [point(60, 42), point(60, 24)])
            addLine(&path, [point(34, 62), point(24, 48)])
            addDrop(&path, 82, 30)
        case .rinseMouth:
            addBust(&path)
            addDrop(&path, 86, 58)
        case .rinseNose:
            addBust(&path)
            addDrop(&path, 86, 40)
        case .washFace:
            addBust(&path)
            addDrop(&path, 86, 22)
        case .wipeHead:
            addBust(&path)
            addDrop(&path, 84, 14)
        case .wipeEars:
            addBust(&path)
            addDrop(&path, 86, 14)
        case .washArms:
            addLine(&path, [point(28, 24), point(38, 66), point(76, 54)])
            addRing(&path, 81, 52, 4.5)
            addDrop(&path, 60, 28)
        case .washFeet:
            // The lower leg and the foot, as one outline.
            path.move(to: point(38, 16))
            path.addLine(to: point(38, 62))
            path.addQuadCurve(to: point(36, 82), control: point(31, 72))
            path.addLine(to: point(80, 82))
            path.addQuadCurve(to: point(50, 62), control: point(76, 66))
            path.addLine(to: point(50, 16))
            addDrop(&path, 76, 42)
        case .intention:
            // An eight point star with a ring at its heart: a plain mark, not a picture.
            FSRosette.addSquare(to: &path, center: point(50, 50), radius: 32, turn: 0)
            FSRosette.addSquare(to: &path, center: point(50, 50), radius: 32, turn: CGFloat.pi / 4)
            addRing(&path, 50, 50, 9)
        }
        return path
    }

    private static func boldPath(_ figure: GuideFigure) -> Path {
        var path = Path()
        switch figure {
        case .rinseMouth:
            addArc(&path, headX, headY, headRadius, from: 30, to: 65)
        case .rinseNose:
            addArc(&path, headX, headY, headRadius, from: -14, to: 14)
        case .washFace:
            addArc(&path, headX, headY, headRadius, from: -75, to: 75)
        case .wipeHead:
            addArc(&path, headX, headY, headRadius, from: 200, to: 340)
        case .wipeEars:
            addArc(&path, headX, headY, headRadius, from: 158, to: 202)
            addArc(&path, headX, headY, headRadius, from: -22, to: 22)
        case .rise:
            // An arrow pointing up beside the figure.
            addLine(&path, [point(74, 58), point(74, 30)])
            addLine(&path, [point(67, 38), point(74, 30), point(81, 38)])
        case .washArms:
            addLine(&path, [point(38, 66), point(76, 54)])
        case .stand, .raiseHands, .bow, .prostrate, .sit, .salam, .washHands, .washFeet, .intention:
            break
        }
        return path
    }

    private static func groundPath(_ figure: GuideFigure) -> Path {
        var path = Path()
        switch figure {
        case .stand, .raiseHands, .bow, .rise, .prostrate, .sit:
            addLine(&path, [point(10, 96), point(90, 96)])
        case .salam, .washHands, .rinseMouth, .rinseNose, .washFace, .washArms, .wipeHead, .wipeEars, .washFeet, .intention:
            break
        }
        return path
    }
}

/// One layer of a figure, scaled to fit the middle of whatever space it is given.
struct GuideFigureShape: Shape {
    let figure: GuideFigure
    let layer: GuideFigureArt.Layer

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        guard side > 0 else { return Path() }
        let scale = side / GuideFigureArt.side
        let transform = CGAffineTransform(
            a: scale,
            b: 0,
            c: 0,
            d: scale,
            tx: rect.midX - side / 2,
            ty: rect.midY - side / 2
        )
        return GuideFigureArt.path(figure, layer: layer).applying(transform)
    }
}

/// A guide figure in the accent colour, with a plain VoiceOver label such as "Figure: bowing".
struct GuideFigureView: View {
    let figure: GuideFigure
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            GuideFigureShape(figure: figure, layer: .ground)
                .stroke(FSColor.hairline, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            GuideFigureShape(figure: figure, layer: .line)
                .stroke(FSColor.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            GuideFigureShape(figure: figure, layer: .bold)
                .stroke(FSColor.accent, style: StrokeStyle(lineWidth: lineWidth * 2.4, lineCap: .round, lineJoin: .round))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: figure.accessibilityLabel))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("guideFigure")
    }
}
