import SwiftUI

// Ornament drawn in code. No image assets. Every shape is a handful of lines or curves,
// so it is cheap to draw and scales to any size.

/// A pointed arch (mihrab): straight sides, then two curves meeting at a point at the top centre.
/// Closed along the bottom, so it can clip, fill or be stroked.
struct FSPointedArch: Shape {
    /// The height of the curved top as a share of the width.
    var rise: CGFloat = 0.54

    func path(in rect: CGRect) -> Path {
        let shoulder = min(rect.width * rise, rect.height * 0.6)
        let y = rect.minY + shoulder
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: y))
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
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// An eight point star made of two overlapped squares, with a small ring in the middle.
/// Meant to be stroked with a thin line.
struct FSRosette: Shape {
    /// The ring's radius as a share of the star's radius. 0 leaves the ring out.
    var ring: CGFloat = 0.28

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        FSRosette.addSquare(to: &path, center: center, radius: radius, turn: 0)
        FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat.pi / 4)
        if ring > 0 {
            let r = radius * ring
            path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        return path
    }

    /// A square whose corners sit on a circle of `radius`, turned by `turn` radians.
    static func addSquare(to path: inout Path, center: CGPoint, radius: CGFloat, turn: CGFloat) {
        for corner in 0..<4 {
            let angle = turn + CGFloat.pi / 4 + CGFloat(corner) * CGFloat.pi / 2
            let point = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            if corner == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
    }
}

/// How many whole tiles fit a strip, and how wide each one is drawn so they fill it exactly.
enum FSTileLayout {
    static func count(width: CGFloat, target: CGFloat) -> Int {
        guard width > 0, target > 0 else { return 0 }
        return max(1, Int((width / target).rounded()))
    }

    static func tileWidth(width: CGFloat, target: CGFloat) -> CGFloat {
        let tiles = count(width: width, target: target)
        return tiles > 0 ? width / CGFloat(tiles) : 0
    }
}

/// The line work of a repeating Iznik tile strip: a star in each tile, a small cross between
/// tiles, and a rule along the top and bottom. Meant to be stroked.
struct FSTileStripLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tile = FSTileLayout.tileWidth(width: rect.width, target: rect.height)
        let tiles = FSTileLayout.count(width: rect.width, target: rect.height)
        guard tiles > 0 else { return path }
        let radius = rect.height * 0.34
        let arm = rect.height * 0.13
        for index in 0..<tiles {
            let center = CGPoint(x: rect.minX + tile * (CGFloat(index) + 0.5), y: rect.midY)
            FSRosette.addSquare(to: &path, center: center, radius: radius, turn: 0)
            FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat.pi / 4)
            if index > 0 {
                let x = rect.minX + tile * CGFloat(index)
                path.move(to: CGPoint(x: x, y: rect.midY - arm))
                path.addLine(to: CGPoint(x: x, y: rect.midY + arm))
                path.move(to: CGPoint(x: x - arm, y: rect.midY))
                path.addLine(to: CGPoint(x: x + arm, y: rect.midY))
            }
        }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 1))
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 1))
        return path
    }
}

/// The small diamond in the middle of each tile of the strip. Meant to be filled.
struct FSTileStripDots: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tile = FSTileLayout.tileWidth(width: rect.width, target: rect.height)
        let tiles = FSTileLayout.count(width: rect.width, target: rect.height)
        guard tiles > 0 else { return path }
        let radius = rect.height * 0.11
        for index in 0..<tiles {
            let center = CGPoint(x: rect.minX + tile * (CGFloat(index) + 0.5), y: rect.midY)
            FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat.pi / 4)
        }
        return path
    }
}

/// The Iznik tile strip: an accent band with pale line work and a bright dot in each tile.
struct FSTileStrip: View {
    var height: CGFloat = 26

    @Environment(\.fsSkin) private var skin

    var body: some View {
        ZStack {
            Rectangle().fill(skin.accent)
            FSTileStripLines().stroke(skin.onAccent.opacity(0.9), lineWidth: 1)
            FSTileStripDots().fill(skin.accentBright)
        }
        .frame(height: height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A row of pointed arches. `closed` true gives the area under the arches, to fill with the
/// ground colour so whatever is above seems to end in arches. False gives only the arch line.
struct FSArchRow: Shape {
    /// The width each arch aims for; the row fits a whole number of arches.
    var archWidth: CGFloat = 78
    var closed = true

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tiles = FSTileLayout.count(width: rect.width, target: archWidth)
        guard tiles > 0 else { return path }
        let width = rect.width / CGFloat(tiles)
        let height = rect.height
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for index in 0..<tiles {
            let left = rect.minX + width * CGFloat(index)
            let tip = CGPoint(x: left + width / 2, y: rect.minY + height * 0.04)
            path.addCurve(
                to: tip,
                control1: CGPoint(x: left, y: rect.minY + height * 0.42),
                control2: CGPoint(x: left + width * 0.44, y: rect.minY + height * 0.34)
            )
            path.addCurve(
                to: CGPoint(x: left + width, y: rect.maxY),
                control1: CGPoint(x: left + width * 0.56, y: rect.minY + height * 0.34),
                control2: CGPoint(x: left + width, y: rect.minY + height * 0.42)
            )
        }
        if closed {
            path.closeSubpath()
        }
        return path
    }
}

/// A thin double line frame: an outer rectangle and a second one a few points inside it.
/// Meant to be stroked.
struct FSDoubleFrame: Shape {
    var gap: CGFloat = 4
    var cornerRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let outer = rect.insetBy(dx: 0.5, dy: 0.5)
        let inner = rect.insetBy(dx: 0.5 + gap, dy: 0.5 + gap)
        path.addRoundedRect(in: outer, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        if inner.width > 0, inner.height > 0 {
            let innerRadius = max(0, cornerRadius - gap)
            path.addRoundedRect(in: inner, cornerSize: CGSize(width: innerRadius, height: innerRadius))
        }
        return path
    }
}

/// A faint field of eight point stars for the Mihrab ground. One Canvas pass, no state.
struct FSStarPattern: View {
    var color: Color
    var spacing: CGFloat = 56

    var body: some View {
        Canvas { context, size in
            guard spacing > 8 else { return }
            var path = Path()
            let radius = spacing * 0.35
            var y = spacing / 2
            while y < size.height + spacing {
                var x = spacing / 2
                while x < size.width + spacing {
                    let center = CGPoint(x: x, y: y)
                    FSRosette.addSquare(to: &path, center: center, radius: radius, turn: 0)
                    FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat.pi / 4)
                    x += spacing
                }
                y += spacing
            }
            context.stroke(path, with: .color(color), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
