import SwiftUI

/// The few sizes shared by the More tools, Listen, the tracker and goals.
/// Local for now, so a later round can point them at the design system in one place.
enum MoreMetrics {
    /// Small controls: chips, preset buttons, banners, day cells.
    static let controlRadius: CGFloat = 14
    /// Cards and tiles.
    static let cardRadius: CGFloat = 20
    /// Large panels: the headline card of a screen.
    static let panelRadius: CGFloat = 28
    /// Marks smaller than a control, such as legend swatches and chart bars. Not for cards.
    static let markRadius: CGFloat = 3
    /// Padding inside a card.
    static let cardPadding: CGFloat = 16
    /// Big numbers follow the user's text size up to here, so the cards around them still fit.
    static let bigNumberLimit = DynamicTypeSize.accessibility2
}

/// A system font at a size that follows the user's text size.
private struct MoreScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}

extension View {
    /// A big number or symbol at `size` points for the standard text size. It grows and shrinks
    /// with Dynamic Type and stops growing at `MoreMetrics.bigNumberLimit`.
    func moreScaledFont(size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle = .largeTitle) -> some View {
        modifier(MoreScaledFont(size: size, weight: weight, relativeTo: style))
            .dynamicTypeSize(...MoreMetrics.bigNumberLimit)
    }
}
