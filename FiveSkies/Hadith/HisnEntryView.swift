import SwiftUI

/// One Hisn al-Muslim entry in full (Fable, Dec 1): the chapter title as published, the Arabic body in
/// the plain system Arabic font (never the Quran font) with its instructions as their own smaller block,
/// then the English blocks in the order sent, then "As published by sunnah.com" and "From sunnah.com"
/// linking to the entry's page. No grade line (the API gives none) and no recorded audio.
/// "Listen in English" (round D1) reads only the blocks sunnah.com marks as translation, with the
/// iPhone voice: never the Arabic, the transliteration or the reference line.
struct HisnEntryContent: View {
    let hadith: Hadith
    /// The chapter screen shows its title once at the top, so it hides the title on each entry.
    var showsChapterTitle = true
    /// Accessibility identifiers are `{prefix}Arabic`, `{prefix}English`, `{prefix}Credit`, `{prefix}SourceLink`.
    var identifierPrefix = "hisnEntry"
    /// False inside a lazy list, where the button also goes away when it is scrolled off:
    /// the list screen stops the reading itself when it closes.
    var stopsReadingOnDisappear = true

    @ScaledMetric(relativeTo: .title2) private var arabicSize: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var instructionsSize: CGFloat = 16

    static func narrationSource(_ hadith: Hadith) -> String {
        NarrationText.hadithSourceID(
            collection: HisnCatalog.collection,
            number: hadith.hadithNumber,
            urn: hadith.english?.urn
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsChapterTitle, let title = HadithDetailView.plainTitle(hadith.english?.chapterTitle) {
                Text(verbatim: title)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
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
                        isArabic: true,
                        smallFont: .system(size: instructionsSize)
                    )
                    .foregroundStyle(FSColor.arabic)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: 20)
                    .accessibilityIdentifier("\(identifierPrefix)Arabic")
                }
                if let english = hadith.english?.body, !english.isEmpty {
                    HadithMarkupText(html: english)
                        .foregroundStyle(FSColor.text)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .moreGlass(.dark, cornerRadius: 20)
                        .accessibilityIdentifier("\(identifierPrefix)English")
                }
            }
            .textSelection(.enabled)

            NarrationListenControl(
                title: "Listen in English",
                source: Self.narrationSource(hadith),
                segments: NarrationText.hadithSegments(englishHTML: hadith.english?.body, isHisn: true),
                stopsOnDisappear: stopsReadingOnDisappear
            )

            Text(HadithCopy.credit(for: HisnCatalog.collection))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityIdentifier("\(identifierPrefix)Credit")

            HadithSourceLink(url: HisnChapters.pageURL(hadith), identifier: "\(identifierPrefix)SourceLink")
        }
    }
}
