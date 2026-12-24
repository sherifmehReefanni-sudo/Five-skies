import SwiftUI

// The picture behind the Home Screen widgets: the open prayer's sky and the other prayers as
// horizons, in the colours of `WorldSky`. Plain shapes and gradients, because a widget cannot run
// the app's shader. Compiled into the app and the widget extension.

/// The top of a horizon, highest in the middle. With `isFilled` everything below it too.
struct WidgetCrest: Shape {
    let drop: CGFloat
    var isFilled = true

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + drop))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + drop),
            control: CGPoint(x: rect.midX, y: rect.minY - drop))
        if isFilled {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// The whole picture for one entry, at the size it is given. Goes in the widget's container
/// background, which the system may take away (StandBy, tinted and clear Home Screens).
struct WidgetSkyPicture: View {
    let entry: PrayerWidgetEntry
    let kind: WidgetLook.Kind

    @ScaledMetric(relativeTo: .body) private var textPercent: CGFloat = 100

    var body: some View {
        GeometryReader { proxy in
            if !entry.hasTimes {
                LinearGradient(colors: WorldSky.of(entry.phase).widgetColors, startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 1.6))
            } else if proxy.size.width > 1, proxy.size.height > 1 {
                WidgetHorizons(look: WidgetLook(
                    entry: entry,
                    kind: kind,
                    width: Double(proxy.size.width),
                    height: Double(proxy.size.height),
                    textFactor: Double(textPercent) / 100
                ))
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

private struct WidgetHorizons: View {
    let look: WidgetLook

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Front to back in the order of the day: each horizon covers the foot of the one before.
            ForEach(Array(look.scene.horizons.enumerated()), id: \.offset) { index, horizon in
                let sky = WorldSky.of(horizon.prayer)
                band(index, sky: sky)
                if sky.stars > 0 {
                    stars(index, strength: sky.stars)
                }
                if index == look.scene.open, let sun = look.sun {
                    WidgetSun(sun: sun, sky: sky)
                }
            }
        }
        .frame(width: look.width, height: look.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func band(_ index: Int, sky: WorldSky) -> some View {
        let top = look.tops[index]
        let height = max(1, look.height - top)
        let gradient = LinearGradient(
            colors: sky.widgetColors,
            startPoint: .top,
            endPoint: UnitPoint(x: 0.5, y: look.gradientHeight(index) / height))
        if index == 0 {
            Rectangle()
                .fill(gradient)
                .frame(width: look.width, height: look.height)
        } else {
            WidgetCrest(drop: look.drop)
                .fill(gradient.shadow(.drop(color: .black.opacity(0.28), radius: 5, x: 0, y: -2)))
                .overlay {
                    // Light along the top of the horizon.
                    WidgetCrest(drop: look.drop, isFilled: false)
                        .stroke(.white.opacity(0.28), lineWidth: 1.5)
                }
                .frame(width: look.width, height: height)
                .offset(y: top)
        }
    }

    private func stars(_ index: Int, strength: Double) -> some View {
        Path { path in
            for star in look.stars(index) {
                path.addEllipse(in: CGRect(
                    x: star.x - star.radius, y: star.y - star.radius, width: star.radius * 2, height: star.radius * 2))
            }
        }
        .fill(.white.opacity(0.8 * strength))
    }
}

private struct WidgetSun: View {
    let sun: WidgetLook.Sun
    let sky: WorldSky

    var body: some View {
        let color = Color(hex: sky.sun)
        let glow = sun.radius * 2.6
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [color.opacity(sky.isMoon ? 0.35 : 0.6), color.opacity(0)],
                    center: .center, startRadius: sun.radius * 0.9, endRadius: glow))
                .frame(width: glow * 2, height: glow * 2)
            Circle()
                .fill(color)
                .frame(width: sun.radius * 2, height: sun.radius * 2)
        }
        .position(x: sun.x, y: sun.y)
    }
}

extension WorldSky {
    /// The three colours of the sky, top to bottom.
    var widgetColors: [Color] {
        [Color(hex: gradient.top), Color(hex: gradient.middle), Color(hex: gradient.bottom)]
    }
}
