import SwiftUI

/// One Hisn al-Muslim chapter: its title as published, then every entry in full (`HisnEntryContent`)
/// with a save toggle each. Entries come from the book "1" hadiths route, 100 per page, matched by
/// `chapterId` (`HisnPaging`): never more than three pages, from the device copy after the first time.
struct HisnChapterView: View {
    let provider: any HadithProviding
    let chapter: HadithChapter
    /// Every chapter id in sunnah.com's order, to tell when a later chapter has started.
    let chapterOrder: [String]
    /// The collection title saved with a bookmark.
    let collectionTitle: String

    @State private var state: HadithLoadState<[Hadith]> = .loading
    @State private var saved: Set<String> = []
    @State private var request = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: HisnChapters.rowTitle(chapter))
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("hisnChapterTitle")

                switch state {
                case .loading:
                    HadithLoadingCard(identifier: "hisnChapterLoading")
                case .failed(let message):
                    HadithErrorCard(message: message, identifier: "hisnChapterError") {
                        request += 1
                    }
                case .loaded(let entries):
                    if entries.isEmpty {
                        HadithMessageCard(text: HisnCopy.noEntries, symbol: "book.closed", identifier: "hisnChapterEmpty")
                    } else {
                        // Hands-free: the English translation of each entry in order, start to end.
                        NarrationQueueButton(title: "Listen to this chapter", queueID: listenQueueID) {
                            NarrationQueue.shared.start(
                                id: listenQueueID,
                                items: NarrationQueueBuilder.hadithItems(entries, collectionTitle: collectionTitle, isHisn: true)
                            )
                        }
                    }
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                            entryCard(entry, index: index)
                        }
                    }
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hisnChapterScreen")
        .narrationQueueBar(for: listenQueueID)
        .sensoryFeedback(.selection, trigger: saved)
        .task(id: request) {
            await load()
        }
        .onDisappear {
            stopReading()
        }
    }

    /// Leaving the screen stops an entry being read on its own. The chapter queue is not touched.
    @MainActor
    private func stopReading() {
        guard case .loaded(let entries) = state else { return }
        for entry in entries {
            NarrationPlayer.shared.stop(ifSource: HisnEntryContent.narrationSource(entry))
        }
    }

    private var listenQueueID: String {
        NarrationQueueBuilder.hisnChapterQueueID(chapter: chapter.chapterId ?? "")
    }

    private func entryCard(_ entry: Hadith, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HisnEntryContent(
                hadith: entry,
                showsChapterTitle: false,
                identifierPrefix: "hisnEntry\(index)",
                stopsReadingOnDisappear: false
            )
            if let number = entry.hadithNumber, !number.isEmpty {
                saveButton(entry, number: number, index: index)
            }
        }
        .padding(.top, index == 0 ? 0 : 12)
    }

    private func saveButton(_ entry: Hadith, number: String, index: Int) -> some View {
        let isSaved = saved.contains(number)
        let labelText: String = isSaved ? "Saved" : "Save"
        let symbol: String = isSaved ? "bookmark.fill" : "bookmark"
        return Button {
            toggleSaved(entry, number: number)
        } label: {
            Label(labelText, systemImage: symbol)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.accentSmallText)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .moreGlass(.light, cornerRadius: 18)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
        .accessibilityLabel(Text(verbatim: isSaved ? "Remove from saved" : "Save"))
        .accessibilityIdentifier("hisnSave-\(index)")
    }

    private func toggleSaved(_ entry: Hadith, number: String) {
        let next = !saved.contains(number)
        provider.setSaved(next, hadith: entry, collection: HisnCatalog.collection, number: number, collectionTitle: collectionTitle)
        if provider.isSaved(collection: HisnCatalog.collection, number: number) {
            saved.insert(number)
        } else {
            saved.remove(number)
        }
    }

    @MainActor
    private func load() async {
        if case .loaded(let entries) = state {
            refreshSaved(entries)
            return
        }
        guard let chapterId = chapter.chapterId else {
            state = .loaded([])
            return
        }
        state = .loading
        let provider = provider
        do {
            let entries = try await HisnPaging.entries(chapterId: chapterId, order: chapterOrder) { page in
                try await provider.hadiths(collection: HisnCatalog.collection, book: HisnCatalog.contentBook, page: page)
            }
            guard !Task.isCancelled else { return }
            state = .loaded(entries)
            refreshSaved(entries)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }

    private func refreshSaved(_ entries: [Hadith]) {
        let numbers = entries.compactMap(\.hadithNumber).filter {
            provider.isSaved(collection: HisnCatalog.collection, number: $0)
        }
        saved = Set(numbers)
    }
}
