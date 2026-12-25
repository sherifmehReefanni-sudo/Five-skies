import Foundation

/// Everything the living background is drawn from, as one flat list: `SkyWorld.metal` reads it in
/// this order. No SwiftUI here, so the maths can be tested anywhere.
struct WorldNumbers: Equatable {
    static let bandCount = 6
    static let bandStride = 12
    /// 72 for the horizons, 20 for the sun, the lantern and the parallax, 5 for how open each prayer is.
    static let count = 97
    /// What the shader reads. The rest places the words on Today.
    static let shaderCount = 92

    enum Slot {
        static let sunX = 72, sunY = 73, sunRadius = 74, sunBand = 75, sunColor = 76
        static let moon = 79, pulse = 80, cloud = 81
        static let lantern = 82, glow = 83, irisX = 84, irisY = 85
        /// The dark opening in the lantern screen: centre x, centre y, half width, half height.
        static let hole = 86
        static let parallaxX = 90, parallaxY = 91
        static let open = 92
    }

    var values: [Float] = [Float](repeating: 0, count: WorldNumbers.count)

    subscript(slot: Int) -> Float {
        get { values[slot] }
        set { values[slot] = newValue }
    }

    static func bandTop(_ band: Int) -> Int { band * bandStride }
    static func bandHeight(_ band: Int) -> Int { band * bandStride + 1 }
    static func bandStars(_ band: Int) -> Int { band * bandStride + 2 }

    /// Where a horizon starts, in points from the top of the screen.
    func top(_ band: Int) -> Double { Double(values[Self.bandTop(band)]) }
    /// 0 for a closed prayer, 1 for the open one.
    func openness(_ index: Int) -> Double { Double(values[Slot.open + index]) }

    mutating func setBand(_ band: Int, top: Double, height: Double, stars: Double, colors: WorldGradient) {
        let base = band * Self.bandStride
        values[base] = Float(top)
        values[base + 1] = Float(height)
        values[base + 2] = Float(stars)
        for (offset, hex) in [colors.top, colors.middle, colors.bottom].enumerated() {
            setColor(hex, at: base + 3 + offset * 3)
        }
    }

    mutating func setColor(_ hex: UInt32, at slot: Int) {
        values[slot] = Float((hex >> 16) & 0xFF) / 255
        values[slot + 1] = Float((hex >> 8) & 0xFF) / 255
        values[slot + 2] = Float(hex & 0xFF) / 255
    }
}

/// Three colours of a horizon as 0xRRGGBB, top to bottom.
struct WorldGradient: Equatable {
    let top: UInt32
    let middle: UInt32
    let bottom: UInt32
}

/// How the background moves: every number is on its own spring, worked out from the moment it was
/// last sent somewhere, so any view that asks at the same moment gets the same picture.
enum WorldSpring {
    /// Stiffness and damping ratio per number. Horizons and the sun are a little springy.
    static func feel(for slot: Int) -> (stiffness: Double, ratio: Double) {
        if slot < WorldNumbers.bandCount * WorldNumbers.bandStride {
            switch slot % WorldNumbers.bandStride {
            case 0: return (70, 0.84)
            case 1: return (70, 1)
            default: return (40, 1)
            }
        }
        switch slot {
        case 72, 73, 74: return (62, 0.84)
        case WorldNumbers.Slot.pulse: return (120, 1)
        case WorldNumbers.Slot.lantern: return (22, 1)
        case WorldNumbers.Slot.glow: return (24, 1)
        case 86...89: return (60, 1)
        case 90, 91: return (50, 1)
        case 92...96: return (95, 1)
        default: return (40, 1)
        }
    }

    /// Long enough for the slowest spring (the lantern) to be at rest to the eye.
    static let settleTime: Double = 1.9

    /// Offset from the goal and speed after `t` seconds, for a start offset `x` and speed `v`.
    static func offset(_ x: Double, speed v: Double, stiffness: Double, ratio: Double, after t: Double) -> (offset: Double, speed: Double) {
        guard t > 0 else { return (x, v) }
        let w = stiffness.squareRoot()
        if ratio >= 1 {
            let c = v + w * x
            let e = exp(-w * t)
            return ((x + c * t) * e, (c - w * (x + c * t)) * e)
        }
        let decay = ratio * w
        let wd = w * (1 - ratio * ratio).squareRoot()
        let b = (v + decay * x) / wd
        let e = exp(-decay * t)
        let cosine = cos(wd * t), sine = sin(wd * t)
        let position = e * (x * cosine + b * sine)
        return (position, e * ((b * wd - decay * x) * cosine - (x * wd + decay * b) * sine))
    }
}

/// A move in progress: where every number was, how fast, and where it is going.
struct WorldMove {
    private(set) var from: WorldNumbers
    private(set) var speed: [Double]
    private(set) var goal: WorldNumbers
    private(set) var start: Double
    /// The spring of the sun, where something else on the page has to turn with it (Qibla).
    var sunFeel: Feel?

    struct Feel {
        let stiffness: Double
        let ratio: Double
    }

    private func feel(for slot: Int) -> (stiffness: Double, ratio: Double) {
        if let sunFeel, slot == WorldNumbers.Slot.sunX || slot == WorldNumbers.Slot.sunY || slot == WorldNumbers.Slot.sunRadius {
            return (sunFeel.stiffness, sunFeel.ratio)
        }
        return WorldSpring.feel(for: slot)
    }

    init(resting at: WorldNumbers) {
        from = at
        goal = at
        speed = [Double](repeating: 0, count: WorldNumbers.count)
        start = 0
    }

    func isMoving(at time: Double) -> Bool {
        time - start < WorldSpring.settleTime && from != goal
    }

    func numbers(at time: Double) -> WorldNumbers {
        let elapsed = time - start
        guard elapsed < WorldSpring.settleTime else { return goal }
        var result = goal
        for slot in 0..<WorldNumbers.count where slot != WorldNumbers.Slot.sunBand {
            let x = Double(from.values[slot] - goal.values[slot])
            let v = speed[slot]
            if x == 0 && v == 0 { continue }
            let feel = self.feel(for: slot)
            result.values[slot] += Float(WorldSpring.offset(x, speed: v, stiffness: feel.stiffness, ratio: feel.ratio, after: elapsed).offset)
        }
        return result
    }

    private func speeds(at time: Double) -> [Double] {
        let elapsed = time - start
        guard elapsed < WorldSpring.settleTime else { return [Double](repeating: 0, count: WorldNumbers.count) }
        return (0..<WorldNumbers.count).map { slot in
            let feel = self.feel(for: slot)
            return WorldSpring.offset(
                Double(from.values[slot] - goal.values[slot]), speed: speed[slot],
                stiffness: feel.stiffness, ratio: feel.ratio, after: elapsed
            ).speed
        }
    }

    /// Sends every number to `goal` from where it is now, keeping its speed. `shift` moves single
    /// numbers first (a new sun rises from below, not from where the old one stood).
    mutating func send(to goal: WorldNumbers, at time: Double, animated: Bool, shift: (inout WorldNumbers) -> Void = { _ in }) {
        guard animated else {
            let kept = sunFeel
            self = WorldMove(resting: goal)
            sunFeel = kept
            start = time
            return
        }
        var here = numbers(at: time)
        speed = speeds(at: time)
        let before = here
        shift(&here)
        for slot in 0..<WorldNumbers.count where before.values[slot] != here.values[slot] {
            speed[slot] = 0
        }
        from = here
        self.goal = goal
        start = time
    }
}
