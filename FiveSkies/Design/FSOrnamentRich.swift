import SwiftUI

// More ornament drawn in code: rosettes with 12 and 16 folds, a star and polygon band, a
// scalloped arch edge, a floral strip, a crescent, a lantern and a skyline generator.
// Everything is original line work built from straight lines and simple curves. No image
// assets and nothing copied from an artwork. Each shape is cheap; the heavier ones keep
// their unit path in `FSPathCache` and only scale it to the frame.

/// Keeps the unit path (drawn in a 1 x 1 square) of the heavier ornament, so it is built once.
final class FSPathCache: @unchecked Sendable {
    static let shared = FSPathCache()

    private var paths: [String: Path] = [:]
    private let lock = NSLock()

    /// The path stored under `key`, built on first use.
    func unitPath(_ key: String, build: () -> Path) -> Path {
        lock.lock()
        defer { lock.unlock() }
        if let stored = paths[key] {
            return stored
        }
        let built = build()
        paths[key] = built
        return built
    }

    /// The unit path under `key`, stretched to fill `rect`.
    func path(_ key: String, in rect: CGRect, build: () -> Path) -> Path {
        let unit = unitPath(key, build: build)
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width, y: rect.height)
        return unit.applying(transform)
    }

    /// How many unit paths are stored. For tests.
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return paths.count
    }
}

/// Small geometry helpers shared by the ornament.
enum FSOrnamentGeometry {
    static func point(center: CGPoint, radius: CGFloat, angle: CGFloat) -> CGPoint {
        CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    /// A regular polygon with its corners on a circle of `radius`. The first corner points up.
    static func addPolygon(to path: inout Path, center: CGPoint, radius: CGFloat, sides: Int, turn: CGFloat = 0) {
        guard sides >= 3 else { return }
        for corner in 0..<sides {
            let angle = turn - CGFloat.pi / 2 + CGFloat(corner) * 2 * CGFloat.pi / CGFloat(sides)
            let spot = point(center: center, radius: radius, angle: angle)
            if corner == 0 {
                path.move(to: spot)
            } else {
                path.addLine(to: spot)
            }
        }
        path.closeSubpath()
    }

    /// A star with `points` tips on the `outer` circle and the notches between them on `inner`.
    static func addStar(
        to path: inout Path,
        center: CGPoint,
        outer: CGFloat,
        inner: CGFloat,
        points: Int,
        turn: CGFloat = 0
    ) {
        guard points >= 3 else { return }
        let step = CGFloat.pi / CGFloat(points)
        for index in 0..<(points * 2) {
            let radius = index % 2 == 0 ? outer : inner
            let angle = turn - CGFloat.pi / 2 + CGFloat(index) * step
            let spot = point(center: center, radius: radius, angle: angle)
            if index == 0 {
                path.move(to: spot)
            } else {
                path.addLine(to: spot)
            }
        }
        path.closeSubpath()
    }

    /// The notch radius, as a share of the tip radius, of the star made by joining every
    /// `skip`th corner of a polygon with `points` corners. 0.5 when the pair makes no star.
    static func starInnerRatio(points: Int, skip: Int) -> CGFloat {
        guard points >= 5, skip >= 2, skip * 2 < points else { return 0.5 }
        let n = CGFloat(points)
        let k = CGFloat(skip)
        return cos(CGFloat.pi * k / n) / cos(CGFloat.pi * (k - 1) / n)
    }

    /// The largest whole number of squares that gives a rosette `folds` points. 0 when `folds`
    /// is not a multiple of four.
    static func squareCount(folds: Int) -> Int {
        guard folds >= 8, folds % 4 == 0 else { return 0 }
        return folds / 4
    }
}

/// A rosette with `folds` points: overlapped squares, a star inside them and a small ring.
/// 8, 12 and 16 folds are built from 2, 3 and 4 squares. Meant to be stroked with a thin line.
struct FSFoldRosette: Shape {
    var folds: Int = 16
    /// The middle ring's radius as a share of the rosette's radius. 0 leaves it out.
    var ring: CGFloat = 0.17
    /// Adds a star and a second ring inside the squares.
    var innerStar = true

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        let key = "rosette-\(folds)-\(Int((ring * 100).rounded()))-\(innerStar)"
        return FSPathCache.shared.path(key, in: square) {
            FSFoldRosette.unitPath(folds: self.folds, ring: self.ring, innerStar: self.innerStar)
        }
    }

    static func unitPath(folds: Int, ring: CGFloat, innerStar: Bool) -> Path {
        var path = Path()
        let center = CGPoint(x: 0.5, y: 0.5)
        let radius: CGFloat = 0.5
        let squares = FSOrnamentGeometry.squareCount(folds: folds)
        if squares > 0 {
            let step = 2 * CGFloat.pi / CGFloat(folds)
            for index in 0..<squares {
                FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat(index) * step)
            }
        } else {
            FSOrnamentGeometry.addStar(
                to: &path,
                center: center,
                outer: radius,
                inner: radius * 0.6,
                points: max(3, folds)
            )
        }
        if innerStar {
            let points = max(5, folds)
            let ratio = FSOrnamentGeometry.starInnerRatio(points: points, skip: max(2, points * 3 / 8))
            FSOrnamentGeometry.addStar(
                to: &path,
                center: center,
                outer: radius * 0.5,
                inner: radius * 0.5 * ratio,
                points: points
            )
            let r = radius * 0.56
            path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        if ring > 0 {
            let r = radius * ring
            path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        return path
    }
}

/// The 12 fold rosette: three squares, a 12 point star and a ring.
struct FSRosette12: Shape {
    var ring: CGFloat = 0.17
    var innerStar = true

    func path(in rect: CGRect) -> Path {
        FSFoldRosette(folds: 12, ring: ring, innerStar: innerStar).path(in: rect)
    }
}

/// The 16 fold rosette: four squares, a 16 point star and a ring.
struct FSRosette16: Shape {
    var ring: CGFloat = 0.17
    var innerStar = true

    func path(in rect: CGRect) -> Path {
        FSFoldRosette(folds: 16, ring: ring, innerStar: innerStar).path(in: rect)
    }
}

/// A star and polygon band in the girih manner: a star inside an octagon in each tile, a
/// small diamond between tiles tied to the rules above and below. Meant to be stroked.
struct FSGirihBand: Shape {
    /// Points on each star: 8, 10 or 12 read best.
    var points: Int = 8

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tiles = FSTileLayout.count(width: rect.width, target: rect.height)
        let tile = FSTileLayout.tileWidth(width: rect.width, target: rect.height)
        guard tiles > 0, rect.height > 4 else { return path }
        let height = rect.height
        let starRadius = height * 0.3
        let ratio = FSOrnamentGeometry.starInnerRatio(points: points, skip: max(2, points / 4 + 1))
        let diamond = height * 0.14
        for index in 0..<tiles {
            let center = CGPoint(x: rect.minX + tile * (CGFloat(index) + 0.5), y: rect.midY)
            FSOrnamentGeometry.addStar(
                to: &path,
                center: center,
                outer: starRadius,
                inner: starRadius * ratio,
                points: points
            )
            FSOrnamentGeometry.addPolygon(
                to: &path,
                center: center,
                radius: min(height * 0.44, tile * 0.48),
                sides: 8,
                turn: CGFloat.pi / 8
            )
            if index > 0 {
                let x = rect.minX + tile * CGFloat(index)
                let middle = CGPoint(x: x, y: rect.midY)
                FSOrnamentGeometry.addPolygon(to: &path, center: middle, radius: diamond, sides: 4)
                path.move(to: CGPoint(x: x, y: rect.minY + 1))
                path.addLine(to: CGPoint(x: x, y: rect.midY - diamond))
                path.move(to: CGPoint(x: x, y: rect.midY + diamond))
                path.addLine(to: CGPoint(x: x, y: rect.maxY - 1))
            }
        }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 1))
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 1))
        return path
    }
}

/// A scalloped edge that hangs from the top of its frame, in tiers like a muqarnas cornice.
/// `closed` true gives the filled band with a row of pointed lobes along its foot, to cap a
/// panel. False gives the line work of every tier, each a lobe narrower than the one above.
struct FSScallopEdge: Shape {
    /// The width each lobe aims for; the row fits a whole number of lobes.
    var lobeWidth: CGFloat = 28
    /// One to three rows of lobes.
    var tiers: Int = 2
    var closed = false

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let lobes = FSTileLayout.count(width: rect.width, target: lobeWidth)
        guard lobes > 0, rect.height > 2 else { return path }
        let width = rect.width / CGFloat(lobes)
        let rows = min(3, max(1, tiers))
        if closed {
            let depth = rect.height * 0.6
            let top = rect.maxY - depth
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: top))
            for index in stride(from: lobes - 1, through: 0, by: -1) {
                let left = rect.minX + width * CGFloat(index)
                let tip = CGPoint(x: left + width / 2, y: top + depth)
                path.addQuadCurve(to: tip, control: CGPoint(x: left + width * 0.92, y: top + depth * 0.85))
                path.addQuadCurve(
                    to: CGPoint(x: left, y: top),
                    control: CGPoint(x: left + width * 0.08, y: top + depth * 0.85)
                )
            }
            path.closeSubpath()
            return path
        }
        let rowHeight = rect.height / CGFloat(rows)
        for row in 0..<rows {
            // Each row is one lobe narrower, set in by half a lobe, like stepped cells.
            let count = lobes - row
            guard count > 0 else { break }
            let start = rect.minX + width * CGFloat(row) / 2
            let top = rect.minY + rowHeight * CGFloat(row)
            for index in 0..<count {
                let left = start + width * CGFloat(index)
                let tip = CGPoint(x: left + width / 2, y: top + rowHeight)
                path.move(to: CGPoint(x: left, y: top))
                path.addQuadCurve(to: tip, control: CGPoint(x: left + width * 0.08, y: top + rowHeight * 0.85))
                path.addQuadCurve(
                    to: CGPoint(x: left + width, y: top),
                    control: CGPoint(x: left + width * 0.92, y: top + rowHeight * 0.85)
                )
            }
        }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 0.5))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 0.5))
        return path
    }
}

/// Where the flowers of the floral strip sit. Shared by its line and fill shapes.
enum FSFloralLayout {
    /// Each repeat is this many strip heights wide.
    static let repeatRatio: CGFloat = 1.7

    static func count(in rect: CGRect) -> Int {
        FSTileLayout.count(width: rect.width, target: rect.height * repeatRatio)
    }

    static func repeatWidth(in rect: CGRect) -> CGFloat {
        FSTileLayout.tileWidth(width: rect.width, target: rect.height * repeatRatio)
    }

    /// The foot of the upward flower in repeat `index`.
    static func tulipBase(index: Int, in rect: CGRect) -> CGPoint {
        let width = repeatWidth(in: rect)
        return CGPoint(x: rect.minX + width * (CGFloat(index) + 0.25), y: rect.midY - rect.height * 0.07)
    }

    /// The foot of the downward flower in repeat `index`.
    static func carnationBase(index: Int, in rect: CGRect) -> CGPoint {
        let width = repeatWidth(in: rect)
        return CGPoint(x: rect.minX + width * (CGFloat(index) + 0.75), y: rect.midY + rect.height * 0.07)
    }
}

/// The line work of the floral strip: a winding stem, a three petal flower that points up and
/// a fan flower that points down, in turn. Abstract, built from simple curves. Meant to be stroked.
struct FSFloralStripLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let repeats = FSFloralLayout.count(in: rect)
        let width = FSFloralLayout.repeatWidth(in: rect)
        guard repeats > 0, rect.height > 6 else { return path }
        let height = rect.height
        let sway = height * 0.2
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for index in 0..<repeats {
            let left = rect.minX + width * CGFloat(index)
            path.addQuadCurve(
                to: CGPoint(x: left + width / 2, y: rect.midY),
                control: CGPoint(x: left + width / 4, y: rect.midY - sway)
            )
            path.addQuadCurve(
                to: CGPoint(x: left + width, y: rect.midY),
                control: CGPoint(x: left + width * 0.75, y: rect.midY + sway)
            )
        }
        for index in 0..<repeats {
            // The flower that points up: a middle petal and two that lean out.
            let base = FSFloralLayout.tulipBase(index: index, in: rect)
            let tall = height * 0.36
            let wide = height * 0.12
            path.move(to: base)
            path.addQuadCurve(
                to: CGPoint(x: base.x, y: base.y - tall),
                control: CGPoint(x: base.x - wide, y: base.y - tall * 0.55)
            )
            path.addQuadCurve(to: base, control: CGPoint(x: base.x + wide, y: base.y - tall * 0.55))
            path.move(to: base)
            path.addQuadCurve(
                to: CGPoint(x: base.x - wide * 1.6, y: base.y - tall * 0.82),
                control: CGPoint(x: base.x - wide * 1.9, y: base.y - tall * 0.25)
            )
            path.move(to: base)
            path.addQuadCurve(
                to: CGPoint(x: base.x + wide * 1.6, y: base.y - tall * 0.82),
                control: CGPoint(x: base.x + wide * 1.9, y: base.y - tall * 0.25)
            )
            // The fan flower that points down: five ribs under a toothed edge.
            let foot = FSFloralLayout.carnationBase(index: index, in: rect)
            let reach = height * 0.32
            var tips: [CGPoint] = []
            for rib in -2...2 {
                let angle = CGFloat.pi / 2 + CGFloat(rib) * CGFloat.pi / 8
                let tip = FSOrnamentGeometry.point(center: foot, radius: reach, angle: angle)
                tips.append(tip)
                path.move(to: foot)
                path.addLine(to: tip)
            }
            if let first = tips.first {
                path.move(to: first)
                for next in tips.dropFirst() {
                    let previous = path.currentPoint ?? first
                    let notch = CGPoint(
                        x: (previous.x + next.x) / 2 + (foot.x - (previous.x + next.x) / 2) * 0.22,
                        y: (previous.y + next.y) / 2 + (foot.y - (previous.y + next.y) / 2) * 0.22
                    )
                    path.addLine(to: notch)
                    path.addLine(to: next)
                }
            }
        }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 1))
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 1))
        return path
    }
}

/// The filled parts of the floral strip: the middle petal of each upward flower and the small
/// cup at the foot of each fan flower.
struct FSFloralStripBlooms: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let repeats = FSFloralLayout.count(in: rect)
        guard repeats > 0, rect.height > 6 else { return path }
        let height = rect.height
        for index in 0..<repeats {
            let base = FSFloralLayout.tulipBase(index: index, in: rect)
            let tall = height * 0.3
            let wide = height * 0.07
            path.move(to: base)
            path.addQuadCurve(
                to: CGPoint(x: base.x, y: base.y - tall),
                control: CGPoint(x: base.x - wide, y: base.y - tall * 0.55)
            )
            path.addQuadCurve(to: base, control: CGPoint(x: base.x + wide, y: base.y - tall * 0.55))
            path.closeSubpath()
            let foot = FSFloralLayout.carnationBase(index: index, in: rect)
            let r = height * 0.06
            path.addEllipse(in: CGRect(x: foot.x - r, y: foot.y - r * 0.4, width: r * 2, height: r * 2))
        }
        return path
    }
}

/// The floral strip in the skin's colours: line work in the accent on the panel colour, with
/// bright blooms. `filled` true puts pale lines on an accent band, like the tile strip.
struct FSFloralStrip: View {
    var height: CGFloat = 30
    var filled = false

    @Environment(\.fsSkin) private var skin

    var body: some View {
        ZStack {
            Rectangle().fill(filled ? skin.accent : skin.panel)
            FSFloralStripLines().stroke(filled ? skin.onAccent.opacity(0.9) : skin.accent, lineWidth: 1)
            FSFloralStripBlooms().fill(filled ? skin.accentBright : skin.accentBright.opacity(skin.isDark ? 0.55 : 0.9))
        }
        .frame(height: height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A crescent: a disc with a smaller disc taken out of one side. The open side faces `turn`
/// radians (0 faces right, positive turns towards the bottom). Closed, so it fills or strokes.
struct FSCrescent: Shape {
    /// How far the cut is moved off centre, as a share of the radius. Larger is thicker.
    var thickness: CGFloat = 0.32
    /// The cut's radius as a share of the crescent's radius.
    var cut: CGFloat = 0.86
    var turn: CGFloat = -CGFloat.pi / 5

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        guard radius > 0 else { return path }
        let inner = radius * cut
        let distance = radius * thickness
        // The two circles must cross for there to be a crescent.
        guard distance > abs(radius - inner), distance < radius + inner, distance > 0 else {
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            return path
        }
        let along = (radius * radius - inner * inner + distance * distance) / (2 * distance)
        let across = (max(0, radius * radius - along * along)).squareRoot()
        let outerAngle = atan2(across, along)
        let innerAngle = atan2(across, along - distance)
        let innerCenter = FSOrnamentGeometry.point(center: center, radius: distance, angle: turn)
        let steps = 28
        // Round the back of the outer disc, away from the open side.
        for step in 0...steps {
            let share = CGFloat(step) / CGFloat(steps)
            let angle = outerAngle + (2 * CGFloat.pi - 2 * outerAngle) * share
            let spot = FSOrnamentGeometry.point(center: center, radius: radius, angle: turn + angle)
            if step == 0 {
                path.move(to: spot)
            } else {
                path.addLine(to: spot)
            }
        }
        // Then back along the cut.
        for step in 0...steps {
            let share = CGFloat(step) / CGFloat(steps)
            let angle = (2 * CGFloat.pi - innerAngle) - (2 * CGFloat.pi - 2 * innerAngle) * share
            path.addLine(to: FSOrnamentGeometry.point(center: innerCenter, radius: inner, angle: turn + angle))
        }
        path.closeSubpath()
        return path
    }
}

/// The glass of the hanging lantern: a closed bulb, to fill with a warm glow.
struct FSLanternGlass: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let top = rect.minY + h * 0.3
        let bottom = rect.minY + h * 0.82
        let neck = w * 0.2
        path.move(to: CGPoint(x: rect.midX - neck, y: top))
        path.addCurve(
            to: CGPoint(x: rect.midX - neck, y: bottom),
            control1: CGPoint(x: rect.minX, y: top + (bottom - top) * 0.3),
            control2: CGPoint(x: rect.minX + w * 0.1, y: bottom - (bottom - top) * 0.12)
        )
        path.addLine(to: CGPoint(x: rect.midX + neck, y: bottom))
        path.addCurve(
            to: CGPoint(x: rect.midX + neck, y: top),
            control1: CGPoint(x: rect.maxX - w * 0.1, y: bottom - (bottom - top) * 0.12),
            control2: CGPoint(x: rect.maxX, y: top + (bottom - top) * 0.3)
        )
        path.closeSubpath()
        return path
    }
}

/// A hanging lantern in line work: chain, pointed cap, ribbed glass, foot and a small drop.
/// Meant to be stroked. Draw `FSLanternGlass` under it for the glow.
struct FSLantern: Shape {
    func path(in rect: CGRect) -> Path {
        var path = FSLanternGlass().path(in: rect)
        let w = rect.width
        let h = rect.height
        let top = rect.minY + h * 0.3
        let bottom = rect.minY + h * 0.82
        let neck = w * 0.2
        // Chain and ring.
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.12))
        // Cap.
        path.move(to: CGPoint(x: rect.midX - neck * 1.5, y: top))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.12))
        path.addLine(to: CGPoint(x: rect.midX + neck * 1.5, y: top))
        path.closeSubpath()
        // Ribs on the glass.
        path.move(to: CGPoint(x: rect.midX, y: top))
        path.addLine(to: CGPoint(x: rect.midX, y: bottom))
        path.move(to: CGPoint(x: rect.midX - neck * 0.6, y: top))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX - neck * 0.6, y: bottom),
            control: CGPoint(x: rect.midX - w * 0.34, y: (top + bottom) / 2)
        )
        path.move(to: CGPoint(x: rect.midX + neck * 0.6, y: top))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX + neck * 0.6, y: bottom),
            control: CGPoint(x: rect.midX + w * 0.34, y: (top + bottom) / 2)
        )
        // Foot and drop.
        path.move(to: CGPoint(x: rect.midX - neck * 1.3, y: bottom))
        path.addLine(to: CGPoint(x: rect.midX + neck * 1.3, y: bottom))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.93))
        path.closeSubpath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.93))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

/// The skylines the generator can draw.
enum FSSkylineVariant: String, CaseIterable, Identifiable {
    /// Low houses with a small dome and one minaret.
    case quiet
    /// A large dome in the middle between two tall minarets.
    case grand
    /// Many small domes and minarets, like an old city.
    case city

    var id: String { rawValue }
}

/// A dome and minaret skyline as one filled silhouette, closed along the bottom.
/// Built from a few boxes, pointed domes and minarets placed by a stable hash of `seed`, so the
/// same variant and seed always give the same skyline.
struct FSSkyline: Shape {
    var variant: FSSkylineVariant = .grand
    var seed: Int = 1

    func path(in rect: CGRect) -> Path {
        FSPathCache.shared.path("skyline-\(variant.rawValue)-\(seed)", in: rect) {
            FSSkyline.unitPath(variant: self.variant, seed: self.seed)
        }
    }

    // Every piece is added clockwise, so overlapping pieces fill as one silhouette.

    private static func addBox(to path: inout Path, x: CGFloat, width: CGFloat, height: CGFloat) {
        let top = 1 - height
        path.move(to: CGPoint(x: x, y: top))
        path.addLine(to: CGPoint(x: x + width, y: top))
        path.addLine(to: CGPoint(x: x + width, y: 1))
        path.addLine(to: CGPoint(x: x, y: 1))
        path.closeSubpath()
    }

    /// A box with a pointed dome and a short finial on top.
    private static func addDome(to path: inout Path, x: CGFloat, width: CGFloat, body: CGFloat, dome: CGFloat) {
        addBox(to: &path, x: x, width: width, height: body)
        let top = 1 - body
        let apex = CGPoint(x: x + width / 2, y: top - dome)
        path.move(to: CGPoint(x: x + width * 0.1, y: top))
        path.addCurve(
            to: apex,
            control1: CGPoint(x: x, y: top - dome * 0.55),
            control2: CGPoint(x: x + width * 0.42, y: top - dome * 0.72)
        )
        path.addCurve(
            to: CGPoint(x: x + width * 0.9, y: top),
            control1: CGPoint(x: x + width * 0.58, y: top - dome * 0.72),
            control2: CGPoint(x: x + width, y: top - dome * 0.55)
        )
        path.closeSubpath()
        let finial = width * 0.02
        addBox(to: &path, x: apex.x - finial / 2, width: finial, height: body + dome + dome * 0.22)
    }

    /// A thin tower with a balcony and a pointed cap.
    private static func addMinaret(to path: inout Path, x: CGFloat, width: CGFloat, height: CGFloat) {
        let shaft = height * 0.86
        addBox(to: &path, x: x, width: width, height: shaft)
        // The balcony: a short wider band part of the way up.
        let bandTop = 1 - shaft * 0.74
        let bandBottom = bandTop + 0.022
        path.move(to: CGPoint(x: x - width * 0.35, y: bandTop))
        path.addLine(to: CGPoint(x: x + width * 1.35, y: bandTop))
        path.addLine(to: CGPoint(x: x + width * 1.35, y: bandBottom))
        path.addLine(to: CGPoint(x: x - width * 0.35, y: bandBottom))
        path.closeSubpath()
        let top = 1 - shaft
        path.move(to: CGPoint(x: x - width * 0.1, y: top))
        path.addLine(to: CGPoint(x: x + width / 2, y: 1 - height))
        path.addLine(to: CGPoint(x: x + width * 1.1, y: top))
        path.closeSubpath()
    }

    static func unitPath(variant: FSSkylineVariant, seed: Int) -> Path {
        var path = Path()
        // The ground along the foot.
        addBox(to: &path, x: 0, width: 1, height: 0.07)
        switch variant {
        case .grand:
            addDome(to: &path, x: 0.34, width: 0.32, body: 0.26, dome: 0.34)
            addDome(to: &path, x: 0.25, width: 0.12, body: 0.2, dome: 0.14)
            addDome(to: &path, x: 0.63, width: 0.12, body: 0.2, dome: 0.14)
            addMinaret(to: &path, x: 0.2, width: 0.026, height: 0.92)
            addMinaret(to: &path, x: 0.774, width: 0.026, height: 0.92)
            scatter(into: &path, from: 0, to: 0.18, seed: seed, tall: false)
            scatter(into: &path, from: 0.82, to: 1, seed: seed + 40, tall: false)
        case .quiet:
            scatter(into: &path, from: 0, to: 0.52, seed: seed, tall: false)
            addDome(to: &path, x: 0.56, width: 0.2, body: 0.2, dome: 0.2)
            addMinaret(to: &path, x: 0.79, width: 0.024, height: 0.7)
            scatter(into: &path, from: 0.84, to: 1, seed: seed + 40, tall: false)
        case .city:
            scatter(into: &path, from: 0, to: 1, seed: seed, tall: true)
        }
        return path
    }

    /// Fills the span from `start` to `end` with houses, small domes and, when `tall`, minarets.
    private static func scatter(into path: inout Path, from start: CGFloat, to end: CGFloat, seed: Int, tall: Bool) {
        var x = start
        var index = 0
        while x < end - 0.02, index < 40 {
            let pick = MotionWave.hash(seed * 31 + index, salt: 11)
            let size = CGFloat(MotionWave.hash(seed * 31 + index, salt: 12))
            let width = min(end - x, 0.06 + 0.08 * size)
            if tall, pick > 0.78, width >= 0.06 {
                addMinaret(to: &path, x: x + width * 0.4, width: 0.02, height: 0.55 + 0.35 * size)
                addBox(to: &path, x: x, width: width, height: 0.12 + 0.06 * size)
            } else if pick > 0.5 {
                addDome(to: &path, x: x, width: width, body: 0.13 + 0.1 * size, dome: width * (tall ? 1.3 : 0.9))
            } else {
                addBox(to: &path, x: x, width: width, height: 0.12 + 0.16 * size)
            }
            x += width
            index += 1
        }
    }
}

#if DEBUG
struct FSOrnamentRich_Previews: PreviewProvider {
    static var previews: some View {
        let gold = FSSkin.mihrab.accent
        return ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    FSRosette12().stroke(gold, lineWidth: 1).frame(width: 90, height: 90)
                    FSRosette16().stroke(gold, lineWidth: 1).frame(width: 90, height: 90)
                    FSCrescent().fill(gold).frame(width: 44, height: 44)
                    ZStack {
                        FSLanternGlass().fill(gold.opacity(0.25))
                        FSLantern().stroke(gold, lineWidth: 1)
                    }
                    .frame(width: 40, height: 84)
                }
                FSGirihBand().stroke(gold, lineWidth: 1).frame(height: 28)
                FSGirihBand(points: 12).stroke(gold, lineWidth: 1).frame(height: 36)
                FSScallopEdge(tiers: 3).stroke(gold, lineWidth: 1).frame(height: 36)
                FSScallopEdge(closed: true).fill(gold.opacity(0.3)).frame(height: 24)
                FSFloralStrip(height: 34)
                FSFloralStrip(height: 34, filled: true)
                    .environment(\.fsSkin, .iznik)
                ForEach(FSSkylineVariant.allCases) { variant in
                    FSSkyline(variant: variant).fill(gold.opacity(0.5)).frame(height: 90)
                }
            }
            .padding(20)
        }
        .background(FSSkin.mihrab.ground)
        .environment(\.fsSkin, .mihrab)
    }
}
#endif
