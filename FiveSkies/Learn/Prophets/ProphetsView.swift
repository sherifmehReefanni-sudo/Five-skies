import SwiftUI

/// Prophets in the Quran: one row per prophet, in Fable's order. A row opens the list of
/// passages; "Read" opens the reader at the first ayah of the passage. The only words we add
/// are names and references. Pushed inside the Learn tab's NavigationStack.
struct ProphetsView: View {
    let data: QuranData
    let onOpen: (QuranReaderTarget) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: ProphetsManifest.title, identifier: "prophetsTitle")
                Text(ProphetsManifest.intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)

                ForEach(Array(ProphetsManifest.entries.enumerated()), id: \.element.id) { index, entry in
                    NavigationLink {
                        ProphetDetailView(data: data, entry: entry, index: index, onOpen: onOpen)
                            .miniPlayer()
                    } label: {
                        ProphetRow(entry: entry)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("prophetRow-\(index)")
                }

                ProphetsFooter()
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("prophets")
    }
}

private struct ProphetRow: View {
    let entry: ProphetsManifest.Entry

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: entry.displayName)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: ProphetsManifest.passageCountText(entry.passages.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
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

/// One prophet's passages: the surah, the reference, how many ayahs, and the first ayah's
/// stored text as a preview. No narrative and no summaries.
struct ProphetDetailView: View {
    let data: QuranData
    let entry: ProphetsManifest.Entry
    let index: Int
    let onOpen: (QuranReaderTarget) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: entry.displayName, identifier: "prophetTitle-\(index)")
                Text(verbatim: ProphetsManifest.passageCountText(entry.passages.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .padding(.bottom, 4)

                AyahAidsNotice()

                ForEach(Array(entry.passages.enumerated()), id: \.element) { passageIndex, range in
                    if let sura = data.sura(range.sura), range.isValid(in: data) {
                        ProphetPassageCard(
                            range: range,
                            sura: sura,
                            firstAyah: data.ayah(range.start),
                            passageIndex: passageIndex,
                            onRead: { onOpen(QuranReaderTarget(sura: range.sura, aya: range.first)) }
                        )
                    }
                }

                AyahAidsCredits()
                ProphetsFooter()
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("prophet-\(index)")
    }
}

private struct ProphetPassageCard: View {
    let range: AyahRange
    let sura: Sura
    let firstAyah: Ayah?
    let passageIndex: Int
    let onRead: () -> Void

    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation
    @ScaledMetric(relativeTo: .title) private var arabicSize: CGFloat = 24

    /// The chosen English translation's text for the ayahs of this passage, in order.
    /// Empty, so the button hides, when the meaning is off or not on the device.
    private var meaningSegments: [NarrationSegment] {
        ListenMoreText.meaningSegments(
            range: range,
            showsTranslation: showsTranslation,
            isEnglish: TranslationText.isEnglish(translations.loaded?.summary.languageName),
            text: { translations.text(for: $0.sura, aya: $0.aya) }
        )
    }

    var body: some View {
        let label = "\(sura.transliteratedName) \(range.reference)"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label)
                    .font(.headline.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(verbatim: ProphetsManifest.ayahCountText(range.refs.count))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
            }

            if let firstAyah {
                // The first ayah's stored text, whole. lineLimit only shortens the drawing.
                QuranAyahWithAids(ayah: firstAyah, arabicSize: arabicSize, lineLimit: 2)
            }

            Button(action: onRead) {
                Label("Read", systemImage: "book")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .moreGlass(.light, cornerRadius: FSRadius.medium)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: "Read \(label)"))
            .accessibilityIdentifier("prophetPassage-\(passageIndex)")

            // The voice reads only the translation, never the Arabic or the transliteration.
            ListenMoreButton(
                title: "Listen to the meaning",
                identifier: "listen-prophets-\(passageIndex)",
                source: ListenMoreText.meaningSourceID(screen: "prophets", range: range),
                segments: meaningSegments
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("prophetPassageCard-\(passageIndex)")
    }
}

private struct ProphetsFooter: View {
    var body: some View {
        Text(ProphetsManifest.footer)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
            .accessibilityIdentifier("prophetsFooter")
    }
}
