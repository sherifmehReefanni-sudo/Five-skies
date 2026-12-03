import SwiftUI

/// One hadith, in the order of H12 (Hisn al-Muslim entries use `HisnEntryContent` instead): reference and chapter title, Arabic, Arabic grade, English,
/// grade line, "English as published by sunnah.com", and "From sunnah.com" linking to its page.
/// Nothing is trimmed, merged or reworded; a missing field shows nothing in its place (H5).
/// The Arabic uses the plain system font, never the Quran font.
struct HadithDetailView: View {
    let provider: any HadithProviding
    let collection: String
    let collectionTitle: String
    /// The number asked for, when the hadith is loaded by number.
    let requestedNumber: String?

    @State private var state: HadithLoadState<Hadith>
    @State private var saved = false
    @State private var request = 0

    @ScaledMetric(relativeTo: .title2) private var arabicSize: CGFloat = 22

    /// Opens a hadith already loaded (from a book page).
    init(provider: any HadithProviding, collection: String, collectionTitle: String, hadith: Hadith) {
        self.provider = provider
        self.collection = collection
        self.collectionTitle = collectionTitle
        self.requestedNumber = nil
        _state = State(initialValue: .loaded(hadith))
    }

    /// Loads a hadith by number ("Go to number" and saved hadith).
    init(provider: any HadithProviding, collection: String, collectionTitle: String, number: String) {
        self.provider = provider
        self.collection = collection
        self.collectionTitle = collectionTitle
        self.requestedNumber = number
        _state = State(initialValue: .loading)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch state {
                case .loading:
                    referenceHeader(number: requestedNumber, chapterTitle: nil)
                    HadithLoadingCard(identifier: "hadithDetailLoading")
                case .failed(let message):
                    referenceHeader(number: requestedNumber, chapterTitle: nil)
                    HadithErrorCard(message: message, identifier: "hadithDetailError") {
                        request += 1
                    }
                case .loaded(let hadith):
                    content(hadith)
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithDetail")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let hadith = loadedHadith, let hadithNumber = resolvedNumber(hadith) {
                    Button {
                        toggleSaved(hadith, number: hadithNumber)
                    } label: {
                        Image(systemName: saved ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(FSColor.accentSmallText)
                    }
                    .accessibilityLabel(Text(verbatim: saved ? "Remove from saved" : "Save"))
                    .accessibilityIdentifier("hadithBookmark")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Shares the hadith's sunnah.com page link only, never the text.
                if let hadith = loadedHadith, let hadithNumber = resolvedNumber(hadith),
                   let url = HadithShare.url(collection: collection, number: hadithNumber, book: hadith.bookNumber) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(FSColor.accentSmallText)
                    }
                    .accessibilityLabel(Text(verbatim: "Share the sunnah.com link"))
                    .accessibilityIdentifier("hadithShare")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: saved)
        .task(id: request) {
            await load()
        }
    }

    // MARK: - Content

    private var loadedHadith: Hadith? {
        if case .loaded(let hadith) = state { return hadith }
        return nil
    }

    private func resolvedNumber(_ hadith: Hadith) -> String? {
        if let number = hadith.hadithNumber, !number.isEmpty { return number }
        return requestedNumber
    }

    /// Reference, then the chapter title as published.
    private func referenceHeader(number: String?, chapterTitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: number.map { "\(collectionTitle) \($0)" } ?? collectionTitle)
                .font(.title2.weight(.heavy))
                .foregroundStyle(FSColor.accentSmallText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("hadithReference")
            if let chapterTitle {
                Text(verbatim: chapterTitle)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hadithChapterTitle")
            }
        }
    }

    @ViewBuilder
    private func content(_ hadith: Hadith) -> some View {
        if collection == HadithCatalog.hisn {
            // Hisn al-Muslim has its own order (Fable, Dec 1): chapter title, Arabic, English blocks, credit, link.
            HisnEntryContent(hadith: hadith, showsChapterTitle: true, identifierPrefix: "hadith")
        } else {
            standardContent(hadith)
        }
    }

    @ViewBuilder
    private func standardContent(_ hadith: Hadith) -> some View {
        let hadithNumber = resolvedNumber(hadith)
        let chapterTitle = Self.plainTitle(hadith.english?.chapterTitle)

        referenceHeader(number: hadithNumber, chapterTitle: chapterTitle)

        VStack(alignment: .leading, spacing: 16) {
            if let arabic = hadith.arabic {
                arabicBlock(arabic)
            }
            if let english = hadith.english {
                englishBlock(english)
            }
        }
        .textSelection(.enabled)

        Text(HadithCopy.credit(for: collection))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .accessibilityIdentifier("hadithEnglishCredit")

        HadithSourceLink(
            url: hadithNumber.flatMap { HadithLinks.pageURL(collection: collection, number: $0, book: hadith.bookNumber) },
            identifier: "hadithSourceLink"
        )

        // Opened by number (Go to hadith number, Continue, Saved): a way on into the hadith's own book.
        if requestedNumber != nil, let book = HadithShare.book(of: hadith), let bookNumber = book.bookNumber {
            NavigationLink {
                HadithBookView(provider: provider, collection: collection, collectionTitle: collectionTitle, book: book)
            } label: {
                HadithRowLabel(title: "Open Book \(bookNumber)", detail: nil)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithOpenBook")
        }
    }

    @ViewBuilder
    private func arabicBlock(_ arabic: HadithText) -> some View {
        let gradeLines = HadithGradeText.arabicLines(arabic.grades)
        if let text = arabic.body, !text.isEmpty {
            HadithMarkupText(html: text, font: .system(size: arabicSize), lineSpacing: 10, rightToLeft: true)
                .foregroundStyle(FSColor.arabic)
                .quranSpeechLanguage("ar")
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: 20)
                .accessibilityIdentifier("hadithArabic")
        }
        if !gradeLines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(gradeLines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.footnote)
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .quranSpeechLanguage("ar")
            .accessibilityIdentifier("hadithArabicGrade")
        }
    }

    @ViewBuilder
    private func englishBlock(_ english: HadithText) -> some View {
        let gradeLines = HadithGradeText.englishLines(english.grades)
        if let text = english.body, !text.isEmpty {
            HadithMarkupText(html: text)
                .foregroundStyle(FSColor.text)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: 20)
                .accessibilityIdentifier("hadithEnglish")
        }
        if !gradeLines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(gradeLines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hadithGrade")
        }
        // Reads only the English translation paragraphs shown above, as published: never the
        // Arabic and never the grade line. Built when tapped and not stored (FiveSkies/Narration).
        NarrationListenControl(
            title: "Listen in English",
            source: NarrationText.hadithSourceID(collection: collection, number: requestedNumber, urn: english.urn),
            segments: NarrationText.hadithSegments(englishHTML: english.body, isHisn: false),
            stopsOnDisappear: true
        )
    }

    /// A chapter title read through `HadithMarkup` (words kept, link addresses dropped), or nil when empty.
    static func plainTitle(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = HadithMarkup.plainText(raw)
        return text.isEmpty ? nil : text
    }

    // MARK: - Actions

    private func toggleSaved(_ hadith: Hadith, number: String) {
        let next = !saved
        provider.setSaved(next, hadith: hadith, collection: collection, number: number, collectionTitle: collectionTitle)
        saved = provider.isSaved(collection: collection, number: number)
    }

    @MainActor
    private func load() async {
        if let hadith = loadedHadith {
            if let hadithNumber = resolvedNumber(hadith) {
                saved = provider.isSaved(collection: collection, number: hadithNumber)
                provider.noteOpened(collection: collection, number: hadithNumber, book: hadith.bookNumber)
            }
            return
        }
        guard let requestedNumber else { return }
        guard HadithPaths.isValidNumber(requestedNumber) else {
            state = .failed(HadithError.invalidNumber.userMessage)
            return
        }
        state = .loading
        do {
            let hadith = try await provider.hadith(collection: collection, number: requestedNumber)
            guard !Task.isCancelled else { return }
            state = .loaded(hadith)
            if let hadithNumber = resolvedNumber(hadith) {
                saved = provider.isSaved(collection: collection, number: hadithNumber)
                provider.noteOpened(collection: collection, number: hadithNumber, book: hadith.bookNumber)
            }
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }
}
