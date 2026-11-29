import SwiftUI

/// The reading aids under an ayah (FABLE R1, Nov 28): its transliteration, then its meaning, as
/// Quran Foundation gives them. The one shared place every screen uses, so no screen shows the
/// Arabic alone. Each line follows its switch in the Reading sheet, so the user can still turn
/// them off. Credits go once per screen with `AyahAidsCredits`.
struct AyahAidsView: View {
    let sura: Int
    let ayah: Int
    /// Previews may shorten the drawing (never the string), like the Arabic above them.
    var lineLimit: Int? = nil

    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let line = translations.transliteration(for: sura, aya: ayah) {
                AyahTransliterationText(text: line)
                    .lineLimit(lineLimit)
            }
            if showsTranslation, let meaning = translations.text(for: sura, aya: ayah) {
                AyahTranslationText(text: meaning)
                    .lineLimit(lineLimit)
            } else if showsTranslation, translations.isDownloadingAny {
                Text("Downloading the meaning")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
            }
        }
    }
}

/// An ayah's stored Arabic, whole, then its aids. For screens other than the reader, which
/// draws its own Arabic for follow-along and uses `AyahAidsView` under it.
struct QuranAyahWithAids: View {
    let ayah: Ayah
    var arabicSize: CGFloat = 26
    var lineLimit: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: ayah.displayText)
                .font(QuranPalette.arabicFont(size: arabicSize))
                .lineSpacing(arabicSize * 0.5)
                .foregroundStyle(QuranPalette.arabicText)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: lineLimit == nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
                .quranSpeechLanguage("ar")
            AyahAidsView(sura: ayah.sura, ayah: ayah.number, lineLimit: lineLimit)
        }
    }
}

/// The credit lines for the aids shown on a screen.
struct AyahAidsCredits: View {
    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation

    var body: some View {
        VStack(spacing: 6) {
            TransliterationAttributionFooter()
            if showsTranslation, let loaded = translations.loaded {
                TranslationAttributionFooter(summary: loaded.summary, needsRefresh: translations.needsRefresh(loaded.summary))
            }
        }
        .frame(maxWidth: .infinity)
    }
}
