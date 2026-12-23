import SwiftUI

/// The one title of a screen: the display font, the same size and place on every root and every
/// pushed screen. It is the first thing in the scroll content. Pair it with `.fsScreenTitle(_:)` on
/// the ScrollView, which keeps the name in the navigation bar once this has scrolled away.
struct FSScreenTitle: View {
    static let size: CGFloat = 40

    private let text: String
    private let line: String?
    private let identifier: String?

    /// `line` is one short sentence under the title, when the screen needs it.
    init(_ text: String, line: String? = nil, identifier: String? = nil) {
        self.text = text
        self.line = line
        self.identifier = identifier
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: text)
                .fsDisplayFont(size: Self.size, relativeTo: .largeTitle)
                .foregroundStyle(FSColor.text)
                // Larger than this and a single long word would no longer fit the screen.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .fsIdentifier(identifier)
            if let line {
                Text(verbatim: line)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Whether the bar shows the screen's name. Pure, so it is unit tested.
enum FSScreenTitleRule {
    /// How far the content scrolls before the title has gone under the bar.
    static let revealDistance: CGFloat = 46

    static func isPast(offset: CGFloat, topInset: CGFloat) -> Bool {
        offset + topInset > revealDistance
    }
}

private struct FSScreenTitleBar: ViewModifier {
    let text: String

    @State private var isPast = false
    @Environment(\.motionEnabled) private var motionEnabled

    // Written out because the private @State above would make the memberwise init private.
    init(text: String) {
        self.text = text
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                FSScreenTitleRule.isPast(offset: geometry.contentOffset.y, topInset: geometry.contentInsets.top)
            } action: { _, now in
                isPast = now
            }
            .navigationTitle(Text(verbatim: text))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: text)
                        .fsDisplayFont(size: 20, relativeTo: .headline)
                        .foregroundStyle(FSColor.text)
                        .lineLimit(1)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .opacity(isPast ? 1 : 0)
                        .animation(motionEnabled ? .easeOut(duration: 0.2) : nil, value: isPast)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityHidden(!isPast)
                }
            }
    }
}

extension View {
    /// On the ScrollView whose content starts with an `FSScreenTitle`: the native bar, empty at the
    /// top, showing the name in the display font once the title has scrolled under it. Also names the
    /// screen for the back button and VoiceOver. Do not set a navigation title next to it.
    func fsScreenTitle(_ text: String) -> some View {
        modifier(FSScreenTitleBar(text: text))
    }
}

#if DEBUG
struct FSScreenTitle_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ScrollView {
                FSScreenTitle("Learn", line: "Small steps, at your own pace.")
                    .padding(.horizontal, 20)
                Color.clear.frame(height: 1200)
            }
            .fsGround()
            .fsScreenTitle("Learn")
        }
        .environment(\.fsSkin, .iznik)
    }
}
#endif
