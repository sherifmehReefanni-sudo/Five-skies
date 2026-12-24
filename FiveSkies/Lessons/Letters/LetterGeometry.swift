import Foundation

// The shape that ba, ta and tha share, as numbers. Everything here is in letter units: x runs to
// the right, y runs down, and the shape sits on y = 0. No text and no font is used to draw it.

/// The edge of the shared shape. Traced from the dotless form in Amiri Quran, the typeface the app
/// bundles (SIL Open Font License, see Resources/Quran/AmiriQuran-OFL.txt), so it is a true letter form.
enum LetterOutline {
    static let start = CGPoint(x: 821, y: -372)
    /// Curves in order: control x, control y, end x, end y.
    static let curves: [[CGFloat]] = [
        [835, -356, 844.5, -333], [854, -310, 859, -281], [869, -224, 857, -169], [845, -115, 817, -99],
        [737, -53, 637, -26], [537, 1, 417, 7], [177, 19, 95, -83], [42, -149, 79, -236],
        [87, -254, 100.5, -273.5], [114, -293, 133, -314], [139, -321, 146, -319], [151, -318, 153, -311],
        [155, -305, 150, -300], [132, -280, 121, -257], [111, -235, 116, -216], [151, -86, 406, -91],
        [534, -93, 638.5, -117.5], [743, -142, 825, -189], [822, -228, 777, -285], [775, -288, 779, -309],
        [780, -311, 780, -312], [785, -336, 802, -372], [808, -386, 821, -372]
    ]
    static let left: CGFloat = 64
    static let right: CGFloat = 864
    /// The highest dot of tha and the lowest point of the dot of ba, so nothing is cut off.
    static let top: CGFloat = -608
    static let bottom: CGFloat = 268
    /// A tap above this line is above the letter, a tap below it is under the letter.
    static let base: CGFloat = -45
}

/// The line a pen follows through the shape, from its right end to its left end. Light is poured along it.
enum LetterSpine {
    static let points: [CGPoint] = [
        CGPoint(x: 806, y: -420), CGPoint(x: 818, y: -345), CGPoint(x: 842, y: -265), CGPoint(x: 846, y: -190),
        CGPoint(x: 818, y: -142), CGPoint(x: 735, y: -103), CGPoint(x: 640, y: -72), CGPoint(x: 530, y: -49),
        CGPoint(x: 410, y: -41), CGPoint(x: 300, y: -46), CGPoint(x: 200, y: -68), CGPoint(x: 130, y: -112),
        CGPoint(x: 92, y: -170), CGPoint(x: 95, y: -230), CGPoint(x: 120, y: -280), CGPoint(x: 158, y: -330),
        CGPoint(x: 170, y: -350)
    ]
    /// Wide enough to cover the shape everywhere when it is drawn along the line.
    static let width: CGFloat = 150

    /// How far along the line each point is.
    private static let distances: [CGFloat] = {
        var result: [CGFloat] = [0]
        for index in 1..<points.count {
            result.append(result[index - 1] + gap(points[index - 1], points[index]))
        }
        return result
    }()

    static var length: CGFloat { distances[distances.count - 1] }

    /// The place at `fraction` of the line, 0 at the right end and 1 at the left.
    static func point(at fraction: CGFloat) -> CGPoint {
        let target = min(max(fraction, 0), 1) * length
        for index in 1..<points.count where distances[index] >= target {
            let part = (target - distances[index - 1]) / (distances[index] - distances[index - 1])
            return mix(points[index - 1], points[index], part)
        }
        return points[points.count - 1]
    }

    /// The nearest place on the first part of the line, up to `limit`, and how far away it is.
    static func nearest(to point: CGPoint, upTo limit: CGFloat) -> (fraction: CGFloat, distance: CGFloat) {
        let end = min(max(limit, 0), 1) * length
        var best = (fraction: CGFloat(0), distance: gap(point, points[0]))
        for index in 1..<points.count where distances[index - 1] < end {
            let from = points[index - 1], to = points[index]
            let long = distances[index] - distances[index - 1]
            let along = ((point.x - from.x) * (to.x - from.x) + (point.y - from.y) * (to.y - from.y)) / (long * long)
            let part = min(max(along, 0), min(1, (end - distances[index - 1]) / long))
            let away = gap(point, mix(from, to, part))
            if away < best.distance {
                best = (fraction: (distances[index - 1] + part * long) / length, distance: away)
            }
        }
        return best
    }

    static func gap(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let x = a.x - b.x, y = a.y - b.y
        return (x * x + y * y).squareRoot()
    }

    static func mix(_ a: CGPoint, _ b: CGPoint, _ part: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part)
    }
}

/// The three letters of the lesson, told apart only by their dots. Names in Latin letters.
enum LessonLetter: Int, CaseIterable, Identifiable {
    case ba, ta, tha

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .ba: return "Ba"
        case .ta: return "Ta"
        case .tha: return "Tha"
        }
    }

    /// One dot under ba, two over ta, three over tha.
    var isBelow: Bool { self == .ba }
    var dotCount: Int { dots.count }

    /// The middle of each dot, in the order they are placed.
    var dots: [CGPoint] {
        switch self {
        case .ba: return [CGPoint(x: 488, y: 199)]
        case .ta: return [CGPoint(x: 522, y: -443), CGPoint(x: 392, y: -415)]
        case .tha: return [CGPoint(x: 522, y: -443), CGPoint(x: 392, y: -415), CGPoint(x: 448, y: -548)]
        }
    }

    /// Where the ring sits that shows which side to tap.
    var target: CGPoint {
        let sum = dots.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(dots.count), y: sum.y / CGFloat(dots.count))
    }

    /// "One dot below", "Two dots above", "Three dots above".
    var dotsInWords: String {
        switch self {
        case .ba: return "One dot below"
        case .ta: return "Two dots above"
        case .tha: return "Three dots above"
        }
    }
}

/// A dot as a pen leaves it: a small leaning diamond, as offsets from its middle.
enum LetterDot {
    static let corners: [CGPoint] = [
        CGPoint(x: -11, y: -57), CGPoint(x: 57, y: -15), CGPoint(x: 11, y: 57), CGPoint(x: -57, y: 15)
    ]
    static let reach: CGFloat = 57
}

/// Places letter units on a view of a given size, with the letter and its dots in the middle.
struct LetterMap: Equatable {
    let scale: CGFloat
    let origin: CGPoint

    init(size: CGSize, inset: CGFloat = 28) {
        let wide = LetterOutline.right - LetterOutline.left
        let tall = LetterOutline.bottom - LetterOutline.top
        let across = (size.width - 2 * inset) / wide
        let down = size.height / (tall + 24)
        scale = max(min(across, down), 0.01)
        origin = CGPoint(
            x: size.width / 2 - scale * (LetterOutline.left + wide / 2),
            y: size.height / 2 - scale * (LetterOutline.top + tall / 2)
        )
    }

    func place(_ unit: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + unit.x * scale, y: origin.y + unit.y * scale)
    }

    func unit(_ place: CGPoint) -> CGPoint {
        CGPoint(x: (place.x - origin.x) / scale, y: (place.y - origin.y) / scale)
    }
}
