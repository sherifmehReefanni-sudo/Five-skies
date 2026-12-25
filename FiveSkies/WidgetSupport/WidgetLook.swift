import Foundation

// What a Home Screen widget shows and where everything stands, in points. No SwiftUI, so the maths
// can be tested anywhere. Compiled into the app and the widget extension.

/// One prayer as a horizon of the picture.
struct WidgetHorizon: Equatable {
    let prayer: Prayer
    let time: Date
    /// When its time ends, or nil where the entry does not hold it (tomorrow's Fajr).
    let end: Date?
}

/// Which prayers the picture shows. One is open: the prayer whose time it is, or the next one while
/// no prayer's time is open (between sunrise and Dhuhr).
struct WidgetScene: Equatable {
    var horizons: [WidgetHorizon]
    var open: Int
    /// False while the open prayer is still to come.
    let isNow: Bool

    /// The five prayers of the day, or, with `coming` set, the open one and that many after it.
    init(entry: PrayerWidgetEntry, coming: Int? = nil) {
        let shown = entry.current ?? entry.next.prayer
        let index = entry.rows.firstIndex { $0.prayer == shown } ?? 0
        let all = entry.rows.map { WidgetHorizon(prayer: $0.prayer, time: $0.time, end: $0.end) }
        isNow = entry.current != nil
        guard let coming, all.indices.contains(index) else {
            horizons = all
            open = index
            return
        }
        var following = Array(all[(index + 1)...])
        // After Isha the next prayer is tomorrow's Fajr, which is not one of the day's five.
        if isNow, following.first?.time != entry.next.time {
            following = [WidgetHorizon(prayer: entry.next.prayer, time: entry.next.time, end: nil)]
        }
        horizons = [all[index]] + following.prefix(coming)
        open = 0
    }
}

/// The lines under or beside the open name.
enum WidgetLine: Equatable {
    /// "Isha in 56m", or "in 56m" while the open prayer is itself the next one.
    case countdown
    /// "until 6:51 PM".
    case until
    /// "Makkah times", while the place is not known.
    case place
}

/// Sizes and places for one widget. Everything follows from the widget's size and the text size, and
/// is worked out for the longest name and time, so nothing moves from one prayer to the next.
struct WidgetLook: Equatable {
    enum Kind: CaseIterable {
        case small
        case medium
        case large
    }

    /// The widest name in El Messiri Bold, against its size.
    static let widestName: Double = 3.7
    /// The widest time ("12:21 PM", semibold), against its size.
    static let widestTime: Double = 4.6
    /// "until 12:21 PM", against its size.
    static let widestEnd: Double = 7.3
    /// "Maghrib in 1:12:33", semibold, against its size.
    static let widestCountdown: Double = 9
    /// Larger text than this has no room in a widget. All words are spoken by VoiceOver.
    static let largestText: Double = 1.6
    /// Small words on a sky with white ink stand above this share of its gradient, where it is dark enough.
    static let darkShare: Double = 0.6

    let kind: Kind
    let width: Double
    let height: Double
    let scene: WidgetScene
    let margin: Double
    /// How far a horizon falls from its middle to the sides of the widget.
    let drop: Double

    /// The highest point of each horizon. The first sky starts at the top of the widget.
    private(set) var tops: [Double] = []
    /// Where the words of each horizon start, and the height kept for them.
    private(set) var wordTops: [Double] = []
    private(set) var wordHeights: [Double] = []

    private(set) var nameSize: Double = 0
    private(set) var timeSize: Double = 0
    private(set) var lineSize: Double = 0
    private(set) var rowNameSize: Double = 0
    private(set) var rowTimeSize: Double = 0
    private(set) var rowLineSize: Double = 0

    /// The lines of the open prayer that fit, best first.
    private(set) var lines: [WidgetLine] = []
    /// The closed horizons also say when their prayer's time ends.
    private(set) var rowsShowEnd = false
    /// The sun or moon of the open sky, or nil where there is no room beside the words.
    private(set) var sun: Sun?

    struct Sun: Equatable {
        let x: Double
        let y: Double
        let radius: Double
    }

    /// A star as a share of the widget's width and of its horizon's height, with its radius in points.
    struct Star: Equatable {
        let x: Double
        let y: Double
        let radius: Double
    }

    var nameHeight: Double { nameSize * 1.05 }
    var timeHeight: Double { timeSize * 1.2 }
    var lineHeight: Double { lineSize * 1.25 }
    /// The progress bar of the large widget with the air above it.
    var barHeight: Double { kind == .large ? 6 + Self.barGap : 0 }
    static let barGap: Double = 8
    /// The width words can use.
    var room: Double { width - 2 * margin }
    /// How far a horizon has fallen where the words start.
    var fall: Double { drop * pow(1 - 2 * margin / width, 2) }
    /// Air between a horizon and the words under it.
    var air: Double { kind == .small ? 6 : kind == .medium ? 2.5 : 3 }

    init(entry: PrayerWidgetEntry, kind: Kind, width: Double, height: Double, textFactor: Double) {
        // The small widget grows only as far as it still has room to say that the times are Makkah's.
        let most = kind == .small && entry.isFallback ? 1.12 : Self.largestText
        let factor = min(max(textFactor, 0.85), most)
        self.init(entry: entry, kind: kind, width: width, height: height, factor: factor, coming: kind == .small ? 1 : nil)
        // Large text: where the five no longer grow with it, fewer prayers do. Past ones go first.
        if kind != .small, factor > 1.1, rowNameSize < 0.85 * factor * Self.rowName(kind) {
            self.init(entry: entry, kind: kind, width: width, height: height, factor: factor, coming: kind == .medium ? 2 : 3)
        }
    }

    private init(entry: PrayerWidgetEntry, kind: Kind, width: Double, height: Double, factor: Double, coming: Int?) {
        self.kind = kind
        self.width = width
        self.height = height
        scene = WidgetScene(entry: entry, coming: coming)
        margin = kind == .small ? 14 : kind == .medium ? 16 : 20
        drop = width * (kind == .small ? 0.056 : kind == .medium ? 0.02 : 0.04)
        setSizes(factor: factor)
        placeHorizons()
        setLines(isFallback: entry.isFallback)
        placeSun()
    }

    // MARK: - Sizes

    private var topPadding: Double { kind == .small ? 10 : kind == .medium ? 6 : 12 }
    private var bottomPadding: Double { kind == .small ? 12 : kind == .medium ? 6 : 10 }
    private var closedCount: Double { Double(scene.horizons.count - 1) }
    /// The height left for words: without the padding and what the horizons take between them.
    private var wordRoom: Double { height - topPadding - bottomPadding - closedCount * (fall + air) }

    /// The name in a closed horizon at the usual text size.
    private static func rowName(_ kind: Kind) -> Double { kind == .small ? 17 : kind == .medium ? 15 : 20 }

    private mutating func setSizes(factor: Double) {
        let base: (name: Double, time: Double, line: Double, rowName: Double, rowTime: Double, rowLine: Double)
        switch kind {
        case .small: base = (42, 18, 12, Self.rowName(kind), 14, 12)
        case .medium: base = (32, 15, 12, Self.rowName(kind), 13, 11)
        case .large: base = (46, 22, 15, Self.rowName(kind), 16, 13)
        }
        timeSize = min(base.time * factor, room * (kind == .small ? 1 : 0.5) / Self.widestTime)
        lineSize = min(base.line * factor, room * (kind == .small ? 1 : 0.42) / (kind == .medium ? Self.widestCountdown : Self.widestEnd))

        // The closed horizons give way before the open one gets too low for its words.
        let smallestName: Double = kind == .large ? 38 : 24
        let least = smallestName * 1.05 + timeHeight + barHeight + (kind == .large ? lineHeight : 0)
        switch kind {
        case .small:
            // One line for both, so the room larger text brings goes to the time.
            rowNameSize = min(base.rowName, room * 0.45 / Self.widestName)
            rowTimeSize = min(base.rowTime * factor, (room - 6 - Self.widestName * rowNameSize) / Self.widestTime)
            rowLineSize = min(lineSize, rowTimeSize * 1.1)
        case .medium, .large:
            let closed = closedCount > 0 ? (wordRoom - least) / closedCount : 0
            let share = height * (kind == .medium ? 0.105 : 0.075)
            closedHeight = min(max(base.rowName * factor * 1.12, share), closed)
            rowNameSize = min(base.rowName * factor, closedHeight / 1.12)
            let grown = rowNameSize / base.rowName
            rowTimeSize = base.rowTime * grown
            rowLineSize = base.rowLine * grown
            let words = Self.widestName * rowNameSize + Self.widestTime * rowTimeSize + Self.widestEnd * rowLineSize
            rowsShowEnd = words + 20 <= room
        }
        if kind == .small {
            closedHeight = rowNameSize * 1.15 + (scene.isNow ? rowLineSize * 1.25 : 0)
        }
        let rest = timeHeight + barHeight + (kind == .large ? lineHeight : 0)
        let widest = kind == .small ? room : room * 0.62
        nameSize = max(smallestName * 0.9, min(
            base.name * min(factor, 1.25), widest / Self.widestName, (openHeight - rest) / 1.05))
    }

    private var closedHeight: Double = 0
    private var openHeight: Double { wordRoom - closedCount * closedHeight }

    // MARK: - Places

    private mutating func placeHorizons() {
        var y = topPadding
        for index in scene.horizons.indices {
            tops.append(index == 0 ? 0 : y - fall - air)
            wordTops.append(y)
            let words = index == scene.open ? openHeight : closedHeight
            wordHeights.append(words)
            y += words + fall + air
        }
    }

    private mutating func setLines(isFallback: Bool) {
        let wanted: [WidgetLine]
        switch kind {
        case .small:
            // While a prayer's time is open the countdown stands with the next one below.
            wanted = (scene.isNow ? [] : [.countdown]) + (isFallback ? [.place] : [])
            let free = openHeight - nameHeight - timeHeight
            lines = Array(wanted.prefix(max(0, Int(free / lineHeight))))
        case .medium:
            wanted = [.countdown] + (isFallback ? [.place] : []) + [.until]
            lines = Array(wanted.prefix(max(1, Int(openHeight / lineHeight))))
        case .large:
            lines = [.countdown, .until] + (isFallback ? [.place] : [])
        }
    }

    /// Where the words of the open prayer end.
    var openWordsEnd: Double {
        let top = wordTops[scene.open]
        switch kind {
        case .small: return top + nameHeight + timeHeight + Double(lines.count) * lineHeight
        case .medium: return top + max(nameHeight + timeHeight, Double(lines.count) * lineHeight)
        case .large: return top + nameHeight + timeHeight + lineHeight + barHeight
        }
    }

    /// Where the open sky ends: at the next horizon, or at the foot of the widget.
    var openEnd: Double { scene.open + 1 < tops.count ? tops[scene.open + 1] : height }

    /// The height of a horizon's gradient. Only its upper, darker part shows, with the words on it.
    func gradientHeight(_ index: Int) -> Double {
        let end = index + 1 < tops.count ? tops[index + 1] : height
        guard index == scene.open else { return (end - tops[index]) * 1.85 }
        return max((end - tops[index]) * 1.15, (openWordsEnd - tops[index]) / Self.darkShare)
    }

    private mutating func placeSun() {
        let sky = WorldSky.of(scene.horizons[scene.open].prayer)
        let isRising = sky.sunY > 0.9
        let nameEnd = wordTops[scene.open] + nameHeight
        var radius = sky.sunSize * max(min(openHeight * 1.05, width * 0.98), 110)
        let x: Double
        let y: Double
        switch kind {
        case .small:
            // Under the name and beside the time.
            let left = margin + Self.widestTime * timeSize + 4
            let free = openEnd - nameEnd
            radius = min(radius, (width - left - 4) / 2, isRising ? free - 2 : free / 2 - 2)
            x = width - 4 - max(radius, min(margin + 2, (width - left - 4) / 2))
            y = isRising ? openEnd : nameEnd + free / 2
        case .medium:
            // Between the name and the lines on the right.
            let left = margin + max(Self.widestName * nameSize, Self.widestTime * timeSize)
            let right = width - margin - Self.widestCountdown * lineSize
            let top = tops[scene.open]
            radius = min(radius, (right - left) / 2 - 4, isRising ? openEnd - top - 4 : (openEnd - top) / 2 - 4)
            x = (left + right) / 2
            y = isRising ? openEnd : (top + openEnd) / 2
        case .large:
            // Under the words, partly behind the next horizon where there is no room.
            radius = min(radius, (openEnd - openWordsEnd - 6) / 0.65)
            let low = max(tops[scene.open] + (openEnd - tops[scene.open]) * sky.sunY, openWordsEnd + 6 + radius)
            x = width * sky.sunX
            y = min(low, openEnd + 0.35 * radius)
        }
        sun = radius >= 8 ? Sun(x: x, y: y, radius: radius) : nil
    }

    // MARK: - Stars

    private static let night: [Star] = [
        Star(x: 0.62, y: 0.10, radius: 1.0), Star(x: 0.78, y: 0.22, radius: 0.8), Star(x: 0.92, y: 0.12, radius: 0.9),
        Star(x: 0.70, y: 0.46, radius: 0.7), Star(x: 0.88, y: 0.55, radius: 0.9), Star(x: 0.52, y: 0.30, radius: 0.7),
        Star(x: 0.96, y: 0.38, radius: 0.7), Star(x: 0.44, y: 0.68, radius: 0.6), Star(x: 0.57, y: 0.80, radius: 0.8),
        Star(x: 0.74, y: 0.90, radius: 0.6), Star(x: 0.94, y: 0.80, radius: 0.8), Star(x: 0.30, y: 0.90, radius: 0.6),
        Star(x: 0.60, y: 0.55, radius: 0.7), Star(x: 0.12, y: 0.78, radius: 0.7)
    ]

    /// The stars of a horizon, in points. Never on its words: a star can look like a dot or a colon.
    func stars(_ index: Int) -> [Star] {
        let top = tops[index] + (index == 0 ? 0 : drop)
        let end = index + 1 < tops.count ? tops[index + 1] : height
        guard end > top else { return [] }
        return Self.night
            .map { Star(x: $0.x * width, y: top + $0.y * (end - top), radius: $0.radius) }
            .filter { star in !wordAreas(index).contains { $0.holds(star) } }
    }

    /// A part of the widget kept for words.
    struct Area: Equatable {
        let left: Double
        let right: Double
        let top: Double
        let bottom: Double

        func holds(_ star: Star) -> Bool {
            star.x > left - 4 && star.x < right + 4 && star.y > top - 3 && star.y < bottom + 3
        }
    }

    /// Where the words of a horizon can be, for the longest ones.
    func wordAreas(_ index: Int) -> [Area] {
        let top = wordTops[index], bottom = top + wordHeights[index]
        if index != scene.open {
            guard kind != .small else { return [Area(left: margin, right: width - margin, top: top, bottom: bottom)] }
            let times = margin + rowNameWidth + Self.widestTime * rowTimeSize
            let first = Area(left: margin, right: times, top: top, bottom: bottom)
            guard rowsShowEnd else { return [first] }
            return [first, Area(left: width - margin - Self.widestEnd * rowLineSize, right: width, top: top, bottom: bottom)]
        }
        let nameEnd = top + nameHeight
        let name = Area(left: margin, right: margin + Self.widestName * nameSize, top: top, bottom: nameEnd)
        switch kind {
        case .small:
            return [name, Area(left: margin, right: margin + Self.widestTime * timeSize, top: nameEnd, bottom: openWordsEnd)]
        case .medium:
            return [
                Area(left: margin, right: max(name.right, margin + Self.widestTime * timeSize), top: top, bottom: bottom),
                Area(left: width - margin - Self.widestCountdown * lineSize, right: width, top: top, bottom: bottom)
            ]
        case .large:
            return [name, Area(left: margin, right: width - margin, top: nameEnd, bottom: openWordsEnd)]
        }
    }

    /// The names of the closed horizons share one column, so their times stand under each other.
    var rowNameWidth: Double { Self.widestName * rowNameSize + 8 }
}
