import SwiftUI
import UIKit

/// Colors shared by the More tab and its tools, and by many other screens. They follow the skin
/// through `FSColor`: Mihrab values in the dark appearance, Iznik values in the light one.
/// The names are kept from the time these screens were always dark:
/// `ink` is the text colour on a gold, accent or mint fill (page backgrounds use `FSColor.ground`),
/// `gold` is the accent, `mint` is the done colour.
enum MorePalette {
    static let ink = FSColor.onAccent
    static let gold = FSColor.accent
    /// The bright gold in Mihrab. In Iznik it is the accent itself, so fills stay cobalt under white text.
    static let goldLight = MoreTone.color(dark: FSSkin.mihrab.palette.accentBright, light: FSSkin.iznik.palette.accent)
    /// The done colour: mint on the night ground, deep turquoise on the light one.
    static let mint = MoreTone.color(dark: 0x8FF0C8, light: FSSkin.iznik.palette.accentSmallText)
    static let primaryText = FSColor.text
    static let secondaryText = FSColor.secondary

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Local helper for colours that need one value per appearance and have no `FSColor` token.
enum MoreTone {
    static func color(dark: UInt32, light: UInt32, darkOpacity: Double = 1, lightOpacity: Double = 1) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(Color(hex: light, opacity: lightOpacity))
                : UIColor(Color(hex: dark, opacity: darkOpacity))
        })
    }
}

/// The backgrounds behind each More screen: the skin ground with a little lift towards the panel
/// colour in the middle. In Mihrab each tool keeps its own night tone; in Iznik they are all the
/// light ground. Top and bottom end on the ground colour so the navigation bar and tab bar stay legible.
enum MoreSky {
    case more
    case tracker
    case tasbih
    case zakat
    case calendar

    private var colors: [Color] {
        let ground = FSColor.ground
        let panel = FSColor.panel
        let lightGround = FSSkin.iznik.palette.ground
        let lightPanel = FSSkin.iznik.palette.panel
        switch self {
        case .more:
            return [ground, panel, MoreTone.color(dark: 0x1B2150, light: lightPanel), ground]
        case .tracker:
            return [ground, MoreTone.color(dark: 0x16204A, light: lightPanel), panel, ground]
        case .tasbih:
            return [MoreTone.color(dark: 0x060A1C, light: lightGround), ground, panel]
        case .zakat:
            return [ground, MoreTone.color(dark: 0x12264A, light: lightPanel), panel, ground]
        case .calendar:
            return [
                ground,
                MoreTone.color(dark: 0x141C48, light: lightPanel),
                MoreTone.color(dark: 0x1E1F4C, light: lightPanel),
                ground
            ]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

/// How strong a card is: a quieter pane or the full panel colour.
enum MoreGlassTone {
    case dark
    case light
}

private struct MoreGlassModifier: ViewModifier {
    let tone: MoreGlassTone
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill = tone == .dark ? FSColor.panel.opacity(0.72) : FSColor.panel
        return content
            .background {
                if colorScheme == .dark {
                    // A dark shadow on the night ground cannot be seen, so none is drawn.
                    shape.fill(fill)
                } else {
                    shape.fsFill(fill, shadow: FSSkin.iznik.text.opacity(0.07), radius: 8, y: 4)
                }
            }
            .overlay(
                // A thin line in the skin's hairline colour.
                shape.strokeBorder(FSColor.hairline, lineWidth: 1)
            )
    }
}

/// A still scatter of faint stars over the top of a More sky, from a stable hash.
private struct MoreStarDust: View {
    private static let count = 70

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            // Stars belong to the night ground only; the light ground stays clean.
            guard colorScheme == .dark else { return }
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
    /// A card in the skin's panel colour with a hairline border.
    func moreGlass(_ tone: MoreGlassTone = .light, cornerRadius: CGFloat = 24) -> some View {
        modifier(MoreGlassModifier(tone: tone, cornerRadius: cornerRadius))
    }

    /// Paints the More background behind the view, edge to edge: night tones in Mihrab, light in Iznik.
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

/// The large screen title used across the More screens, in the skin's display font.
struct MoreScreenTitle: View {
    let text: String
    let identifier: String

    @Environment(\.fsSkin) private var skin

    var body: some View {
        Text(text)
            .font(FSFont.display(skin, size: 40, relativeTo: .largeTitle))
            .foregroundStyle(FSColor.text)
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
