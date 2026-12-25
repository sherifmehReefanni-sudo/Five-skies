import SwiftUI

/// One prayer's sky as a still picture with the next prayers as horizons at its foot, for images that
/// are saved or shared. The living sky is drawn by a shader, which an image renderer does not run.
struct WorldStill: View {
    let prayer: Prayer
    /// Sun or moon, and stars. Off behind words, and always off behind Quran text.
    let showsLights: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let sky = WorldSky.of(prayer)
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: sky.widgetColors, startPoint: .top, endPoint: UnitPoint(x: 0.5, y: Self.tops[0]))
                if showsLights {
                    lights(sky, size: size)
                }
                ForEach(Array(Self.coming(after: prayer).enumerated()), id: \.offset) { index, next in
                    horizon(next, top: size.height * Self.tops[index], size: size)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// Where the two horizons begin, as shares of the height.
    static let tops: [CGFloat] = [0.87, 0.935]

    /// The two prayers after this one, round into the next day.
    static func coming(after prayer: Prayer) -> [Prayer] {
        let all = Prayer.allCases
        let index = all.firstIndex(of: prayer) ?? 0
        return tops.indices.map { all[(index + 1 + $0) % all.count] }
    }

    /// The ink that reads on the lowest horizon.
    static func footInk(for prayer: Prayer) -> UInt32 {
        WorldSky.of(coming(after: prayer).last ?? prayer).ink
    }

    private func horizon(_ next: Prayer, top: CGFloat, size: CGSize) -> some View {
        let drop = size.width * 0.05
        return WidgetCrest(drop: drop)
            // Without the light foot of the sky, so words can stand on it.
            .fill(LinearGradient(colors: Array(WorldSky.of(next).widgetColors.prefix(2)), startPoint: .top, endPoint: .bottom))
            .shadow(color: Color.black.opacity(0.3), radius: 12, y: -4)
            .overlay {
                WidgetCrest(drop: drop, isFilled: false)
                    .stroke(Color.white.opacity(0.28), lineWidth: 1.5)
            }
            .frame(width: size.width, height: size.height - top)
            .offset(y: top)
    }

    @ViewBuilder
    private func lights(_ sky: WorldSky, size: CGSize) -> some View {
        let radius = size.width * sky.sunSize
        // Fajr's and Maghrib's sun stands on the horizon, the others free in the sky.
        let height = size.height * (sky.sunY > 0.9 ? Self.tops[0] : 0.62)
        let color = Color(hex: sky.sun)
        if sky.stars > 0 {
            Path { path in
                for star in Self.stars(in: CGSize(width: size.width, height: size.height * Self.tops[0])) {
                    path.addEllipse(in: star)
                }
            }
            .fill(Color.white.opacity(0.8 * sky.stars))
        }
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [color.opacity(sky.isMoon ? 0.35 : 0.6), color.opacity(0)],
                    center: .center, startRadius: radius * 0.9, endRadius: radius * 2.8))
                .frame(width: radius * 5.6, height: radius * 5.6)
            Circle()
                .fill(color)
                .frame(width: radius * 2, height: radius * 2)
        }
        .position(x: size.width * sky.sunX, y: height)
    }

    /// The same stars every time, so a saved picture is the one that was shown.
    static func stars(in size: CGSize) -> [CGRect] {
        (0..<110).map { index in
            let x = part(index, 0.754877666), y = part(index, 0.569840291), third = part(index, 0.438447187)
            let radius = 0.5 + 1.1 * third * third
            return CGRect(x: size.width * x - radius, y: size.height * y - radius, width: radius * 2, height: radius * 2)
        }
    }

    private static func part(_ index: Int, _ step: Double) -> CGFloat {
        CGFloat((0.5 + Double(index) * step).truncatingRemainder(dividingBy: 1))
    }
}
