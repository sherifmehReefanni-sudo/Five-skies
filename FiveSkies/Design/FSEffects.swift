import SwiftUI

// Gradients, glow and a faint ground texture that follow the skin.
// Mihrab glows gold on night ink; Iznik stays flat and clean, so its glow is only a soft tint.

/// Gradients built from a skin's own tokens.
enum FSGradient {
    /// A quiet wash for a page ground: the ground colour with a little lift towards the panel.
    static func ground(_ skin: FSSkin) -> LinearGradient {
        LinearGradient(
            colors: [skin.ground, skin.panel, skin.ground],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The same wash from the colours that follow the window, for screens that do not read the skin.
    static let groundWash = LinearGradient(
        colors: [FSColor.ground, FSColor.panel, FSColor.ground],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The fill of an accent button or badge: bright at the top left, the accent at the bottom right.
    /// In Iznik both ends are cobalt, so white text on it keeps its contrast.
    static func accentSheen(_ skin: FSSkin) -> LinearGradient {
        let top = skin.isDark ? skin.accentBright : skin.accent.opacity(0.88)
        return LinearGradient(colors: [top, skin.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// A soft round light in the accent, fading to nothing at its edge. For behind an emblem.
    static func halo(_ skin: FSSkin, strength: Double = 1) -> RadialGradient {
        let peak = (skin.isDark ? 0.34 : 0.16) * strength
        return RadialGradient(
            gradient: Gradient(stops: [
                Gradient.Stop(color: skin.accent.opacity(peak), location: 0),
                Gradient.Stop(color: skin.accent.opacity(peak * 0.35), location: 0.5),
                Gradient.Stop(color: skin.accent.opacity(0), location: 1)
            ]),
            center: .center,
            startRadius: 0,
            endRadius: 120
        )
    }

    /// A line that fades out at both ends, for a rule under a title.
    static func fadingLine(_ skin: FSSkin) -> LinearGradient {
        LinearGradient(
            colors: [skin.accent.opacity(0), skin.accent.opacity(0.8), skin.accent.opacity(0)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// How strong a glow each skin gets. Pure, so it is unit tested.
enum FSGlow {
    /// The shadow opacity of the glow. Nothing with Increase Contrast.
    static func opacity(skin: FSSkin, increasedContrast: Bool) -> Double {
        if increasedContrast {
            return 0
        }
        return skin.isDark ? 0.45 : 0.16
    }

    /// The blur radius, smaller on the light skin.
    static func radius(skin: FSSkin, base: CGFloat) -> CGFloat {
        skin.isDark ? base : base * 0.6
    }
}

private struct FSGlowModifier: ViewModifier {
    let radius: CGFloat

    @Environment(\.fsSkin) private var skin
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let opacity = FSGlow.opacity(skin: skin, increasedContrast: contrast == .increased)
        return content
            .shadow(
                color: skin.accent.opacity(opacity),
                radius: FSGlow.radius(skin: skin, base: radius),
                y: skin.isDark ? 0 : 4
            )
    }
}

/// The faint texture drawn on a large empty ground.
enum FSTextureKind {
    /// Fine specks, like paper.
    case paper
    /// A wide grid of small diamonds, like the joints of tile.
    case tile
}

/// Whether the ground texture is drawn. Pure, so it is unit tested.
enum FSTextureRule {
    static func isShown(reduceTransparency: Bool, increasedContrast: Bool) -> Bool {
        !reduceTransparency && !increasedContrast
    }

    /// How many paper specks to draw for an area, capped so a large screen stays cheap.
    static func speckCount(width: CGFloat, height: CGFloat) -> Int {
        guard width > 0, height > 0 else { return 0 }
        return min(420, Int(width * height / 1400))
    }
}

/// A very faint paper or tile texture in the skin's text colour. One Canvas pass, no state.
/// Draws nothing with Reduce Transparency or Increase Contrast.
struct FSTexture: View {
    var kind: FSTextureKind = .paper
    /// Scales the strength. 1 is barely there.
    var strength: Double = 1

    @Environment(\.fsSkin) private var skin
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shown = FSTextureRule.isShown(
            reduceTransparency: reduceTransparency,
            increasedContrast: contrast == .increased
        )
        let ink = skin.isDark ? skin.accent : skin.text
        let base = (skin.isDark ? 0.05 : 0.045) * strength
        let texture = kind
        return Canvas { context, size in
            guard shown else { return }
            switch texture {
            case .paper:
                let count = FSTextureRule.speckCount(width: size.width, height: size.height)
                for index in 0..<count {
                    let x = CGFloat(MotionWave.hash(index, salt: 31)) * size.width
                    let y = CGFloat(MotionWave.hash(index, salt: 32)) * size.height
                    let r = CGFloat(0.5 + 0.7 * MotionWave.hash(index, salt: 33))
                    let fade = 0.5 + 0.5 * MotionWave.hash(index, salt: 34)
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(ink.opacity(base * 2.2 * fade))
                    )
                }
            case .tile:
                let spacing: CGFloat = 44
                var path = Path()
                var row = 0
                var y = spacing / 2
                while y < size.height + spacing {
                    var x = (row % 2 == 0 ? spacing / 2 : spacing)
                    while x < size.width + spacing {
                        FSRosette.addSquare(
                            to: &path,
                            center: CGPoint(x: x, y: y),
                            radius: 3.2,
                            turn: CGFloat.pi / 4
                        )
                        x += spacing
                    }
                    y += spacing / 2
                    row += 1
                }
                context.stroke(path, with: .color(ink.opacity(base * 2.4)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// A soft glow in the skin's accent: gold light in Mihrab, a faint cobalt lift in Iznik.
    /// Off with Increase Contrast.
    func fsGlow(radius: CGFloat = 14) -> some View {
        modifier(FSGlowModifier(radius: radius))
    }

    /// Puts the faint ground texture behind the view.
    func fsGroundTexture(_ kind: FSTextureKind = .paper, strength: Double = 1) -> some View {
        background(FSTexture(kind: kind, strength: strength))
    }
}

#if DEBUG
struct FSEffects_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 0) {
            ForEach(FSSkin.allCases) { skin in
                ZStack {
                    FSGradient.ground(skin)
                    FSTexture(kind: skin.isDark ? .tile : .paper)
                    Circle()
                        .fill(FSGradient.halo(skin))
                        .frame(width: 240, height: 240)
                    Capsule()
                        .fill(FSGradient.accentSheen(skin))
                        .frame(width: 180, height: 48)
                        .fsGlow()
                }
                .environment(\.fsSkin, skin)
            }
        }
        .ignoresSafeArea()
    }
}
#endif
