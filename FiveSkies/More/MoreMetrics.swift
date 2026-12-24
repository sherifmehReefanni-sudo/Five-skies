import SwiftUI

/// The sizes More had before the shared scales. They pass on to `FSRadius` and `FSCardPadding`, so
/// there is one scale in the app. Use those in new code.
enum MoreMetrics {
    static let controlRadius = FSRadius.small
    static let cardRadius = FSRadius.medium
    static let panelRadius = FSRadius.large
    static let markRadius = FSRadius.mark
    static let cardPadding = FSCardPadding.regular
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
