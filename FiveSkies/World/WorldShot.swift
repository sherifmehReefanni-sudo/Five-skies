import Foundation

/// What a screen has to stand on: the whole screen in points, safe areas included.
struct WorldStage: Equatable {
    var width: Double
    var height: Double
    var topInset: Double
    var bottomInset: Double
    var phase: Prayer
    /// The page is white (true) or night ink. Follows the skin, so words and ground always match.
    var isDayGround: Bool

    var ground: WorldGradient { isDayGround ? WorldSky.dayGround : WorldSky.nightGround }
}

/// Where Today puts its five horizons. One prayer is open, the others are closed bands.
struct TodayWorldLayout: Equatable {
    let header: Double
    let closedHeight: Double
    let openHeight: Double
    /// The top of each prayer's band.
    let tops: [Double]
    let footer: Double

    /// `header` is the room above the first prayer (date line), `footer` what the tab bar and player
    /// cover. With large text pass a larger `closedHeight`; the open band keeps at least `minimumOpen`
    /// and the page then scrolls (`contentHeight` is taller than the screen).
    init(stage: WorldStage, open: Int, header: Double, footer: Double, closedHeight: Double, minimumOpen: Double) {
        let fit = stage.height - header - 4 * closedHeight - footer
        self.header = header
        self.footer = footer
        self.closedHeight = closedHeight
        openHeight = max(fit, minimumOpen)
        var tops: [Double] = []
        var y = 0.0
        for index in 0..<5 {
            tops.append(y)
            y += (index == open ? openHeight : closedHeight) + (index == 0 ? header : 0)
        }
        self.tops = tops
        contentHeight = y + footer
    }

    let contentHeight: Double

    /// Where the words of a band start: below the date line in the first one.
    func contentTop(_ index: Int) -> Double { tops[index] + (index == 0 ? header : 0) }
}

/// One framing of the background, and which of its numbers travel with the page when it scrolls.
struct WorldShot: Equatable {
    var numbers = WorldNumbers()
    /// Horizons that scroll with the page.
    var scrollingBands: Set<Int> = []
    var sunScrolls = false
    /// The five prayers as horizons, one open.
    static func today(_ stage: WorldStage, layout: TodayWorldLayout, open: Int) -> WorldShot {
        var shot = WorldShot()
        for (index, prayer) in Prayer.allCases.enumerated() {
            let sky = WorldSky.of(prayer)
            let next = index < 4 ? layout.tops[index + 1] : stage.height + 60
            shot.numbers.setBand(
                index, top: layout.tops[index], height: next - layout.tops[index] + (index == open ? 50 : 60),
                stars: sky.stars, colors: sky.gradient)
            shot.numbers[WorldNumbers.Slot.open + index] = index == open ? 1 : 0
        }
        shot.numbers.setBand(5, top: max(stage.height, layout.contentHeight) + 120, height: 400, stars: 0, colors: WorldSky.nightGround)
        let sky = WorldSky.of(Prayer.allCases[open])
        shot.light(sky, band: open, x: stage.width * sky.sunX, y: layout.contentTop(open) + layout.openHeight * sky.sunY,
                   radius: sky.sunSize * min(layout.openHeight * 1.05, stage.width * 0.98), moon: 1)
        shot.scrollingBands = [0, 1, 2, 3, 4, 5]
        shot.sunScrolls = true
        return shot
    }

    /// The sky of the hour with the sun in the middle and the page rising from `groundTop`.
    /// Quran, the reader, and any other page. `radius` 0 leaves the sun out.
    static func page(_ stage: WorldStage, sunY: Double, radius: Double, groundTop: Double, sunX: Double? = nil) -> WorldShot {
        var shot = WorldShot()
        let hour = Prayer.allCases.firstIndex(of: stage.phase) ?? 0
        for (index, prayer) in Prayer.allCases.enumerated() {
            let sky = WorldSky.of(prayer)
            let top = index < hour ? (index == 0 ? 0 : -320) : index == hour ? (hour == 0 ? 0 : -60) : groundTop + 90
            shot.numbers.setBand(index, top: top, height: index == hour ? groundTop + 90 : 300, stars: sky.stars, colors: sky.gradient)
        }
        // Never stars behind Quran text: they could be read as the dots of letters.
        shot.numbers.setBand(5, top: groundTop, height: 620, stars: 0, colors: stage.ground)
        shot.light(WorldSky.of(stage.phase), band: hour, x: sunX ?? stage.width / 2, y: radius > 0 ? sunY : -400, radius: max(radius, 1), moon: 0.35)
        shot.scrollingBands = [5]
        shot.sunScrolls = true
        return shot
    }

    /// Learn: a tall evening sky to climb through, night at the bottom, one moon near the top.
    /// `groundTop` is where the path starts, in the page; `skyHeight` the height of the climb.
    static func learn(_ stage: WorldStage, groundTop: Double) -> WorldShot {
        var shot = WorldShot()
        shot.numbers.setBand(0, top: 0, height: groundTop + 40, stars: 1.9, colors: WorldGradient(top: 0xFBC398, middle: 0xA04C86, bottom: 0x141845))
        for (index, prayer) in Prayer.allCases.enumerated() where index > 0 {
            shot.numbers.setBand(index, top: groundTop + 40 + 30 * Double(index), height: 200, stars: 0, colors: WorldSky.of(prayer).gradient)
        }
        shot.numbers.setBand(5, top: groundTop, height: 300, stars: 0.3, colors: WorldSky.nightGround)
        shot.numbers[WorldNumbers.Slot.sunX] = Float(stage.width * 0.72)
        shot.numbers[WorldNumbers.Slot.sunY] = 88
        shot.numbers[WorldNumbers.Slot.sunRadius] = 58
        shot.numbers[WorldNumbers.Slot.sunBand] = 0
        shot.numbers.setColor(0xFFE9C2, at: WorldNumbers.Slot.sunColor)
        shot.numbers[WorldNumbers.Slot.cloud] = 0.9
        shot.scrollingBands = [0, 1, 2, 3, 4, 5]
        shot.sunScrolls = true
        return shot
    }

    /// You: a night sky for the wall of tiles, then two coloured shelves that start at `shelves`
    /// (y in the page).
    static func you(_ stage: WorldStage, shelves: (first: Double, second: Double)) -> WorldShot {
        var shot = WorldShot()
        let night = WorldSky.nightGround, isha = WorldSky.of(.isha).gradient, maghrib = WorldSky.of(.maghrib).gradient
        shot.numbers.setBand(0, top: 0, height: 900, stars: 0, colors: night)
        shot.numbers.setBand(1, top: -300, height: 900, stars: 0, colors: night)
        shot.numbers.setBand(2, top: -200, height: 900, stars: 0.62, colors: isha)
        shot.numbers.setBand(3, top: shelves.first, height: 240, stars: 0, colors: WorldGradient(top: maghrib.top, middle: maghrib.middle, bottom: 0xD9482F))
        // Deep enough that the glass of the tab bar over it stays dark, with light symbols.
        shot.numbers.setBand(4, top: shelves.second, height: 420, stars: 0, colors: WorldGradient(top: 0x0A3F86, middle: 0x0B4590, bottom: 0x0A3A7C))
        shot.numbers.setBand(5, top: stage.height * 6, height: 300, stars: 0, colors: night)
        shot.numbers[WorldNumbers.Slot.sunX] = Float(stage.width * 0.8)
        shot.numbers[WorldNumbers.Slot.sunY] = -260
        shot.numbers[WorldNumbers.Slot.sunRadius] = 40
        shot.numbers[WorldNumbers.Slot.sunBand] = 2
        shot.numbers.setColor(0x8E9BFF, at: WorldNumbers.Slot.sunColor)
        shot.numbers[WorldNumbers.Slot.cloud] = 0.55
        shot.scrollingBands = [3, 4]
        return shot
    }

    /// The lantern screen closed over this shot, with an opening for the lesson. `from` is the lamp
    /// that was tapped, `glow` 0 to 1 how far the lesson has come.
    func lantern(hole: WorldHole, from: (x: Double, y: Double), glow: Double) -> WorldShot {
        var shot = self
        shot.numbers[WorldNumbers.Slot.lantern] = 1
        shot.numbers[WorldNumbers.Slot.glow] = Float(0.22 + 0.78 * min(max(glow, 0), 1))
        shot.numbers[WorldNumbers.Slot.irisX] = Float(from.x)
        shot.numbers[WorldNumbers.Slot.irisY] = Float(from.y)
        shot.setHole(hole)
        return shot
    }

    mutating func setHole(_ hole: WorldHole) {
        numbers[WorldNumbers.Slot.hole] = Float(hole.midX)
        numbers[WorldNumbers.Slot.hole + 1] = Float(hole.midY)
        numbers[WorldNumbers.Slot.hole + 2] = Float(hole.halfWidth)
        numbers[WorldNumbers.Slot.hole + 3] = Float(hole.halfHeight)
    }

    private mutating func light(_ sky: WorldSky, band: Int, x: Double, y: Double, radius: Double, moon: Double) {
        numbers[WorldNumbers.Slot.sunX] = Float(x)
        numbers[WorldNumbers.Slot.sunY] = Float(y)
        numbers[WorldNumbers.Slot.sunRadius] = Float(radius)
        numbers[WorldNumbers.Slot.sunBand] = Float(band)
        numbers.setColor(sky.sun, at: WorldNumbers.Slot.sunColor)
        numbers[WorldNumbers.Slot.moon] = sky.isMoon ? Float(moon) : 0
        numbers[WorldNumbers.Slot.cloud] = Float(sky.clouds)
    }

    /// The numbers with the page scrolled by `offset` points.
    func applyingScroll(_ offset: Double, to numbers: WorldNumbers) -> WorldNumbers {
        guard offset != 0 else { return numbers }
        var moved = numbers
        for band in scrollingBands {
            moved[WorldNumbers.bandTop(band)] -= Float(offset)
        }
        if sunScrolls {
            moved[WorldNumbers.Slot.sunY] -= Float(offset)
        }
        return moved
    }
}

/// The opening in the lantern screen, in points.
struct WorldHole: Equatable {
    let midX: Double
    let midY: Double
    let halfWidth: Double
    let halfHeight: Double
}
