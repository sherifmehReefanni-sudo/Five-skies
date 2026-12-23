import SwiftUI

/// The "Duas and adhkar" screen (H14; Fable, Dec 1): Hisn al-Muslim from sunnah.com. The header is the
/// collection's English title exactly as the API gives it and its `shortIntro`, then an "Introduction"
/// row, a filter over the chapter titles already loaded, sunnah.com's chapters with their own titles in
/// their order, the saved entries, and the sunnah.com credit. No groupings or titles of ours.
/// Pushed inside the Learn tab's NavigationStack.
struct HisnHomeView: View {
    let provider: (any HadithProviding)?

    @State private var info: HadithCollectionInfo?
    @State private var state: HadithLoadState<Void> = .loading
    @State private var chapters: [HadithChapter] = []
    @State private var query = ""
    @State private var saved: [HadithBookmark] = []
    @State private var target: HadithTarget?
    @State private var request = 0

    init(provider: (any HadithProviding)?) {
        self.provider = provider
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: title, identifier: "hisnTitle")
                if let intro = shortIntro {
                    HadithMarkupText(html: intro, font: .subheadline, lineSpacing: 4)
                        .foregroundStyle(FSColor.secondary)
                        .accessibilityIdentifier("hisnShortIntro")
                }

                if let provider {
                    NavigationLink {
                        HisnIntroductionView(provider: provider)
                            .miniPlayer()
                    } label: {
                        HadithRowLabel(title: HisnCopy.introduction, detail: nil)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("hisnIntroduction")
                    .padding(.top, 4)

                    chapterSection(provider: provider)

                    savedSection
                } else {
                    HadithMessageCard(text: HisnCopy.needsConnection, symbol: "wifi", identifier: "hisnUnavailable")
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hisnHomeCredit")
                    .padding(.top, 8)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hisnHome")
        .navigationDestination(item: $target) { destination in
            if let provider {
                HadithDetailView(
                    provider: provider,
                    collection: destination.collection,
                    collectionTitle: destination.collectionTitle,
                    number: destination.number
                )
                .miniPlayer()
            }
        }
        .onAppear {
            refreshSaved()
        }
        .task(id: request) {
            await load()
        }
    }

    // MARK: - Header

    /// The API's English title once loaded; "Duas and adhkar" before that.
    private var title: String {
        info?.englishTitle ?? HisnCopy.screenTitle
    }

    private var shortIntro: String? {
        guard let raw = info?.collection?.first(where: { $0.lang == "en" })?.shortIntro,
              !HadithMarkup.paragraphs(raw).isEmpty
        else { return nil }
        return raw
    }

    // MARK: - Chapters

    @ViewBuilder
    private func chapterSection(provider: any HadithProviding) -> some View {
        switch state {
        case .loading:
            HadithLoadingCard(identifier: "hisnChaptersLoading")
        case .failed(let message):
            HadithErrorCard(message: message, identifier: "hisnChaptersError") {
                request += 1
            }
        case .loaded:
            if chapters.isEmpty {
                HadithMessageCard(text: HisnCopy.notAvailable, symbol: "book.closed", identifier: "hisnChaptersEmpty")
            } else {
                filterField
                let order = chapters.compactMap(\.chapterId)
                let shown = HisnChapters.rows(chapters, query: query)
                if shown.isEmpty {
                    Text(HisnCopy.noMatches)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .accessibilityIdentifier("hisnFilterEmpty")
                }
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(shown) { row in
                        chapterRow(row, order: order, provider: provider)
                    }
                }
            }
        }
    }

    private var filterField: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
            TextField(HisnCopy.filterPlaceholder, text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .accessibilityIdentifier("hisnFilter")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .moreGlass(.light, cornerRadius: FSRadius.small)
        .padding(.top, 4)
    }

    private func chapterRow(_ row: HisnChapterRow, order: [String], provider: any HadithProviding) -> some View {
        NavigationLink {
            HisnChapterView(provider: provider, chapter: row.chapter, chapterOrder: order, collectionTitle: title)
                .miniPlayer()
        } label: {
            HadithRowLabel(title: HisnChapters.rowTitle(row.chapter), detail: nil)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("hisnChapter-\(row.id)")
    }

    // MARK: - Saved

    @ViewBuilder
    private var savedSection: some View {
        MoreCaption(text: "Saved")
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
        if saved.isEmpty {
            Text(HisnCopy.savedEmpty)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityIdentifier("hisnSavedEmpty")
        } else {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(saved.enumerated()), id: \.element.id) { index, bookmark in
                    Button {
                        target = HadithTarget(
                            collection: bookmark.collection,
                            collectionTitle: bookmark.collectionTitle,
                            number: bookmark.number
                        )
                    } label: {
                        HadithRowLabel(title: bookmark.reference, detail: nil)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("hisnSaved-\(index)")
                }
            }
        }
    }

    private func refreshSaved() {
        saved = HisnSaved.only(provider?.savedHadith() ?? [])
    }

    // MARK: - Loading

    /// The collection call (title and short intro, failure ignored) and the chapter pages of book "1":
    /// two calls for 132 chapters, never more, from the device copy after the first time.
    @MainActor
    private func load() async {
        guard let provider else { return }
        if info == nil, let loaded = try? await provider.collection(HisnCatalog.collection) {
            guard !Task.isCancelled else { return }
            info = loaded
        }
        guard chapters.isEmpty else {
            state = .loaded(())
            return
        }
        state = .loading
        do {
            var all: [HadithChapter] = []
            var page = 1
            while page <= HisnCatalog.maxChapterPages {
                let answer = try await provider.chapters(
                    collection: HisnCatalog.collection,
                    book: HisnCatalog.contentBook,
                    page: page
                )
                all += answer.items
                guard !answer.items.isEmpty, let next = answer.next, next > page else { break }
                page = next
            }
            guard !Task.isCancelled else { return }
            chapters = all
            state = .loaded(())
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }
}

/// The saved list on the Duas and adhkar screen: Hisn al-Muslim entries only. Pure, for tests.
enum HisnSaved {
    static func only(_ bookmarks: [HadithBookmark]) -> [HadithBookmark] {
        bookmarks.filter { $0.collection == HisnCatalog.collection }
    }
}

/// The introduction (book "introduction", chapter "0.00"): its own title if it has one, then the English
/// intro and the Arabic intro, as published, with the raised note numbers and the notes at its end.
struct HisnIntroductionView: View {
    let provider: any HadithProviding

    @State private var state: HadithLoadState<HadithChapter?> = .loading
    @State private var request = 0

    @ScaledMetric(relativeTo: .title3) private var arabicSize: CGFloat = 20

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch state {
                case .loading:
                    MoreScreenTitle(text: HisnCopy.introduction, identifier: "hisnIntroductionTitle")
                    HadithLoadingCard(identifier: "hisnIntroductionLoading")
                case .failed(let message):
                    MoreScreenTitle(text: HisnCopy.introduction, identifier: "hisnIntroductionTitle")
                    HadithErrorCard(message: message, identifier: "hisnIntroductionError") {
                        request += 1
                    }
                case .loaded(let chapter):
                    content(chapter)
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hisnIntroductionCredit")
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hisnIntroductionScreen")
        .task(id: request) {
            await load()
        }
    }

    @ViewBuilder
    private func content(_ chapter: HadithChapter?) -> some View {
        MoreScreenTitle(
            text: chapter.flatMap { HisnChapters.title($0) } ?? HisnCopy.introduction,
            identifier: "hisnIntroductionTitle"
        )
        let english = HisnChapters.intro(chapter, lang: "en")
        let arabic = HisnChapters.intro(chapter, lang: "ar")
        if english == nil && arabic == nil {
            HadithMessageCard(text: HisnCopy.notAvailable, symbol: "book.closed", identifier: "hisnIntroductionEmpty")
        }
        VStack(alignment: .leading, spacing: 16) {
            if let english {
                HadithMarkupText(html: english)
                    .foregroundStyle(FSColor.text)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: FSRadius.medium)
                    .accessibilityIdentifier("hisnIntroductionEnglish")
            }
            if let arabic {
                HadithMarkupText(html: arabic, font: .system(size: arabicSize), lineSpacing: 10, isArabic: true)
                    .foregroundStyle(FSColor.arabic)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: FSRadius.medium)
                    .accessibilityIdentifier("hisnIntroductionArabic")
            }
        }
        .textSelection(.enabled)
    }

    @MainActor
    private func load() async {
        if case .loaded = state { return }
        state = .loading
        do {
            let page = try await provider.chapters(
                collection: HisnCatalog.collection,
                book: HisnCatalog.introductionBook,
                page: 1
            )
            guard !Task.isCancelled else { return }
            state = .loaded(page.items.first)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }
}

/// The Learn card's subtitle: the collection's English title exactly as the API gives it, or
/// "From sunnah.com" until it loads (or when there is no connection).
struct HisnCardSubtitle: View {
    let provider: (any HadithProviding)?

    @State private var title: String?

    init(provider: (any HadithProviding)?) {
        self.provider = provider
    }

    var body: some View {
        Text(verbatim: title ?? HisnCopy.cardFallback)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .task {
                await load()
            }
    }

    @MainActor
    private func load() async {
        guard title == nil else { return }
        if let loaded = await HisnTitle.load(provider: provider) {
            title = loaded
        }
    }
}
