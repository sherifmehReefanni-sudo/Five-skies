import SwiftUI

/// Loading, loaded or failed, for one screen's data.
enum HadithLoadState<Value> {
    case loading
    case loaded(Value)
    case failed(String)
}

/// The spinner card shown while a page loads.
struct HadithLoadingCard: View {
    let identifier: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(.white)
            Text("Loading")
                .font(.body.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// A calm message with a Try again button.
struct HadithErrorCard: View {
    let message: String
    let identifier: String
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(message)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifier)Message")
            Button(action: onRetry) {
                Text("Try again")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(MorePalette.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(MorePalette.goldGradient))
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
            .accessibilityIdentifier("\(identifier)Retry")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// A plain message card with an icon.
struct HadithMessageCard: View {
    let text: String
    let symbol: String
    let identifier: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(QuranPalette.gold)
                .accessibilityHidden(true)
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Hadith text from sunnah.com, rendered with `HadithMarkup`: paragraphs, bold and italic, nothing removed.
struct HadithMarkupText: View {
    let html: String
    var font: Font = .body
    var lineSpacing: CGFloat = 6
    var rightToLeft = false

    var body: some View {
        let paragraphs = HadithMarkup.paragraphs(html)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph.styled)
                    .font(font)
                    .lineSpacing(lineSpacing)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
    }
}

/// The "From sunnah.com" line, linking to the given page.
struct HadithSourceLink: View {
    let url: URL?
    let identifier: String

    var body: some View {
        if let url {
            Link(destination: url) {
                Label(HadithCopy.fromSunnah, systemImage: "arrow.up.right.square")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(QuranPalette.gold)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier(identifier)
        } else {
            Text(HadithCopy.fromSunnah)
                .font(.footnote.weight(.heavy))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// A list row card: a title, an optional line under it, and a chevron.
struct HadithRowLabel: View {
    let title: String
    let detail: String?
    /// When set, the detail is cut by the layout after this many lines (a preview); nil shows it whole.
    var detailLineLimit: Int? = nil

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    if let detailLineLimit {
                        Text(verbatim: detail)
                            .font(.subheadline)
                            .foregroundStyle(MorePalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .lineLimit(detailLineLimit)
                            .accessibilityHidden(true)
                    } else {
                        Text(verbatim: detail)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .moreGlass(.dark, cornerRadius: 22)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// A "Load more" button that asks for the next page only when tapped.
struct HadithLoadMoreButton: View {
    let isLoading: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                }
                Text("Load more")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .moreGlass(.light, cornerRadius: 18)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isLoading)
        .accessibilityIdentifier(identifier)
    }
}

extension HadithParagraph {
    /// `attributed` plus SwiftUI styling for `sup`: the same characters in the same place,
    /// raised and small (Fable, H14). Nothing is linked or moved.
    var styled: AttributedString {
        var result = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty {
                piece.inlinePresentationIntent = intent
            }
            if run.superscript {
                piece.font = .caption2
                piece.baselineOffset = 6
            }
            result.append(piece)
        }
        return result
    }
}
