import SwiftUI

/// The drawing on a hero. All of it is line work from `FSArt`, cropped by the card's edge.
enum FSHeroArt: String, CaseIterable, Identifiable {
    /// A large rosette rising over the top corner.
    case star
    /// Arches one inside another, standing at the trailing side.
    case arch
    /// A band of stars along the foot.
    case band
    /// Stars and crosses over the trailing half.
    case lattice
    /// A lantern hanging from the top edge.
    case lantern

    var id: String { rawValue }
}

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

/// The one big card of a screen: what matters now, on a drawn ground. One per screen, at the top.
/// `detail` is a place for marks of its own (a ring, checks, arches) between the words and the
/// action; they take the hero's colours by themselves, and plain text in it is already light.
struct FSHeroCard<Detail: View>: View {
    private let art: FSHeroArt
    private let eyebrow: String?
    private let title: String
    private let line: String?
    private let action: FSHeroAction?
    private let detail: Detail

    init(
        art: FSHeroArt,
        eyebrow: String? = nil,
        title: String,
        line: String? = nil,
        action: FSHeroAction? = nil,
        @ViewBuilder detail: () -> Detail
    ) {
        self.art = art
        self.eyebrow = eyebrow
        self.title = title
        self.line = line
        self.action = action
        self.detail = detail()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
        VStack(alignment: .leading, spacing: 18) {
            words
            detail
                .environment(\.fsIsOnHero, true)
            if let action {
                button(action)
            }
        }
        .foregroundStyle(FSColor.heroText)
        .padding(FSCardPadding.roomy)
        // Room for the band, so it never runs behind the words.
        .padding(.bottom, art == .band ? FSHeroGround.bandHeight : 0)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
        .background { FSHeroGround(art: art) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(FSColor.heroLine, lineWidth: 1).allowsHitTesting(false))
        .contentShape(shape)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let eyebrow {
                Text(verbatim: eyebrow)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FSColor.heroSecondary)
            }
            Text(verbatim: title)
                .fsDisplayFont(size: 30, relativeTo: .title)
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
    /// A hero of words, art and an action.
    init(
        art: FSHeroArt,
        eyebrow: String? = nil,
        title: String,
        line: String? = nil,
        action: FSHeroAction? = nil
    ) {
        self.init(art: art, eyebrow: eyebrow, title: title, line: line, action: action) { EmptyView() }
    }
}

/// The painted ground of a hero: a two tone field and one drawing. Still, so it is drawn once.
struct FSHeroGround: View {
    static let bandHeight: CGFloat = 26

    let art: FSHeroArt

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [FSColor.heroTop, FSColor.heroBottom],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
            // Filled layers above the gradient so that each drawing is placed inside the card's own size.
            Color.clear.overlay(alignment: alignment) { drawing }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var alignment: Alignment {
        switch art {
        case .star, .lantern: return .topTrailing
        case .arch: return .bottomTrailing
        case .band: return .bottom
        case .lattice: return .trailing
        }
    }

    @ViewBuilder
    private var drawing: some View {
        switch art {
        case .star:
            FSArt.Rosette(folds: 16)
                .stroke(FSColor.heroLine, lineWidth: 1)
                .frame(width: 196, height: 196)
                .offset(x: 62, y: -70)
        case .arch:
            FSArt.Niche(arches: 4)
                .stroke(FSColor.heroLine, lineWidth: 1.2)
                .frame(width: 150, height: 190)
                .offset(x: 10, y: 24)
        case .band:
            FSArt.Band()
                .stroke(FSColor.heroLine, lineWidth: 1)
                .frame(height: Self.bandHeight)
        case .lattice:
            FSArt.Lattice(cell: 48)
                .stroke(FSColor.heroLine, lineWidth: 1)
                .frame(width: 192)
                .offset(x: 24)
        case .lantern:
            FSLantern()
                .stroke(FSColor.heroLine, lineWidth: 1.2)
                .frame(width: 62, height: 150)
                .offset(x: -26, y: -8)
        }
    }
}

#if DEBUG
struct FSHeroCard_Previews: PreviewProvider {
    static var previews: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(FSHeroArt.allCases) { art in
                    FSHeroCard(
                        art: art,
                        eyebrow: "Next step",
                        title: "A short title",
                        line: "One line that says why.",
                        action: FSHeroAction("Continue", symbol: "play.fill")
                    )
                }
            }
            .padding(16)
        }
        .fsGround()
        .environment(\.fsSkin, .iznik)
    }
}
#endif
