import SwiftUI

/// Small bursts of stars and drops when something good happens. One layer over the whole app
/// (`WorldSparksLayer`); any view throws sparks at a point in global coordinates.
@MainActor
@Observable
final class WorldSparks {
    enum Kind { case star, drop }

    struct Spark: Identifiable {
        let id: Int
        let kind: Kind
        let color: Color
        let start: CGPoint
        let velocity: CGVector
        let gravity: Double
        let radius: Double
        let spin: Double
        let life: Double
        let born: Double
        /// Set for sparks that travel to a place instead of flying apart: bend and destination.
        let bend: CGPoint?
        let end: CGPoint?
    }

    private(set) var sparks: [Spark] = []
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var sweep: Task<Void, Never>?
    /// Off with Reduce Motion. Set by the layer.
    @ObservationIgnored var isEnabled = true

    var isEmpty: Bool { sparks.isEmpty }

    /// Never call this over Quran text: a spark can be read as the dot of a letter.
    func burst(at point: CGPoint, colors: [Color], count: Int = 18, speed: Double = 170, radius: Double = 5, gravity: Double = 240, life: Double = 0.9, kind: Kind = .star) {
        guard isEnabled, !colors.isEmpty else { return }
        let now = Date.now.timeIntervalSinceReferenceDate
        for index in 0..<count {
            let angle = Double.random(in: 0..<(2 * .pi))
            let pace = speed * Double.random(in: 0.35...1.35)
            add(Spark(
                id: nextID, kind: kind, color: colors[index % colors.count], start: point,
                velocity: CGVector(dx: cos(angle) * pace, dy: sin(angle) * pace), gravity: gravity,
                radius: radius * Double.random(in: 0.5...1.5), spin: Double.random(in: -4.5...4.5),
                life: life, born: now, bend: nil, end: nil))
        }
        scheduleSweep(after: life)
    }

    /// A few stars travel from one place to another. Returns how long they take, 0 with motion off.
    @discardableResult
    func fly(from: CGPoint, to: CGPoint, color: Color) -> Double {
        guard isEnabled else { return 0 }
        let now = Date.now.timeIntervalSinceReferenceDate
        let life = 0.75
        for index in 0..<9 {
            let bend = CGPoint(
                x: (from.x + to.x) / 2 + Double.random(in: -95...95),
                y: (from.y + to.y) / 2 - 40 - Double.random(in: 0...90))
            add(Spark(
                id: nextID, kind: .star, color: color, start: from, velocity: .zero, gravity: 0, radius: 7,
                spin: 6, life: life, born: now + Double(index) * 0.026, bend: bend, end: to))
        }
        scheduleSweep(after: life + 0.3)
        return life + 0.2
    }

    /// Puts every spark out at once. Called when another page comes to the front, so none ever crosses
    /// Quran text.
    func clear() {
        sweep?.cancel()
        if !sparks.isEmpty { sparks = [] }
    }

    private func add(_ spark: Spark) {
        nextID += 1
        sparks.append(spark)
    }

    private func scheduleSweep(after seconds: Double) {
        sweep?.cancel()
        sweep = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds + 0.1))
            guard !Task.isCancelled, let self else { return }
            self.sparks = []
        }
    }
}

struct WorldSparksLayer: View {
    @Environment(WorldSparks.self) private var sparks
    @Environment(\.motionEnabled) private var motion

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            if !sparks.isEmpty {
                TimelineView(.animation) { context in
                    let now = context.date.timeIntervalSinceReferenceDate
                    Canvas { canvas, _ in
                        for spark in sparks.sparks {
                            draw(spark, at: now, origin: origin, in: canvas)
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: motion, initial: true) { _, isOn in sparks.isEnabled = isOn }
    }

    private func draw(_ spark: WorldSparks.Spark, at now: Double, origin: CGPoint, in canvas: GraphicsContext) {
        let age = now - spark.born
        guard age >= 0, age <= spark.life else { return }
        let progress = age / spark.life
        var place = spark.start
        var opacity = min(1, (1 - progress) * 2)
        if let end = spark.end, let bend = spark.bend {
            let e = progress * progress * (3 - 2 * progress), b = 1 - e
            place.x = b * b * spark.start.x + 2 * b * e * bend.x + e * e * end.x
            place.y = b * b * spark.start.y + 2 * b * e * bend.y + e * e * end.y
            opacity = 1
        } else {
            place.x += spark.velocity.dx * age
            place.y += spark.velocity.dy * age + 0.5 * spark.gravity * age * age
        }
        var layer = canvas
        layer.opacity = opacity
        layer.translateBy(x: place.x - origin.x, y: place.y - origin.y)
        let side = spark.radius * 2
        let box = CGRect(x: -spark.radius, y: -spark.radius, width: side, height: side)
        switch spark.kind {
        case .star:
            layer.rotate(by: .radians(spark.spin * age))
            layer.fill(WorldStar().path(in: box), with: .color(spark.color))
        case .drop:
            let falling = spark.velocity.dy + spark.gravity * age
            layer.rotate(by: .radians(atan2(falling, spark.velocity.dx) + .pi / 2))
            layer.fill(Path(ellipseIn: box.insetBy(dx: spark.radius * 0.45, dy: 0)), with: .color(spark.color))
        }
    }
}
