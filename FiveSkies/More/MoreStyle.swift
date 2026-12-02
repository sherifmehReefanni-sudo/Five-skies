import SwiftUI

/// Colors shared by the More tab and its tools, and by every screen not yet converted to the
/// skin tokens in `FiveSkies/Design`. They are the Mihrab (dark) tokens in BOTH skins: these
/// screens draw white text on a dark sky, so they stay dark even when Today is in the light skin.
/// New and converted screens should read `@Environment(\.fsSkin)` instead.
enum MorePalette {
    static let ink = Color(hex: FSSkin.mihrab.palette.ground)
    static let gold = Color(hex: FSSkin.mihrab.palette.accent)
    static let goldLight = Color(hex: FSSkin.mihrab.palette.accentBright)
    static let mint = Color(hex: 0x8FF0C8)
    static let secondaryText = Color.white.opacity(0.84)

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// The night backgrounds behind each More screen: the Mihrab ground with a little lift in the
/// middle, a slightly different tone per tool. Dark in both skins, top and bottom end on the ground
/// colour so the navigation bar and tab bar stay legible.
enum MoreSky {
    case more
    case tracker
    case tasbih
    case zakat
    case calendar

    private var colors: [Color] {
        let ground = Color(hex: FSSkin.mihrab.palette.ground)
        let panel = Color(hex: FSSkin.mihrab.palette.panel)
        switch self {
        case .more:
            return [ground, panel, Color(hex: 0x1B2150), ground]
        case .tracker:
            return [ground, Color(hex: 0x16204A), panel, ground]
        case .tasbih:
            return [Color(hex: 0x060A1C), ground, panel]
        case .zakat:
            return [ground, Color(hex: 0x12264A), panel, ground]
        case .calendar:
            return [ground, Color(hex: 0x141C48), Color(hex: 0x1E1F4C), ground]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

/// How strong a glass card is: a dark tinted pane or a lighter frosted one.
enum MoreGlassTone {
    case dark
    case light
}

private struct MoreGlassModifier: ViewModifier {
    let tone: MoreGlassTone
    let cornerRadius: CGFloat

    private static let panel = Color(hex: FSSkin.mihrab.palette.panel)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background(
                shape.fill(tone == .dark ? Self.panel.opacity(0.62) : Color.white.opacity(0.1))
                    .shadow(color: Color(hex: 0x05040F, opacity: 0.22), radius: 8, y: 4)
            )
            .overlay(
                // A thin gold line, a little brighter along the top edge.
                shape.strokeBorder(
                    LinearGradient(
                        colors: tone == .dark
                            ? [MorePalette.gold.opacity(0.5), MorePalette.gold.opacity(0.24)]
                            : [MorePalette.gold.opacity(0.46), Color.white.opacity(0.14)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            )
    }
}

/// A still scatter of faint stars over the top of a More sky, from a stable hash.
private struct MoreStarDust: View {
    private static let count = 70

    var body: some View {
        Canvas { context, size in
            for index in 0..<Self.count {
                let x = MotionWave.hash(index, salt: 31)
                let y = MotionWave.hash(index, salt: 32) * 0.55
                let fade = 1 - y / 0.55
                let radius = CGFloat(0.5 + 0.9 * MotionWave.hash(index, salt: 33))
                let center = CGPoint(x: CGFloat(x) * size.width, y: CGFloat(y) * size.height)
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(.white.opacity(0.55 * fade))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// A semi-transparent glass card with a thin light border.
    func moreGlass(_ tone: MoreGlassTone = .light, cornerRadius: CGFloat = 24) -> some View {
        modifier(MoreGlassModifier(tone: tone, cornerRadius: cornerRadius))
    }

    /// Paints a More night sky behind the view, edge to edge.
    func moreSkyBackground(_ sky: MoreSky) -> some View {
        background(
            ZStack {
                sky.gradient
                FSStarPattern(color: MorePalette.gold.opacity(0.05))
                MoreStarDust()
            }
            .ignoresSafeArea()
        )
    }
}

/// The large screen title used across the More screens, in the Mihrab display font.
struct MoreScreenTitle: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(text)
            .font(FSFont.display(.mihrab, size: 40, relativeTo: .largeTitle))
            .foregroundStyle(Color(hex: FSSkin.mihrab.palette.text))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }
}

/// A small upper-case caption, as in "CURRENT STREAK".
struct MoreCaption: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.heavy))
            .tracking(2)
            .foregroundStyle(MorePalette.secondaryText)
    }
}
