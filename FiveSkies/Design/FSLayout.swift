import SwiftUI

/// Side by side at normal text sizes, one under another at the accessibility text sizes, where a
/// row would have to cut its words off. A `Spacer` inside works in both.
struct FSAdaptiveStack<Content: View>: View {
    private let alignment: VerticalAlignment
    private let spacing: CGFloat?
    private let stackedAlignment: HorizontalAlignment
    private let stackedSpacing: CGFloat?
    private let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    init(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
        stackedAlignment: HorizontalAlignment = .leading,
        stackedSpacing: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.stackedAlignment = stackedAlignment
        self.stackedSpacing = stackedSpacing ?? spacing
        self.content = content()
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: stackedAlignment, spacing: stackedSpacing) { content }
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

private struct FSOneLineModifier: ViewModifier {
    let scale: CGFloat

    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : scale)
    }
}

extension View {
    /// One line that may shrink to `scale` at normal text sizes, and as many lines as it needs at
    /// the accessibility sizes.
    func fsOneLine(minimumScale scale: CGFloat = 0.7) -> some View {
        modifier(FSOneLineModifier(scale: scale))
    }

    /// Text on a sky, with a soft night shadow behind the letters. The shadow is part of the text's
    /// own drawing, not an effect on the finished view, so it is not worked out again when only the
    /// sky behind it moves.
    func fsSkyText(_ color: Color = FSColor.onSky, shadow strength: Double = 0.5, radius: CGFloat = 6, y: CGFloat = 2) -> some View {
        foregroundStyle(
            color.shadow(.drop(color: Color(hex: 0x071433, opacity: strength), radius: radius, y: y))
        )
    }
}

extension Shape {
    /// Fills the shape with a drop shadow that belongs to the fill. Use this under a card in a
    /// scrolling list, never `.shadow` on the finished card: that one is worked out from everything
    /// in the card, again and again while it moves.
    func fsFill<Style: ShapeStyle>(_ style: Style, shadow color: Color, radius: CGFloat, y: CGFloat) -> some View {
        fill(style.shadow(.drop(color: color, radius: radius, y: y)))
    }
}

/// A soft line around a shape: three plain strokes, wide and faint to narrow and strong. It stands in
/// for a blurred stroke on cards in a list, where a blur would cost something on every row.
struct FSSoftOutline<Outline: Shape>: View {
    let shape: Outline
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            shape.stroke(color.opacity(0.16), lineWidth: lineWidth * 2.4)
            shape.stroke(color.opacity(0.24), lineWidth: lineWidth * 1.6)
            shape.stroke(color.opacity(0.4), lineWidth: lineWidth * 0.8)
        }
    }
}
