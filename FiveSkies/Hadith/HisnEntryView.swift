import SwiftUI

/// One Hisn al-Muslim entry in full (Fable, Dec 1): the chapter title as published, the Arabic body in
/// the plain system Arabic font (never the Quran font) with its instructions as their own smaller block,
/// then the English blocks in the order sent, then "As published by sunnah.com" and "From sunnah.com"
/// linking to the entry's page. No grade line (the API gives none), no audio, no read-aloud voice.
struct HisnEntryContent: View {
    let hadith: Hadith
    /// The chapter screen shows its title once at the top, so it hides the title on each entry.
    var showsChapterTitle = true
    /// Accessibility identifiers are `{prefix}Arabic`, `{prefix}English`, `{prefix}Credit`, `{prefix}SourceLink`.
    var identifierPrefix = "hisnEntry"

    @ScaledMetric(relativeTo: .title2) private var arabicSize: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var instructionsSize: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsChapterTitle, let title = HadithDetailView.plainTitle(hadith.english?.chapterTitle) {
                Text(verbatim: title)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(QuranPalette.gold)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("\(identifierPrefix)ChapterTitle")
            }

            VStack(alignment: .leading, spacing: 16) {
                if let arabic = hadith.arabic?.body, !arabic.isEmpty {
                    HadithMarkupText(
                        html: arabic,
                        font: .system(size: arabicSize),
                        lineSpacing: 10,
                        rightToLeft: true,
                        smallFont: .system(size: instructionsSize)
                    )
                    .foregroundStyle(QuranPalette.arabicText)
                    .quranSpeechLanguage("ar")
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: 20)
                    .accessibilityIdentifier("\(identifierPrefix)Arabic")
                }
                if let english = hadith.english?.body, !english.isEmpty {
                    HadithMarkupText(html: english)
                        .foregroundStyle(.white)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .moreGlass(.dark, cornerRadius: 20)
                        .accessibilityIdentifier("\(identifierPrefix)English")
                }
            }
            .textSelection(.enabled)

            Text(HadithCopy.credit(for: HisnCatalog.collection))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityIdentifier("\(identifierPrefix)Credit")

            HadithSourceLink(url: HisnChapters.pageURL(hadith), identifier: "\(identifierPrefix)SourceLink")
        }
    }
}
