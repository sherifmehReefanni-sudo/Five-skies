import SwiftUI

/// Duas from the Quran (docs/LEARN_LISTEN_PLAN.md section 6; keys chosen by FABLE, Nov 28, 2026).
/// A manifest of verse keys and plain English titles only. The Arabic is the bundled Tanzil text
/// and the meaning is the user's chosen translation, always the whole ayah. On the scholar sheet
/// (docs/SCHOLAR_REVIEW.md, section C) before outside testers.
enum QuranDuas {
    struct Entry: Identifiable, Equatable, Sendable {
        let range: AyahRange
        let title: String
        var id: AyahRange { range }
        var ref: AyahRef { range.start }
    }

    struct Group: Identifiable, Equatable, Sendable {
        let title: String
        let entries: [Entry]
        var id: String { title }
    }

    private static func dua(_ sura: Int, _ first: Int, _ last: Int? = nil, _ title: String) -> Entry {
        Entry(range: AyahRange(sura: sura, first: first, last: last), title: title)
    }

    /// FABLE's lists (Nov 28, 2026): keys checked against the bundled text, titles in FABLE's words.
    static let groups: [Group] = [
        Group(title: "Forgiveness", entries: [
            dua(7, 23, nil, "Asking forgiveness"),
            dua(23, 118, nil, "For forgiveness and mercy"),
            dua(3, 16, nil, "Forgive our sins"),
            dua(3, 147, nil, "Forgiveness and firm footing"),
            dua(2, 286, nil, "For ease and pardon"),
            dua(59, 10, nil, "For those who came before us"),
        ]),
        Group(title: "Guidance", entries: [
            dua(3, 8, nil, "Keep our hearts firm"),
            dua(18, 10, nil, "For mercy and right guidance"),
            dua(17, 80, nil, "A good way in and a good way out"),
        ]),
        Group(title: "Knowledge and ease", entries: [
            dua(20, 114, nil, "For more knowledge"),
            dua(20, 25, 28, "For an open heart and easy speech"),
            dua(26, 83, 85, "For wisdom and good company"),
        ]),
        Group(title: "Hardship", entries: [
            dua(21, 83, nil, "In illness"),
            dua(21, 87, nil, "In distress"),
            dua(2, 250, nil, "For patience"),
            dua(3, 173, nil, "Relying on Allah"),
        ]),
        Group(title: "Family", entries: [
            dua(14, 40, nil, "To keep up the prayer, me and my children"),
            dua(14, 41, nil, "For me, my parents and the believers"),
            dua(21, 89, nil, "Not to be left alone"),
            dua(25, 74, nil, "For spouse and children"),
            dua(17, 24, nil, "For parents"),
        ]),
        Group(title: "Gratitude and acceptance", entries: [
            dua(27, 19, nil, "To be grateful"),
            dua(2, 127, nil, "Accept this from us"),
            dua(2, 201, nil, "Good in this life and the next"),
            dua(28, 24, nil, "For provision"),
        ]),
        Group(title: "Protection", entries: [
            dua(23, 97, 98, "From the whispers of devils"),
            dua(25, 65, nil, "From the Fire"),
        ]),
    ]

    static var entries: [Entry] { groups.flatMap(\.entries) }

    static let intro = "Whole ayahs from the Quran. The meaning is from your chosen translation."
}

struct QuranDuasView: View {
    let data: QuranData
    let onOpen: (QuranReaderTarget) -> Void

    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation
    @ScaledMetric(relativeTo: .title) private var arabicSize: CGFloat = 26

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Duas from the Quran", identifier: "quranDuasTitle")
                Text(QuranDuas.intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)

                AyahAidsNotice()

                ForEach(QuranDuas.groups) { group in
                    MoreCaption(text: group.title)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(group.entries) { entry in
                        if entry.range.isValid(in: data), let sura = data.sura(entry.range.sura) {
                            card(entry: entry, sura: sura, index: Self.index(of: entry))
                        }
                    }
                }

                AyahAidsCredits()
                    .padding(.top, 4)
                if !translations.isConnected {
                    Text("Translations are coming soon.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                        .accessibilityIdentifier("quranDuasNoTranslation")
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("quranDuas")
        .task {
            // Reef, Nov 28: duas show the meaning and the transliteration. Only what is missing
            // is downloaded; the Reading sheet switches are left as the user set them (D1).
            await translations.fillMissingReadingAids()
        }
    }

    static func index(of entry: QuranDuas.Entry) -> Int {
        QuranDuas.entries.firstIndex(of: entry) ?? 0
    }

    private func card(entry: QuranDuas.Entry, sura: Sura, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.title)
                    .font(.headline.weight(.heavy))
                Spacer(minLength: 8)
                Text(verbatim: "\(sura.transliteratedName) \(entry.range.reference)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
            }

            ForEach(entry.range.refs, id: \.self) { ref in
                if let ayah = data.ayah(ref) {
                    ayahBlock(ayah, showsNumber: entry.range.first != entry.range.last)
                }
            }

            Button {
                onOpen(QuranReaderTarget(sura: entry.ref.sura, aya: entry.ref.aya))
            } label: {
                Label("Open in the Quran", systemImage: "book")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .moreGlass(.light, cornerRadius: FSRadius.medium)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("quranDuaOpen-\(index)")

            // The voice reads only the translation, never the Arabic or the transliteration.
            ListenMoreButton(
                title: "Listen to the meaning",
                identifier: "listen-quranDuas-\(index)",
                source: ListenMoreText.meaningSourceID(screen: "quranDuas", range: entry.range),
                segments: meaningSegments(for: entry.range)
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quranDua-\(index)")
    }

    /// The chosen English translation's text for the ayahs of a dua, in order.
    /// Empty, so the button hides, when the meaning is off or not on the device.
    private func meaningSegments(for range: AyahRange) -> [NarrationSegment] {
        ListenMoreText.meaningSegments(
            range: range,
            showsTranslation: showsTranslation,
            isEnglish: TranslationText.isEnglish(translations.loaded?.summary.languageName),
            text: { translations.text(for: $0.sura, aya: $0.aya) }
        )
    }

    /// One whole ayah as stored, then its transliteration and meaning (shared view).
    private func ayahBlock(_ ayah: Ayah, showsNumber: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsNumber {
                Text(verbatim: "Ayah \(ayah.number)")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText.opacity(0.8))
            }
            QuranAyahWithAids(ayah: ayah, arabicSize: arabicSize)
        }
    }
}
