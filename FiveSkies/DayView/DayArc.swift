import Foundation

// The picture of one day: the path of the sun with every time at its true place from left to right.
// Values only, no SwiftUI, so it can be tested anywhere.

/// Sizes in points, counted from the foot of the date lines. The sun in the shader and the path in
/// SwiftUI are both placed with these, so they always meet.
enum DayLayout {
    /// From the foot of the date lines to the horizon in the middle of the screen.
    static let skyHeight: Double = 196
    /// Below the horizon: Fajr and Isha, when the sun is under it, and their names.
    static let footHeight: Double = 68
    /// The sky that is left when there are no times and so no picture.
    static let emptySkyHeight: Double = 28

    /// The background for one day. `headHeight` is the height of the date lines. No `day`: only the sky
    /// and the ground. `moment` nil: night, with the moon under the path of the day.
    static func shot(_ stage: WorldStage, headHeight: Double, day: PrayerDay?, moment: Date?) -> WorldShot {
        let head = stage.topInset + headHeight
        let groundTop = head + (day == nil ? emptySkyHeight : skyHeight)
        let light = day.map { DayArc(day: $0, width: stage.width, groundTop: skyHeight).light(at: moment) }
        var shot = WorldShot.page(
            stage,
            sunY: head + (light?.y ?? 0),
            radius: light?.radius ?? 0,
            groundTop: groundTop,
            sunX: light?.x
        )
        // The brightest foot of the sky's colours stays below the horizon, so white names read above it.
        let hour = Prayer.allCases.firstIndex(of: stage.phase) ?? 0
        shot.numbers[WorldNumbers.bandHeight(hour)] = Float((groundTop + 60) / 0.62)
        return shot
    }
}

/// The path of the sun across `width` points. From left to right it is a true scale of time with Dhuhr
/// in the middle; the height only shows whether the sun is up and roughly how high.
struct DayArc: Equatable {
    struct Dot: Equatable {
        let x: Double
        let y: Double
        let time: Date
        let isBelow: Bool
    }

    struct Light: Equatable {
        let x: Double
        let y: Double
        let radius: Double

        func covers(x otherX: Double, y otherY: Double, reach: Double) -> Bool {
            hypot(otherX - x, otherY - y) < radius + reach
        }

        func touches(_ box: CGRect) -> Bool {
            let nearX = min(max(x, Double(box.minX)), Double(box.maxX))
            let nearY = min(max(y, Double(box.minY)), Double(box.maxY))
            return covers(x: nearX, y: nearY, reach: 2)
        }
    }

    static let margin: Double = 30
    /// How high the sun stands at Dhuhr, over the horizon in the middle.
    static let peak: Double = 134
    /// The deepest a time is drawn under the horizon.
    static let deepest: Double = 20
    static let sunRadius: Double = 20
    static let moonRadius: Double = 24
    /// Room for the shape of the path before Fajr and after Isha.
    private static let slack: TimeInterval = 36 * 60

    let day: PrayerDay
    let width: Double
    /// Where the horizon stands in the middle.
    let groundTop: Double

    private var halfSpan: TimeInterval {
        max(day.dhuhr.timeIntervalSince(day.fajr), day.isha.timeIntervalSince(day.dhuhr), 3600) + Self.slack
    }

    func x(_ time: Date) -> Double {
        width / 2 + time.timeIntervalSince(day.dhuhr) / halfSpan * (width / 2 - Self.margin)
    }

    /// The same curve the background draws: lower at the sides.
    func horizon(atX x: Double) -> Double {
        let u = x / max(width, 1) - 0.5
        return groundTop + 88 * u * u
    }

    /// 1 with the sun at its height, 0 at sunrise and Maghrib, below 0 while it is under the horizon.
    func height(_ time: Date) -> Double {
        let away = time.timeIntervalSince(day.dhuhr)
        let half = away < 0 ? day.dhuhr.timeIntervalSince(day.sunrise) : day.maghrib.timeIntervalSince(day.dhuhr)
        return cos(min(abs(away) / max(half, 60), 2) * Double.pi / 2)
    }

    func y(_ time: Date) -> Double {
        let up = height(time) * Self.peak
        return horizon(atX: x(time)) - (up > 0 ? up : max(up * 0.4, -Self.deepest))
    }

    /// The sun at `moment`, or the moon at rest under the path while it is night.
    func light(at moment: Date?) -> Light {
        guard let moment else {
            return Light(x: width / 2, y: groundTop - 54, radius: Self.moonRadius)
        }
        return Light(x: x(moment), y: y(moment), radius: Self.sunRadius)
    }

    /// The path from Fajr to Isha as dots, evenly apart along the line.
    func dots(every spacing: Double = 7) -> [Dot] {
        let steps = 1200
        let span = day.isha.timeIntervalSince(day.fajr)
        guard span > 0, width > 1 else { return [] }
        var dots: [Dot] = []
        var travelled = spacing
        var last: (x: Double, y: Double)?
        for step in 0...steps {
            let time = day.fajr.addingTimeInterval(span * Double(step) / Double(steps))
            let here = (x: x(time), y: y(time))
            if let last { travelled += hypot(here.x - last.x, here.y - last.y) }
            last = here
            if travelled >= spacing {
                travelled -= spacing
                dots.append(Dot(x: here.x, y: here.y, time: time, isBelow: here.y > horizon(atX: here.x) + 1))
            }
        }
        return dots
    }

    /// Where the names of the prayers stand, for names of these sizes. One that would touch the sun or
    /// another name is left out; the list under the picture has them all.
    func names(_ sizes: [Prayer: CGSize], light: Light) -> [Prayer: CGRect] {
        var placed: [Prayer: CGRect] = [:]
        for prayer in [Prayer.dhuhr, .maghrib, .asr, .fajr, .isha] {
            guard let size = sizes[prayer] else { continue }
            let box = name(prayer, size: size, light: light)
            // With the sun on its mark Dhuhr's name would stand in the glow. The row below has it.
            if prayer == .dhuhr, light.covers(x: x(day.dhuhr), y: y(day.dhuhr), reach: 6) { continue }
            // Fajr and Isha stand on the ground, and the sun is never seen in front of it.
            let isOnSky = prayer != .fajr && prayer != .isha
            guard !(isOnSky && light.touches(box)), !placed.values.contains(where: { $0.intersects(box) }) else { continue }
            placed[prayer] = box
        }
        return placed
    }

    private func name(_ prayer: Prayer, size: CGSize, light: Light) -> CGRect {
        let time = day.time(of: prayer)
        let mark = (x: x(time), y: y(time))
        let isLit = light.covers(x: mark.x, y: mark.y, reach: 6)
        let wide = Double(size.width), tall = Double(size.height)
        let left: Double
        let top: Double
        switch prayer {
        case .dhuhr:
            left = mark.x - wide / 2
            top = mark.y - 12 - tall
        case .asr:
            left = (isLit ? light.x + light.radius + 5 : mark.x + 13)
            top = mark.y - 8 - tall / 2
        case .maghrib:
            // Beside the path, over the mark: the path is steep here.
            let lift = 40.0
            let share = 2 / Double.pi * acos(lift / Self.peak)
            let along = day.dhuhr.addingTimeInterval(share * day.maghrib.timeIntervalSince(day.dhuhr))
            left = x(along) + 13
            top = y(along) - tall / 2
        case .fajr, .isha:
            left = mark.x - wide / 2
            top = mark.y + 11
        }
        return CGRect(x: min(max(left, 10), width - 10 - wide), y: top, width: wide, height: tall)
    }
}
