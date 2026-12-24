import SwiftUI

/// How tall the title of this screen is drawn, handed from the title to the bar. A plain object and
/// not state: it is only read while scrolling, so a new height draws nothing again.
final class FSTitleMeasure {
    var height: CGFloat = FSScreenTitleRule.usualHeight
}

private struct FSTitleMeasureKey: EnvironmentKey {
    static let defaultValue: FSTitleMeasure? = nil
}

extension EnvironmentValues {
    fileprivate var fsTitleMeasure: FSTitleMeasure? {
        get { self[FSTitleMeasureKey.self] }
        set { self[FSTitleMeasureKey.self] = newValue }
    }
}

/// The one title of a screen: the display font, the same size and place on every root and every
/// pushed screen. It is the first thing in the scroll content. Pair it with `.fsScreenTitle(_:)` on
/// the ScrollView, which keeps the name in the navigation bar once this has scrolled away.
struct FSScreenTitle: View {
    static let size: CGFloat = 40

    private let text: String
    private let line: String?
    private let identifier: String?

    @Environment(\.fsTitleMeasure) private var measure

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
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    measure?.height = height
                }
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
    /// One line at the usual text size, until the title has been measured.
    static let usualHeight: CGFloat = 50

    /// True once the last line of the title has gone under the bar, however many lines it has. The
    /// few points below the letters do not count.
    static func isPast(offset: CGFloat, topInset: CGFloat, titleHeight: CGFloat) -> Bool {
        offset + topInset > titleHeight - 6
    }
}

private struct FSScreenTitleBar: ViewModifier {
    let text: String
    let ink: Color

    @State private var isPast = false
    @State private var measure = FSTitleMeasure()
    @Environment(\.motionEnabled) private var motionEnabled

    // Written out because the private @State above would make the memberwise init private.
    init(text: String, ink: Color) {
        self.text = text
        self.ink = ink
    }

    func body(content: Content) -> some View {
        let measure = self.measure
        return content
            .environment(\.fsTitleMeasure, measure)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                FSScreenTitleRule.isPast(
                    offset: geometry.contentOffset.y,
                    topInset: geometry.contentInsets.top,
                    titleHeight: measure.height
                )
            } action: { _, now in
                isPast = now
            }
            .navigationTitle(Text(verbatim: text))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: text)
                        .fsDisplayFont(size: 20, relativeTo: .headline)
                        .foregroundStyle(ink)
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
    /// screen for the back button and VoiceOver. Do not set a navigation title next to it. `ink` is for
    /// a page that is a sky.
    func fsScreenTitle(_ text: String, ink: Color = FSColor.text) -> some View {
        modifier(FSScreenTitleBar(text: text, ink: ink))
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
