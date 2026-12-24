import SwiftUI

// The page of every plain screen: the ground colour, and at the very top a soft strip of the hour's
// sky that ends in a curved horizon just under the bar. Two still shapes, nothing that moves.

/// The colours and size of that strip. Values only, so tests can check that words read on it.
enum FSGroundSky {
    /// How much lower the horizon lies at the sides of the screen than in the middle.
    static let bend: CGFloat = 22

    /// The strip's colours at the top and at the horizon, already mixed with the ground.
    struct Wash: Equatable {
        let top: UInt32
        let foot: UInt32
    }

    /// The hour whose sky is shown. A page that is always light never shows a night sky, and the
    /// other way round.
    static func hour(phase: Prayer, isDark: Bool) -> Prayer {
        if WorldSky.isDay(phase) != isDark { return phase }
        return isDark ? .isha : .dhuhr
    }

    static func wash(phase: Prayer, isDark: Bool) -> Wash {
        let hour = Self.hour(phase: phase, isDark: isDark)
        let sky = WorldSky.of(hour).gradient
        if isDark {
            let ground = FSSkin.mihrab.palette.ground
            return Wash(
                top: FSContrast.blend(sky.top, over: ground, opacity: 0.8),
                foot: FSContrast.blend(sky.middle, over: ground, opacity: 0.5)
            )
        }
        let ground = FSSkin.iznik.palette.ground
        let light = hour == .asr ? sky.top : sky.bottom
        return Wash(
            top: FSContrast.blend(light, over: ground, opacity: 0.25),
            foot: FSContrast.blend(light, over: ground, opacity: 0.14)
        )
    }

    /// Where the horizon stands in the middle of the screen, from its very top: under the bar and
    /// above the title. 0 (no strip) where there is no bar, such as a sheet without one.
    static func foot(topInset: CGFloat) -> CGFloat {
        topInset >= 56 ? topInset - 14 : 0
    }
}

/// A piece of sky whose lower edge is a horizon: highest in the middle, lower at the sides.
struct FSHorizonSky: Shape {
    var bend: CGFloat = FSGroundSky.bend

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.maxY - bend * 2)
        )
        path.closeSubpath()
        return path
    }
}

/// It follows the window's light or dark setting, not the skin value, so it is also right on a sheet
/// that is always dark.
private struct FSGroundPicture: View {
    /// Not there in a preview or a rendered image.
    @Environment(WorldCamera.self) private var camera: WorldCamera?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let wash = FSGroundSky.wash(phase: camera?.phase ?? .isha, isDark: scheme == .dark)
        GeometryReader { proxy in
            let foot = FSGroundSky.foot(topInset: proxy.safeAreaInsets.top)
            ZStack(alignment: .top) {
                FSColor.ground
                if foot > 0 {
                    LinearGradient(
                        colors: [Color(hex: wash.top), Color(hex: wash.foot)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: foot + FSGroundSky.bend)
                    .clipShape(FSHorizonSky())
                }
            }
            .ignoresSafeArea()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension View {
    /// The page behind a screen, edge to edge. Put it on the ScrollView or List of the screen.
    func fsGround() -> some View {
        background { FSGroundPicture() }
    }
}
