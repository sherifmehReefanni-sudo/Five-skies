import SwiftUI

/// The colours inside a lantern: words and light on the dark, warm opening of a lesson.
enum HandsOnInk {
    static let cream = Color(hex: 0xFFF1DA)
    /// Supporting lines.
    static let soft = Color(hex: 0xF3DFC0)
    static let gold = Color(hex: 0xFFD48A)
    /// Text on cream or gold.
    static let onLight = Color(hex: 0x33180B)
    /// Light poured into a shape, top to bottom.
    static let lightTop = Color(hex: 0xFFF6DA)
    static let lightBottom = Color(hex: 0xFFAE4C)
    /// Quran text once its ayah is lit.
    static let litText = Color(hex: 0xFFF0CF)
}

/// The colours of the tiled niche around an ayah.
enum HandsOnTile {
    static let cobalt = Color(hex: 0x12399E)
    static let turquoise = Color(hex: 0x2BB3BD)
    static let red = Color(hex: 0xD9402B)
    static let insideTop = Color(hex: 0x0B1C5C)
    static let insideBottom = Color(hex: 0x1B4FB4)
}

/// What a hands-on lesson says: one line to do, one line to help.
struct HandsOnWords: View {
    let title: String
    let detail: String
    /// VoiceOver goes to the title when the lesson moves on.
    let focus: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: title)
                .fsDisplayFont(size: 25, relativeTo: .title2)
                .foregroundStyle(HandsOnInk.cream)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focus)
            Text(verbatim: detail)
                .font(.body)
                .foregroundStyle(HandsOnInk.soft)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

/// The one gold button under a hands-on lesson.
struct HandsOnButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(WorldButtonStyle(fill: HandsOnInk.gold, ink: HandsOnInk.onLight))
            .accessibilityIdentifier(identifier)
    }
}
