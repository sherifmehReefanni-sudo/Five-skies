import SwiftUI

/// The quiet entry shown once in the surah reader's header and nowhere per ayah.
struct HadithTafsirEntryLabel: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "text.book.closed")
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.accentSmallText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: HadithTafsirCopy.entryTitle)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: HadithTafsirCopy.entryCaption)
                    .font(.caption.weight(.semibold))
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
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The hadith of Sahih al-Bukhari's Book of Tafsir listed under one surah: chapter titles as published,
/// then a row for each hadith that opens the usual hadith screen. Pages of the book are fetched only
/// when this screen opens, through the same provider and device copy as the other hadith screens.
struct HadithTafsirSurahView: View {
    let provider: any HadithProviding
    let surah: Int
    /// The surah's name from the app's own surah list, when the caller has it.
    let surahName: String?
    let collectionTitle: String

    @State private var state: HadithLoadState<Void> = .loading
    @State private var hadiths: [Hadith] = []
    /// Worked out once when the hadith arrive, not on every redraw.
    @State private var sections: [HadithSections.Section] = []
    @State private var hasLoaded = false
    @State private var request = 0

    init(provider: any HadithProviding, surah: Int, surahName: String?, collectionTitle: String? = nil) {
        self.provider = provider
        self.surah = surah
        self.surahName = surahName
        self.collectionTitle = collectionTitle ?? HadithCatalog.fallbackTitle(HadithTafsirSource.collection)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: surahName ?? HadithTafsirCopy.surahLabel(surah), identifier: "hadithTafsirTitle")
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: HadithTafsirCopy.entryTitle)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                    Text(verbatim: HadithTafsirCopy.entryCaption)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)

                switch state {
                case .loading:
                    HadithLoadingCard(identifier: "hadithTafsirLoading")
                case .failed(let message):
                    HadithErrorCard(message: message, identifier: "hadithTafsirError") {
                        request += 1
                    }
                case .loaded:
                    loadedContent
                }

                VStack(alignment: .leading, spacing: 4) {
                    HadithSourceLink(url: HadithTafsirCopy.bookURL ?? HadithLinks.site, identifier: "hadithTafsirCredit")
                    Text(verbatim: HadithTafsirCopy.grouping)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("hadithTafsirGrouping")
                }
                .padding(.top, 4)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithTafsirScreen")
        .narrationQueueBar(for: listenQueueID)
        .task(id: request) {
            await load()
        }
    }

    private var listenQueueID: String {
        NarrationQueueBuilder.tafsirQueueID(surah: surah)
    }

    @ViewBuilder
    private var loadedContent: some View {
        if sections.isEmpty {
            HadithMessageCard(text: HadithTafsirCopy.empty, symbol: "book.closed", identifier: "hadithTafsirEmpty")
        } else {
            // Hands-free: the English translation of each hadith listed here, in order.
            NarrationQueueButton(title: "Listen", queueID: listenQueueID) {
                NarrationQueue.shared.start(
                    id: listenQueueID,
                    items: NarrationQueueBuilder.hadithItems(hadiths, collectionTitle: collectionTitle, isHisn: false)
                )
            }
        }
        // Only the rows near the screen are built: the long surahs list hundreds.
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(sections) { section in
                if let title = section.title {
                    Text(verbatim: title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.top, section.id == 0 ? 8 : 10)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("hadithTafsirChapter-\(section.id)")
                }
                ForEach(Array(section.hadiths.enumerated()), id: \.offset) { offset, hadith in
                    hadithRow(hadith, index: section.firstIndex + offset)
                }
            }
        }
    }

    @ViewBuilder
    private func hadithRow(_ hadith: Hadith, index: Int) -> some View {
        if let number = hadith.hadithNumber {
            NavigationLink {
                HadithDetailView(
                    provider: provider,
                    collection: HadithTafsirSource.collection,
                    collectionTitle: collectionTitle,
                    hadith: hadith
                )
            } label: {
                HadithRowLabel(
                    title: "\(collectionTitle) \(number)",
                    detail: HadithBookView.preview(hadith),
                    detailLineLimit: 2
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithTafsirRow-\(index)")
        }
    }

    @MainActor
    private func load() async {
        guard !hasLoaded else {
            state = .loaded(())
            return
        }
        state = .loading
        // Made-up data keeps no map on the device.
        let indexStore: HadithTafsirIndexStore? = provider.keepsTafsirIndex ? HadithTafsirIndexStore() : nil
        let loader = HadithTafsirLoader(provider: provider, indexStore: indexStore)
        do {
            let found = try await loader.hadiths(forSurah: surah)
            guard !Task.isCancelled else { return }
            hadiths = found
            sections = HadithSections.make(hadiths: found, chapters: [])
            hasLoaded = true
            state = .loaded(())
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }
}

/// "Tafsir by surah" on the Hadith home: the app's own surah list; a surah opens its hadith list.
struct HadithTafsirPickerView: View {
    let provider: any HadithProviding
    let collectionTitle: String

    @EnvironmentObject private var quran: QuranStore

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: HadithTafsirCopy.homeTitle, identifier: "hadithTafsirPickerTitle")
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: HadithTafsirCopy.entryCaption)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                    Text(verbatim: HadithTafsirCopy.pickerHint)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)

                if let data = quran.data {
                    ForEach(data.suras) { sura in
                        NavigationLink {
                            HadithTafsirSurahView(
                                provider: provider,
                                surah: sura.number,
                                surahName: sura.transliteratedName,
                                collectionTitle: collectionTitle
                            )
                        } label: {
                            HadithRowLabel(
                                title: "\(sura.number). \(sura.transliteratedName)",
                                detail: sura.englishName
                            )
                        }
                        .buttonStyle(PressScaleButtonStyle())
                        .accessibilityIdentifier("hadithTafsirSurah-\(sura.number)")
                    }
                } else {
                    HadithLoadingCard(identifier: "hadithTafsirPickerLoading")
                }

                VStack(alignment: .leading, spacing: 4) {
                    HadithSourceLink(url: HadithTafsirCopy.bookURL ?? HadithLinks.site, identifier: "hadithTafsirPickerCredit")
                    Text(verbatim: HadithTafsirCopy.grouping)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 4)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithTafsirPicker")
    }
}
