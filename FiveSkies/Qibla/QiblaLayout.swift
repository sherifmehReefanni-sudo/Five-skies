import Foundation

// Where everything on the Qibla screen stands. Values only, no SwiftUI, so it can be tested anywhere.
// The angles come from `QiblaGuidance`; nothing here works out a direction of its own.

/// How far the light has come in. The sun always stands at the exact angle of the Qibla; only its
/// distance from the middle of the compass changes, and it reaches the middle when the iPhone faces it.
enum QiblaLight {
    /// Closer than this many degrees, the light starts to come in from its track.
    static let approach: Double = 45

    /// 1 on its track, 0 in the middle. Without a compass nobody can face anything, so it stays out.
    static func reach(heading: Double?, bearing: Double) -> Double {
        guard let heading else { return 1 }
        let away = abs(QiblaGuidance.signedDifference(from: heading, to: bearing))
        let share = (away - QiblaGuidance.alignmentTolerance) / (approach - QiblaGuidance.alignmentTolerance)
        let t = min(max(share, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// How far the iPhone has been turned, without a jump where the compass goes from 360 to 0.
struct QiblaTurn: Equatable {
    /// The heading, unwrapped. nil before the first reading.
    private(set) var heading: Double?
    /// Degrees turned since the first reading. The stars move by this.
    private(set) var turned: Double = 0

    mutating func follow(_ reading: Double?) {
        guard let reading else { return }
        guard let old = heading else {
            heading = reading
            return
        }
        let next = QiblaGuidance.unwrappedRotation(from: old, to: reading)
        turned += next - old
        heading = next
    }
}

/// What the background of the Qibla screen is framed from.
struct QiblaPose: Equatable {
    var headerHeight: Double
    /// The Qibla in degrees clockwise from the top of the screen, or nil while there is no direction.
    var direction: Double?
    var reach: Double
    var turned: Double
    var isFacing: Bool

    init(headerHeight: Double, bearing: Double?, turn: QiblaTurn) {
        self.headerHeight = headerHeight
        direction = bearing.map { QiblaGuidance.needleRotation(bearing: $0, heading: turn.heading) }
        reach = bearing.map { QiblaLight.reach(heading: turn.heading, bearing: $0) } ?? 1
        turned = turn.turned
        isFacing = QiblaGuidance.state(bearing: bearing, heading: turn.heading) == .aligned
    }
}

/// Sizes in points. The words in SwiftUI and the sun in the shader are both placed with these.
struct QiblaLayout: Equatable {
    /// The compass is drawn in a square of 300 and scaled to `side`.
    static let design: Double = 300
    /// Room above the compass for the mark that shows where the iPhone points.
    static let markRoom: Double = 28
    /// Between the compass and the horizon.
    static let foot: Double = 22
    /// How much lower the horizon stands until the iPhone faces the Qibla.
    static let settle: Double = 14
    /// From the settled horizon to the first words on the ground.
    static let wordsRoom: Double = 32

    /// How far from the middle the light stands on its track, in the design square. Near enough that the
    /// numbers of the rose stay out of its glow.
    static let track: Double = 52
    static let farRadius: Double = 16
    static let nearRadius: Double = 58
    /// Points of sky that pass for each degree of turning.
    static let skyPerDegree: Double = 5.4

    let side: Double
    let centerX: Double
    /// From the very top of the screen, with the page not scrolled.
    let centerY: Double

    var scale: Double { side / Self.design }
    var groundTop: Double { centerY + side / 2 + Self.foot }

    init(stage: WorldStage, headerHeight: Double) {
        side = max(200, min(stage.width - 56, stage.height * 0.38, 340))
        centerX = stage.width / 2
        centerY = stage.topInset + headerHeight + Self.markRoom + side / 2
    }

    /// Where the light stands. `direction` is clockwise from the top of the screen.
    func light(direction: Double, reach: Double) -> (x: Double, y: Double, radius: Double) {
        let radians = direction * Double.pi / 180
        let distance = Self.track * scale * reach
        return (
            centerX + sin(radians) * distance,
            centerY - cos(radians) * distance,
            (Self.nearRadius + (Self.farRadius - Self.nearRadius) * reach) * scale
        )
    }

    static func shot(_ stage: WorldStage, pose: QiblaPose) -> WorldShot {
        let layout = QiblaLayout(stage: stage, headerHeight: pose.headerHeight)
        let light = pose.direction.map { layout.light(direction: $0, reach: pose.reach) }
        var shot = WorldShot.page(
            stage,
            sunY: light?.y ?? 0,
            radius: light?.radius ?? 0,
            groundTop: layout.groundTop + (pose.isFacing ? 0 : settle),
            sunX: light?.x
        )
        // Only the upper, deeper half of the sky's colours is behind the compass, so its small numbers read.
        let hour = Prayer.allCases.firstIndex(of: stage.phase) ?? 0
        shot.numbers[WorldNumbers.bandHeight(hour)] = Float((layout.groundTop + 60) * 1.8)
        // The shader moves the stars by 0.3 of this.
        shot.numbers[WorldNumbers.Slot.parallaxX] = Float(pose.turned * skyPerDegree / 0.3)
        return shot
    }
}
