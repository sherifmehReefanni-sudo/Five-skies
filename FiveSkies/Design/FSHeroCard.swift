import SwiftUI

/// What a hero offers. With `perform` it is a real button. Without, the whole card is the label of a
/// NavigationLink or Button and this only draws the cue.
struct FSHeroAction {
    let title: String
    var symbol: String?
    var identifier: String?
    var perform: (() -> Void)?

    init(_ title: String, symbol: String? = nil, identifier: String? = nil, perform: (() -> Void)? = nil) {
        self.title = title
        self.symbol = symbol
        self.identifier = identifier
        self.perform = perform
    }
}

/// The one big card of a screen: what matters now, in big words under a far horizon. One per screen,
/// at the top. `detail` is a place for marks of its own (a ring, checks) between the words and the
/// action; they take the hero's colours by themselves, and plain text in it is already light.
struct FSHeroCard<Detail: View>: View {
    private let title: String
    private let line: String?
    private let titleSize: CGFloat
    private let identifier: String?
    private let action: FSHeroAction?
    private let detail: Detail

    /// `identifier` goes on the words, which VoiceOver reads as one.
    init(
        title: String,
        line: String? = nil,
        titleSize: CGFloat = 30,
        identifier: String? = nil,
        action: FSHeroAction? = nil,
        @ViewBuilder detail: () -> Detail
    ) {
        self.title = title
        self.line = line
        self.titleSize = titleSize
        self.identifier = identifier
        self.action = action
        self.detail = detail()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
        VStack(alignment: .leading, spacing: 16) {
            words
            detail
                .environment(\.fsIsOnHero, true)
            if let action {
                button(action)
            }
        }
        .foregroundStyle(FSColor.heroText)
        .padding(FSCardPadding.roomy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FSHeroGround() }
        .clipShape(shape)
        .contentShape(shape)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .fsDisplayFont(size: titleSize, relativeTo: .title)
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            if let line {
                Text(verbatim: line)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.heroSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .fsIdentifier(identifier)
    }

    @ViewBuilder
    private func button(_ action: FSHeroAction) -> some View {
        if let perform = action.perform {
            Button(action: perform) { cue(action) }
                .buttonStyle(PressScaleButtonStyle())
                .fsIdentifier(action.identifier)
        } else {
            cue(action)
        }
    }

    private func cue(_ action: FSHeroAction) -> some View {
        HStack(spacing: 8) {
            if let symbol = action.symbol {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
            }
            Text(verbatim: action.title)
                .multilineTextAlignment(.leading)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(FSColor.onHeroMark)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(FSColor.heroMark))
        .contentShape(Rectangle())
    }
}

extension FSHeroCard where Detail == EmptyView {
    /// A hero of words and an action.
    init(
        title: String,
        line: String? = nil,
        titleSize: CGFloat = 30,
        identifier: String? = nil,
        action: FSHeroAction? = nil
    ) {
        self.init(title: title, line: line, titleSize: titleSize, identifier: identifier, action: action) { EmptyView() }
    }
}

/// The ground of a hero: two tones and one far horizon near its foot. Still, so it is drawn once.
private struct FSHeroGround: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [FSColor.heroTop, FSColor.heroBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            FSHeroHorizon()
                .fill(FSColor.heroLine)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Everything under a horizon that stands at three quarters of the height, highest in the middle.
private struct FSHeroHorizon: Shape {
    func path(in rect: CGRect) -> Path {
        let side = rect.minY + rect.height * 0.86
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: side))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: side),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.62)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

#if DEBUG
struct FSHeroCard_Previews: PreviewProvider {
    static var previews: some View {
        FSHeroCard(
            title: "A short title",
            line: "One line that says why.",
            action: FSHeroAction("Continue", symbol: "play.fill")
        )
        .padding(16)
        .fsGround()
        .environment(\.fsSkin, .iznik)
    }
}
#endif
