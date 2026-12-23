import SwiftUI

// Glow and a faint ground texture that follow the skin.
// Mihrab glows gold on night ink; Iznik stays flat and clean, so its glow is only a soft tint.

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

/// A very faint texture of fine specks, like paper, in the skin's text colour. One Canvas pass, no
/// state. Draws nothing with Reduce Transparency or Increase Contrast.
struct FSTexture: View {
    @Environment(\.fsSkin) private var skin
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shown = FSTextureRule.isShown(
            reduceTransparency: reduceTransparency,
            increasedContrast: contrast == .increased
        )
        let ink = skin.isDark ? skin.accent : skin.text
        let base = skin.isDark ? 0.05 : 0.045
        return Canvas { context, size in
            guard shown else { return }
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
}
