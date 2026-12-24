import SwiftUI

/// The path of the sun over one day, with a bead for each prayer at its true time. The sun itself, or
/// the moon at night, belongs to the background (`DayLayout.shot`). Purely a picture: the list under it
/// has every name and time.
struct DayPicture: View {
    let day: PrayerDay
    /// Where the sun stands. nil: night.
    let moment: Date?
    /// What has passed is drawn stronger. nil on any day but today.
    let now: Date?
    let sky: WorldSky

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Larger names would cover the path; the list carries them.
        let showsNames = !typeSize.isAccessibilitySize
        Canvas { context, size in
            let arc = DayArc(day: day, width: Double(size.width), groundTop: DayLayout.skyHeight)
            let light = arc.light(at: moment)
            drawPath(arc, light: light, in: context)
            drawBeads(arc, light: light, in: context)
            if showsNames {
                drawNames(arc, light: light, size: size, in: context)
            }
        }
        .frame(height: CGFloat(DayLayout.skyHeight + DayLayout.footHeight))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var ink: Color { Color(hex: sky.ink) }

    private func drawPath(_ arc: DayArc, light: DayArc.Light, in context: GraphicsContext) {
        for dot in arc.dots() {
            // The ground hides the sun, so only the sky leaves room for it.
            guard dot.isBelow || !light.covers(x: dot.x, y: dot.y, reach: 6) else { continue }
            let strength: Double = now.map { dot.time <= $0 ? 1 : 0.55 } ?? 0.8
            let color = dot.isBelow ? FSColor.secondary : ink
            context.fill(circle(x: dot.x, y: dot.y, radius: 1.4), with: .color(color.opacity(strength)))
        }
    }

    private func drawBeads(_ arc: DayArc, light: DayArc.Light, in context: GraphicsContext) {
        let sunrise = (x: arc.x(day.sunrise), y: arc.y(day.sunrise))
        if !light.covers(x: sunrise.x, y: sunrise.y, reach: 2) {
            context.fill(circle(x: sunrise.x, y: sunrise.y, radius: 3.5), with: .color(ink))
        }
        for prayer in Prayer.allCases {
            let time = day.time(of: prayer)
            let place = (x: arc.x(time), y: arc.y(time))
            let isOnGround = prayer == .fajr || prayer == .isha
            guard isOnGround || !light.covers(x: place.x, y: place.y, reach: 4) else { continue }
            if !isOnGround {
                context.fill(circle(x: place.x, y: place.y, radius: 7.5), with: .color(ink))
            }
            context.fill(circle(x: place.x, y: place.y, radius: 5.5), with: .color(Color(hex: WorldSky.of(prayer).tile)))
        }
    }

    private func drawNames(_ arc: DayArc, light: DayArc.Light, size: CGSize, in context: GraphicsContext) {
        var names: [Prayer: GraphicsContext.ResolvedText] = [:]
        var sizes: [Prayer: CGSize] = [:]
        for prayer in Prayer.allCases {
            let isOnGround = prayer == .fajr || prayer == .isha
            let name = context.resolve(
                Text(verbatim: prayer.displayName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isOnGround ? FSColor.text : ink)
            )
            names[prayer] = name
            sizes[prayer] = name.measure(in: size)
        }
        for (prayer, box) in arc.names(sizes, light: light) {
            guard let name = names[prayer] else { continue }
            var layer = context
            if QuranSkyInk.isLight(sky), prayer != .fajr, prayer != .isha {
                // White words over clouds, as `fsSkyText` does it.
                layer.addFilter(.shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 4, x: 0, y: 1))
            }
            layer.draw(name, at: box.origin, anchor: .topLeading)
        }
    }

    private func circle(x: Double, y: Double, radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }
}
