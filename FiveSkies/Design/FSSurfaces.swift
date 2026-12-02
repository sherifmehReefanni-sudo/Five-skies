import SwiftUI

private struct FSCardModifier: ViewModifier {
    let padding: CGFloat
    let cornerRadius: CGFloat

    @Environment(\.fsSkin) private var skin

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .padding(padding)
            .background(shape.fill(skin.panel))
            .overlay(shape.strokeBorder(skin.hairline, lineWidth: 1))
            .clipShape(shape)
    }
}

private struct FSSectionHeaderModifier: ViewModifier {
    @Environment(\.fsSkin) private var skin

    func body(content: Content) -> some View {
        content
            .font(.caption.weight(.bold))
            .tracking(2.5)
            .textCase(.uppercase)
            .foregroundStyle(skin.accentSmallText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A one point line in the skin's hairline colour.
struct FSHairline: View {
    @Environment(\.fsSkin) private var skin

    var body: some View {
        Rectangle()
            .fill(skin.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// A section header with a hairline running to the edge and a small diamond at its end.
struct FSSectionHeader: View {
    let title: String

    @Environment(\.fsSkin) private var skin

    var body: some View {
        HStack(spacing: 10) {
            Text(title).fsSectionHeader()
            FSHairline()
            Rectangle()
                .fill(skin.accentSmallText)
                .frame(width: 6, height: 6)
                .rotationEffect(.degrees(45))
                .accessibilityHidden(true)
        }
    }
}

/// A filled capsule button in the skin's accent, with the press feel used across the app.
struct FSAccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FSAccentButtonLabel(label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct FSAccentButtonLabel<Label: View>: View {
    let label: Label
    let isPressed: Bool

    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(skin.onAccent)
            .padding(.horizontal, FSCardPadding.roomy)
            .frame(minHeight: 44)
            .background(Capsule().fill(skin.accent))
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(motionEnabled && isPressed ? 0.96 : 1)
            .animation(motionEnabled ? .spring(response: 0.3, dampingFraction: 0.6) : nil, value: isPressed)
    }
}

extension View {
    /// The shared card: the skin's panel colour, a hairline edge and one of the three radii.
    func fsCard(padding: CGFloat = FSCardPadding.regular, cornerRadius: CGFloat = FSRadius.medium) -> some View {
        modifier(FSCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    /// Small spaced capitals in the skin's small text accent, for the line above a section.
    func fsSectionHeader() -> some View {
        modifier(FSSectionHeaderModifier())
    }

    /// The gentle entrance from the motion kit: fade in while rising 16 points.
    /// With Reduce Motion or the still screenshot mode the view is simply in place.
    func fsRise(revealed: Bool, delay: Double = 0) -> some View {
        riseIn(revealed: revealed, delay: delay, distance: 16, duration: 0.7)
    }
}
