import Foundation

/// One prayer's sky over the whole screen, with the next sky of the day standing at the foot, where the
/// buttons are. The welcome goes through the day with it, and the adhan player stands in one of them.
/// All in points from the top of the screen. No SwiftUI, so the maths can be tested anywhere.
struct StandingSky: Equatable {
    /// How large the sun or moon is, and where it stands.
    enum Sun: Equatable {
        /// Where Today has it, a little larger.
        case aside
        /// In the middle, large: the adhan player.
        case middle
    }

    let prayer: Prayer
    /// Where the words on the open sky end.
    var wordsBottom: Double
    /// Where the next sky begins.
    var footTop: Double
    var sun: Sun = .aside
    /// False puts the sun under the horizon, so it can rise.
    var isUp = true

    /// The room between the words and the sun.
    static let gap: Double = 24
    /// From the crest at the foot to the buttons. The horizon falls towards the sides.
    static let crest: Double = 30
    /// An open sky begins this far above the screen, so its own crest is out of sight.
    static let above: Double = -60

    private var index: Int { Prayer.allCases.firstIndex(of: prayer) ?? 0 }

    /// The sky that comes next in the day. After Isha it is dawn again.
    static func next(after prayer: Prayer) -> Prayer {
        let all = Prayer.allCases
        let index = all.firstIndex(of: prayer) ?? 0
        return all[(index + 1) % all.count]
    }

    /// The clock is always light here. On a sky with dark words the sky before it stays behind the clock.
    static func keepsClockStrip(_ prayer: Prayer) -> Bool { WorldSky.of(prayer).ink != 0xFFFFFF }

    /// Where the open sky begins at rest. The words ride on it.
    static func top(of prayer: Prayer, topInset: Double) -> Double {
        if prayer == .fajr { return 0 }
        return keepsClockStrip(prayer) ? topInset + 2 : above
    }

    /// The colour of a sky at a share of its height, 0 at the top.
    static func color(of gradient: WorldGradient, at share: Double) -> UInt32 {
        let place = min(max(share, 0), 1)
        return place < 0.5
            ? FSContrast.blend(gradient.middle, over: gradient.top, opacity: place * 2)
            : FSContrast.blend(gradient.bottom, over: gradient.middle, opacity: place * 2 - 1)
    }

    /// How far down a sky, as a share of its height, its words can be read (5 to 1, a little more than text needs).
    static func readableShare(_ sky: WorldSky) -> Double {
        var share = 0.0
        while share < 1, FSContrast.ratio(sky.ink, color(of: sky.gradient, at: share + 0.02)) >= 5 {
            share += 0.02
        }
        return min(share, 1)
    }

    /// Where the sun or moon stands. It keeps clear of the words. Where there is no room for all of it, it
    /// stands behind the next horizon, and lower the less room there is.
    func light(on stage: WorldStage) -> (x: Double, y: Double, radius: Double) {
        let place: (x: Double, size: Double, isRising: Bool)
        switch prayer {
        case .fajr: place = (0.74, 0.20, true)
        case .dhuhr: place = (0.72, 0.17, false)
        case .asr: place = (0.72, 0.17, false)
        case .maghrib: place = (0.5, 0.29, true)
        case .isha: place = (0.74, 0.15, false)
        }
        let x = stage.width * (sun == .middle ? 0.5 : place.x)
        var radius = stage.width * (sun == .middle ? max(0.26, place.size) : place.size)
        guard isUp else { return (x, footTop + 2 * radius, radius) }
        let room = (footTop - wordsBottom - 2 * Self.gap) / 2
        if !place.isRising, room >= 0.6 * radius {
            radius = min(radius, room)
            return (x, (wordsBottom + footTop) / 2, radius)
        }
        return (x, max(footTop + 0.1 * radius, wordsBottom + Self.gap + radius), radius)
    }

    func shot(on stage: WorldStage) -> WorldShot {
        var shot = WorldShot()
        let foot = max(stage.height - footTop, 1)
        for (band, prayer) in Prayer.allCases.enumerated() {
            let sky = WorldSky.of(prayer)
            let top: Double, height: Double
            if band < index {
                // Gone by. The first one always fills the top of the picture.
                top = band == 0 ? 0 : band == index - 1 && Self.keepsClockStrip(self.prayer) ? Self.above : -320
                height = 600
            } else if band == index {
                top = Self.top(of: prayer, topInset: stage.topInset)
                // The bright foot of a sky starts below the words.
                height = max(footTop + 50 - top, (wordsBottom - top) / Self.readableShare(sky))
            } else if band == index + 1 {
                top = footTop
                // Only its upper, deeper part shows.
                height = 2.4 * foot
            } else {
                top = stage.height + 90 * Double(band - index - 1)
                height = 2.4 * foot
            }
            shot.numbers.setBand(band, top: top, height: height, stars: sky.stars, colors: sky.gradient)
        }
        if index == Prayer.allCases.count - 1 {
            // After the night a new dawn.
            shot.numbers.setBand(5, top: footTop, height: 1.2 * foot, stars: 0, colors: WorldSky.of(.fajr).gradient)
        } else {
            shot.numbers.setBand(5, top: stage.height + 400, height: 300, stars: 0, colors: WorldSky.nightGround)
        }
        let sky = WorldSky.of(prayer), light = light(on: stage)
        shot.numbers[WorldNumbers.Slot.sunX] = Float(light.x)
        shot.numbers[WorldNumbers.Slot.sunY] = Float(light.y)
        shot.numbers[WorldNumbers.Slot.sunRadius] = Float(light.radius)
        shot.numbers[WorldNumbers.Slot.sunBand] = Float(index)
        shot.numbers.setColor(sky.sun, at: WorldNumbers.Slot.sunColor)
        shot.numbers[WorldNumbers.Slot.moon] = sky.isMoon ? 1 : 0
        shot.numbers[WorldNumbers.Slot.cloud] = Float(sky.clouds)
        return shot
    }
}
