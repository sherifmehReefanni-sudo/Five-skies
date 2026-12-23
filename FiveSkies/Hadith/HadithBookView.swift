import SwiftUI

/// Groups a book's hadith under their chapters, in the API's order. Pure, for tests.
enum HadithSections {
    struct Section: Identifiable, Equatable {
        let id: Int
        let chapterId: String?
        /// The chapter title as published (markup read to plain text), or nil.
        let title: String?
        /// The chapter intro as published (raw markup), or nil.
        let intro: String?
        let hadiths: [Hadith]
        /// Where the section's first hadith sits in the whole list.
        let firstIndex: Int

        /// The section's hadith, each with an id of its own in the whole list.
        var rows: [Row] {
            hadiths.enumerated().map { Row(index: firstIndex + $0.offset, hadith: $0.element) }
        }
    }

    /// One hadith row. All sections share one lazy stack, where every id may occur only once,
    /// so the id counts through the whole list. It is text, so it is never a section's id either.
    struct Row: Identifiable, Equatable {
        /// Where the hadith sits in the whole list.
        let index: Int
        let hadith: Hadith

        var id: String { "row-\(index)" }
    }

    /// A new section starts whenever the chapter changes. A chapter's intro shows the first time only.
    static func make(hadiths: [Hadith], chapters: [HadithChapter]) -> [Section] {
        var byId: [String: HadithChapter] = [:]
        for chapter in chapters {
            if let id = chapter.chapterId, byId[id] == nil {
                byId[id] = chapter
            }
        }
        var sections: [Section] = []
        var current: [Hadith] = []
        var currentStart = 0
        var currentChapter: String?
        var started = false
        var introShown: Set<String> = []

        func close() {
            guard started, let first = current.first else { return }
            let chapter = currentChapter.flatMap { byId[$0] }
            let rawTitle = nonEmpty(chapter?.english?.chapterTitle) ?? nonEmpty(first.english?.chapterTitle)
            var intro: String?
            if let id = currentChapter, !introShown.contains(id) {
                intro = nonEmpty(chapter?.english?.intro)
                if intro != nil { introShown.insert(id) }
            }
            let title = rawTitle.map { HadithMarkup.plainText($0) }.flatMap { nonEmpty($0) }
            sections.append(Section(
                id: sections.count,
                chapterId: currentChapter,
                title: title,
                intro: intro,
                hadiths: current,
                firstIndex: currentStart
            ))
        }

        for (index, hadith) in hadiths.enumerated() {
            if !started || hadith.chapterId != currentChapter {
                close()
                current = []
                currentStart = index
                currentChapter = hadith.chapterId
                started = true
            }
            current.append(hadith)
        }
        close()
        return sections
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }
}

/// One book: chapter titles and intros as published, then rows that open each hadith.
/// Hadith come 100 per page from the book route; "Load more" fetches the next page only when tapped,
/// with the next page of chapters when the new hadith need it.
struct HadithBookView: View {
    let provider: any HadithProviding
    let collection: String
    let collectionTitle: String
    let book: HadithBook

    @State private var state: HadithLoadState<Void> = .loading
    @State private var hadiths: [Hadith] = []
    @State private var chapters: [HadithChapter] = []
    /// Worked out when a page arrives, not on every redraw.
    @State private var sections: [HadithSections.Section] = []
    @State private var nextHadithPage: Int?
    @State private var nextChapterPage: Int?
    @State private var loadingMore = false
    @State private var moreError: String?
    @State private var request = 0

    private var bookNumber: String { book.bookNumber ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Book \(bookNumber)", identifier: "hadithBookTitle")
                if let name = book.englishName {
                    Text(verbatim: HadithMarkup.plainText(name))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                switch state {
                case .loading:
                    HadithLoadingCard(identifier: "hadithBookLoading")
                case .failed(let message):
                    HadithErrorCard(message: message, identifier: "hadithBookError") {
                        request += 1
                    }
                case .loaded:
                    loadedContent
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hadithBookCredit")
                    .padding(.top, 4)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithBookScreen")
        .task(id: request) {
            await loadFirst()
        }
    }

    @ViewBuilder
    private var loadedContent: some View {
        if sections.isEmpty {
            HadithMessageCard(text: HadithError.notAvailable.userMessage, symbol: "book.closed", identifier: "hadithBookEmpty")
        } else {
            NarrationQueueButton(title: "Listen to this book", queueID: listenQueueID) {
                listenToBook()
            }
        }
        // Only the rows near the screen are built: a book can hold hundreds.
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(sections) { section in
                sectionHeader(section)
                    .padding(.top, section.id == 0 ? 0 : 2)
                ForEach(section.rows) { row in
                    hadithRow(row.hadith, index: row.index)
                }
            }
        }
        if let moreError {
            Text(moreError)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if nextHadithPage != nil {
            HadithLoadMoreButton(isLoading: loadingMore, identifier: "hadithBookMore") {
                Task { await loadMore() }
            }
        }
    }

    @ViewBuilder
    private func sectionHeader(_ section: HadithSections.Section) -> some View {
        if section.title != nil || section.intro != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let title = section.title {
                    Text(verbatim: title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if let intro = section.intro {
                    HadithMarkupText(html: intro, font: .subheadline, lineSpacing: 4)
                        .foregroundStyle(FSColor.secondary)
                }
            }
            .textSelection(.enabled)
            .padding(.top, 8)
            .accessibilityIdentifier("hadithChapter-\(section.id)")
        }
    }

    @ViewBuilder
    private func hadithRow(_ hadith: Hadith, index: Int) -> some View {
        if let number = hadith.hadithNumber {
            NavigationLink {
                HadithDetailView(
                    provider: provider,
                    collection: collection,
                    collectionTitle: collectionTitle,
                    hadith: hadith
                )
                .miniPlayer()
            } label: {
                HadithRowLabel(
                    title: "\(collectionTitle) \(number)",
                    detail: Self.preview(hadith),
                    detailLineLimit: 2
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithRow-\(index)")
        }
    }

    /// The English as sent, read through `HadithMarkup`; the row's line limit cuts it, never our code (F3).
    static func preview(_ hadith: Hadith) -> String? {
        guard let body = hadith.english?.body, !body.isEmpty else { return nil }
        let text = HadithMarkup.paragraphs(body).map(\.plainText).joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    // MARK: - Listening

    private var listenQueueID: String {
        NarrationQueueBuilder.bookQueueID(collection: collection, book: bookNumber)
    }

    /// Reads the English translation of each hadith in order, hands-free. It starts with the hadith
    /// already on this screen; a later page is asked for only when playback reaches the last hadith
    /// loaded, through the same provider and device copy as "Load more". Nothing else is kept.
    @MainActor
    private func listenToBook() {
        let pager = NarrationQueueBookPager(
            provider: provider,
            collection: collection,
            collectionTitle: collectionTitle,
            book: bookNumber,
            nextPage: nextHadithPage,
            loadedCount: hadiths.count
        )
        let items = NarrationQueueBuilder.hadithItems(hadiths, collectionTitle: collectionTitle, isHisn: false)
        var more: (@MainActor () async -> NarrationQueueMore)?
        if pager.hasMore {
            more = { await pager.more() }
        }
        NarrationQueue.shared.start(id: listenQueueID, items: items, more: more)
    }

    // MARK: - Loading

    @MainActor
    private func loadFirst() async {
        guard hadiths.isEmpty else {
            state = .loaded(())
            return
        }
        state = .loading
        do {
            async let hadithPage = provider.hadiths(collection: collection, book: bookNumber, page: 1)
            async let chapterPage = provider.chapters(collection: collection, book: bookNumber, page: 1)
            let hadithAnswer = try await hadithPage
            // Chapter titles also come with each hadith, so the page still shows if this call fails.
            let chapterAnswer = try? await chapterPage
            guard !Task.isCancelled else { return }
            hadiths = hadithAnswer.items
            nextHadithPage = hadithAnswer.next
            chapters = chapterAnswer?.items ?? []
            nextChapterPage = chapterAnswer?.next
            sections = HadithSections.make(hadiths: hadiths, chapters: chapters)
            state = .loaded(())
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }

    @MainActor
    private func loadMore() async {
        guard let page = nextHadithPage, !loadingMore else { return }
        loadingMore = true
        moreError = nil
        defer { loadingMore = false }
        do {
            let answer = try await provider.hadiths(collection: collection, book: bookNumber, page: page)
            hadiths += answer.items
            nextHadithPage = answer.next
            if let chapterPage = nextChapterPage, needsMoreChapters(for: answer.items) {
                // Chapter titles also come with each hadith, so a failure here loses nothing.
                if let chapterAnswer = try? await provider.chapters(collection: collection, book: bookNumber, page: chapterPage) {
                    chapters += chapterAnswer.items
                    nextChapterPage = chapterAnswer.next
                }
            }
            sections = HadithSections.make(hadiths: hadiths, chapters: chapters)
        } catch {
            guard !(error is CancellationError) else { return }
            moreError = HadithError.message(for: error)
        }
    }

    private func needsMoreChapters(for newHadiths: [Hadith]) -> Bool {
        let known = Set(chapters.compactMap(\.chapterId))
        return newHadiths.contains { hadith in
            guard let id = hadith.chapterId else { return false }
            return !known.contains(id)
        }
    }
}
