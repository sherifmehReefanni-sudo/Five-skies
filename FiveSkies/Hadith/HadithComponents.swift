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
                .tint(FSColor.text)
            Text("Loading")
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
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
                .foregroundStyle(FSColor.text)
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
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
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
                .foregroundStyle(FSColor.accentSmallText)
                .accessibilityHidden(true)
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Hadith text from sunnah.com, rendered with `HadithMarkup`: paragraphs, bold and italic, nothing removed.
/// Hisn al-Muslim blocks get their style (Fable, Dec 1): a transliteration in italics under a small
/// "Transliteration" caption, a translation in the normal style under "Translation", the reference small
/// and dim, and the Arabic instructions smaller than the Arabic text. The words are never changed.
/// The Arabic side reads right to left and VoiceOver speaks it with an Arabic voice.
struct HadithMarkupText: View {
    let html: String
    var font: Font = .body
    var lineSpacing: CGFloat = 6
    var isArabic = false
    /// For the reference line and the Arabic instructions: smaller than `font`.
    var smallFont: Font = .footnote

    var body: some View {
        let paragraphs = HadithMarkup.paragraphs(html)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                let previousRole: HadithBlockRole? = index > 0 ? paragraphs[index - 1].role : nil
                block(paragraph, showsCaption: previousRole != paragraph.role)
            }
        }
        .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
    }

    private func block(_ paragraph: HadithParagraph, showsCaption: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsCaption, let caption = paragraph.role.caption {
                Text(verbatim: caption)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityAddTraits(.isHeader)
            }
            if isArabic {
                paragraphText(paragraph)
                    .hadithArabicSpeech(paragraph.plainText)
            } else {
                paragraphText(paragraph)
            }
        }
    }

    private func paragraphText(_ paragraph: HadithParagraph) -> some View {
        styledText(paragraph)
            .lineSpacing(lineSpacing)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func styledText(_ paragraph: HadithParagraph) -> Text {
        let text = Text(paragraph.styled)
        switch paragraph.role {
        case .body, .translation:
            return text.font(font)
        case .transliteration:
            return text.font(font).italic()
        case .reference:
            return text.font(smallFont).foregroundStyle(FSColor.secondary)
        case .arabicInstructions:
            return text.font(smallFont)
        }
    }
}

extension View {
    /// Speaks this text with an Arabic voice. Pass the string the view draws; the drawing is unchanged.
    /// Two marks on purpose: the language on the spoken label, and the locale around the text,
    /// which is the one reported to switch the VoiceOver voice for a SwiftUI `Text`.
    func hadithArabicSpeech(_ text: String) -> some View {
        arabicSpeech(text)
            .environment(\.locale, Locale(identifier: ArabicSpeech.languageIdentifier))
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
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(identifier)
        } else {
            Text(HadithCopy.fromSunnah)
                .font(.footnote.weight(.heavy))
                .foregroundStyle(FSColor.secondary)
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
    /// A small dim line of our own under the detail, such as a book's hadith count.
    var footnote: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    if let detailLineLimit {
                        Text(verbatim: detail)
                            .font(.subheadline)
                            .foregroundStyle(FSColor.secondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(detailLineLimit)
                            .accessibilityHidden(true)
                    } else {
                        Text(verbatim: detail)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let footnote, !footnote.isEmpty {
                    Text(verbatim: footnote)
                        .font(.footnote)
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
    }
}

/// "Go to hadith number" for one collection: a field and an Open button. The number is sent as typed
/// (spaces around it removed); a shape sunnah.com never uses shows a short hint instead of opening.
/// Identifiers: "{prefix}Field-{collection}", "{prefix}Open-{collection}", "{prefix}Invalid-{collection}".
struct HadithGoToField: View {
    let collection: String
    let collectionTitle: String
    let identifierPrefix: String
    let onOpen: (String) -> Void

    @State private var text = ""
    @State private var invalid = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(HadithLibraryText.goToTitle)
                .font(.caption.weight(.heavy))
                .foregroundStyle(FSColor.secondary)
            HStack(spacing: 10) {
                TextField("Number", text: binding)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { open() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .moreGlass(.light, cornerRadius: FSRadius.small)
                    .accessibilityLabel(Text(verbatim: "Hadith number in \(collectionTitle)"))
                    .accessibilityIdentifier("\(identifierPrefix)Field-\(collection)")
                Button {
                    open()
                } label: {
                    Text("Open")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(MorePalette.goldGradient))
                }
                .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
                .disabled(trimmed.isEmpty)
                .accessibilityIdentifier("\(identifierPrefix)Open-\(collection)")
            }
            if invalid {
                Text(HadithError.invalidNumber.userMessage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifierPrefix)Invalid-\(collection)")
            }
        }
    }

    private var binding: Binding<String> {
        Binding(
            get: { text },
            set: { value in
                text = value
                invalid = false
            }
        )
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func open() {
        guard !trimmed.isEmpty else { return }
        guard let number = HadithLibraryText.goToNumber(text) else {
            invalid = true
            return
        }
        invalid = false
        onOpen(number)
    }
}

/// "Continue where you left off" with the reference under it. Opens that hadith by number.
struct HadithContinueRow: View {
    let reference: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "bookmark.circle")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(HadithLibraryText.continueTitle)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: reference)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .moreGlass(.light, cornerRadius: FSRadius.medium)
            .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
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
                        .tint(FSColor.text)
                }
                Text("Load more")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .moreGlass(.light, cornerRadius: FSRadius.medium)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isLoading)
        .accessibilityIdentifier(identifier)
    }
}

extension HadithParagraph {
    /// Bold and italic as inline presentation intents, and `sup` raised and small: the same
    /// characters in the same place (Fable, H14). Nothing is linked or moved.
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
