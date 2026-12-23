import SwiftUI

/// The banner shown while the content says `reviewed: false`.
struct StoriesDraftBanner: View {
    let identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(FSColor.onAccent)
                .accessibilityHidden(true)
            Text(StoriesGate.draftBanner)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.onAccent)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(FSColor.accent)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Lays chips out left to right and wraps them onto new lines.
struct StoriesFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = Self.rows(sizes: Self.sizes(subviews, width: width), width: width, spacing: spacing)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = Self.sizes(subviews, width: bounds.width)
        let rows = Self.rows(sizes: sizes, width: bounds.width, spacing: spacing)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for index in row.indices {
                let size = sizes[index]
                let width = min(size.width, bounds.width)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: size.height)
                )
                x += width + spacing
            }
            y += row.height + spacing
        }
    }

    /// Each chip at its own width, or measured again at the full line when it is wider than that,
    /// so a long chip at a large text size wraps and gets the height it needs.
    private static func sizes(_ subviews: Subviews, width: CGFloat) -> [CGSize] {
        subviews.map { subview in
            let natural = subview.sizeThatFits(.unspecified)
            guard natural.width > width else { return natural }
            return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
    }

    struct Row: Equatable {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// Pure row breaking: which item goes on which line for a given width.
    static func rows(sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for (index, size) in sizes.enumerated() {
            let itemWidth = min(size.width, width)
            let needed = current.indices.isEmpty ? itemWidth : current.width + spacing + itemWidth
            if !current.indices.isEmpty && needed > width {
                rows.append(current)
                current = Row()
                current.indices = [index]
                current.width = itemWidth
                current.height = size.height
            } else {
                current.indices.append(index)
                current.width = needed
                current.height = max(current.height, size.height)
            }
        }
        if !current.indices.isEmpty {
            rows.append(current)
        }
        return rows
    }
}

/// The look of one reference chip.
struct StoryChipLabel: View {
    let symbol: String
    let text: String
    var dimmed = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.footnote.weight(.heavy))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(dimmed ? FSColor.secondary : FSColor.accentSmallText)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(
            Capsule(style: .continuous)
                .fill(FSColor.panel.opacity(dimmed ? 0.5 : 1))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(FSColor.hairline.opacity(dimmed ? 0.6 : 1), lineWidth: 1)
        )
        .contentShape(Capsule(style: .continuous))
    }
}

/// The words on reference chips. Names and numbers only.
enum StoryRefText {
    /// "Al-Baqarah 2:30-39", or just "2:30-39" when the sura is not in the bundled text.
    static func quran(_ range: AyahRange, suraName: String?) -> String {
        if let suraName, !suraName.isEmpty {
            return "\(suraName) \(range.reference)"
        }
        return range.reference
    }

    /// "Sahih al-Bukhari 3326". A reference not yet checked against sunnah.com says so.
    static func hadith(collection: String, number: String, verified: Bool) -> String {
        let base = "\(HadithCatalog.fallbackTitle(collection)) \(number)"
        return verified ? base : "\(base) (to check)"
    }

    /// A reference the app cannot open, shown dim so the reviewer sees it.
    static func unusable(_ ref: StoryRef) -> String {
        switch ref.type {
        case StoryRef.quranType:
            let sura = ref.sura.map { String($0) } ?? "?"
            let first = ref.first.map { String($0) } ?? "?"
            if let last = ref.last, last != ref.first {
                return "Quran \(sura):\(first)-\(last) (cannot open)"
            }
            return "Quran \(sura):\(first) (cannot open)"
        case StoryRef.hadithType:
            return "\(ref.collection ?? "?") \(ref.number ?? "?") (cannot open)"
        default:
            return "Reference (cannot open)"
        }
    }
}

/// The reference chips under one paragraph. A Quran chip opens the passage in the app's reader;
/// a hadith chip opens the hadith screen by collection and number.
struct StoryRefChips: View {
    let refs: [StoryRef]
    let data: QuranData
    let hadithProvider: (any HadithProviding)?
    let onOpen: (QuranReaderTarget) -> Void
    let identifierPrefix: String

    var body: some View {
        StoriesFlowLayout(spacing: 8) {
            ForEach(Array(refs.enumerated()), id: \.offset) { index, ref in
                chip(ref)
                    .accessibilityIdentifier("\(identifierPrefix)-ref-\(index)")
            }
        }
    }

    @ViewBuilder
    private func chip(_ ref: StoryRef) -> some View {
        switch ref.target {
        case .some(.quran(let range)):
            if range.isValid(in: data) {
                let label = StoryRefText.quran(range, suraName: data.sura(range.sura)?.transliteratedName)
                Button {
                    onOpen(QuranReaderTarget(sura: range.sura, aya: range.first))
                } label: {
                    StoryChipLabel(symbol: "book", text: label)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Read \(label)"))
            } else {
                StoryChipLabel(symbol: "book", text: StoryRefText.unusable(ref), dimmed: true)
            }
        case .some(.hadith(let collection, let number, let verified)):
            let label = StoryRefText.hadith(collection: collection, number: number, verified: verified)
            if let hadithProvider {
                NavigationLink {
                    HadithDetailView(
                        provider: hadithProvider,
                        collection: collection,
                        collectionTitle: HadithCatalog.fallbackTitle(collection),
                        number: number
                    )
                    .miniPlayer()
                } label: {
                    StoryChipLabel(symbol: "book.closed", text: label)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Open \(label)"))
            } else {
                StoryChipLabel(symbol: "book.closed", text: label, dimmed: true)
            }
        case .none:
            StoryChipLabel(symbol: "questionmark.circle", text: StoryRefText.unusable(ref), dimmed: true)
        }
    }
}
