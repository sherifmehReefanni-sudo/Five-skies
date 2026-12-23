import SwiftUI

/// The one card surface: the panel colour and a hairline edge. No shadow and no blur, so a list of
/// them costs nothing to scroll. It follows the window's light or dark setting, not the skin value,
/// so it is also right on a sheet that is always dark.
private struct FSPanelModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background(shape.fill(FSColor.panel))
            .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The page behind a screen: the ground colour with a little of the panel colour at the top.
/// No pattern: ornament belongs on heroes and at edges, not behind reading text.
private struct FSGroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            LinearGradient(
                stops: [
                    Gradient.Stop(color: FSColor.panel, location: 0),
                    Gradient.Stop(color: FSColor.ground, location: 0.35)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}

private struct FSEyebrowModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.caption.weight(.semibold))
            .tracking(1.6)
            .textCase(.uppercase)
            .foregroundStyle(FSColor.accentSmallText)
    }
}

/// The title above a group of rows or a section of a screen, in the display font.
struct FSGroupTitle: View {
    private let text: String
    private let identifier: String?

    init(_ text: String, identifier: String? = nil) {
        self.text = text
        self.identifier = identifier
    }

    var body: some View {
        Text(verbatim: text)
            .fsDisplayFont(size: 22, relativeTo: .title3)
            .foregroundStyle(FSColor.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .fsIdentifier(identifier)
    }
}

/// A one point line in the skin's hairline colour.
struct FSHairline: View {
    var body: some View {
        Rectangle()
            .fill(FSColor.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// The earlier name of `FSGroupTitle`, kept until every screen has moved over. Same look.
struct FSSectionHeader: View {
    let title: String

    var body: some View {
        FSGroupTitle(title)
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

    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(FSColor.onAccent)
            .padding(.horizontal, FSCardPadding.roomy)
            .frame(minHeight: 44)
            .background(Capsule().fill(FSColor.accent))
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(motionEnabled && isPressed ? 0.96 : 1)
            .animation(motionEnabled ? .spring(response: 0.3, dampingFraction: 0.6) : nil, value: isPressed)
    }
}

extension View {
    /// The panel surface behind a view, without padding. `fsCard` is this plus padding and a clip.
    func fsPanel(cornerRadius: CGFloat = FSRadius.medium) -> some View {
        modifier(FSPanelModifier(cornerRadius: cornerRadius))
    }

    /// The shared card: the skin's panel colour, a hairline edge and one of the three radii.
    func fsCard(padding: CGFloat = FSCardPadding.regular, cornerRadius: CGFloat = FSRadius.medium) -> some View {
        self
            .padding(padding)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .fsPanel(cornerRadius: cornerRadius)
    }

    /// The page behind a screen, edge to edge. Put it on the ScrollView or List of the screen.
    func fsGround() -> some View {
        modifier(FSGroundModifier())
    }

    /// Small spaced capitals for the line above a title inside a card. For the title of a section use
    /// `FSGroupTitle` or `FSRowGroup(title:)`.
    func fsEyebrow() -> some View {
        modifier(FSEyebrowModifier())
    }

    /// The earlier use of `fsEyebrow` as a section title, kept until every screen has moved over.
    func fsSectionHeader() -> some View {
        fsEyebrow().accessibilityAddTraits(.isHeader)
    }

    /// The gentle entrance from the motion kit: fade in while rising 16 points.
    /// With Reduce Motion or the still screenshot mode the view is simply in place.
    func fsRise(revealed: Bool, delay: Double = 0) -> some View {
        riseIn(revealed: revealed, delay: delay, distance: 16, duration: 0.7)
    }

    /// An accessibility identifier when there is one, and nothing otherwise.
    @ViewBuilder
    func fsIdentifier(_ identifier: String?) -> some View {
        if let identifier {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
