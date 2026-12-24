import SwiftUI

/// One collection as a library shelf: its hadith and book counts as the API gives them, "Continue where
/// you left off", "Go to hadith number", then the books: "Book {number}", the English book name from
/// the API and the book's own count. One page of 100 per relay call; the next page only when
/// "Load more" is tapped. The collection call is the one the Hadith home already made, so it is
/// answered from the device copy.
struct HadithBooksView: View {
    let provider: any HadithProviding
    let collection: String
    let collectionTitle: String

    @State private var state: HadithLoadState<Void> = .loading
    @State private var books: [HadithBook] = []
    @State private var nextPage: Int?
    @State private var loadingMore = false
    @State private var moreError: String?
    @State private var request = 0
    @State private var info: HadithCollectionInfo?
    @State private var totalBooks: Int?
    @State private var last: HadithResume?
    @State private var target: HadithTarget?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: collectionTitle, identifier: "hadithBooksTitle")
                if let line = HadithLibraryText.collectionLine(info: info, books: totalBooks) {
                    Text(verbatim: line)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("hadithBooksCount")
                }

                if let last {
                    HadithContinueRow(
                        reference: HadithLibraryText.reference(collectionTitle: collectionTitle, number: last.number),
                        identifier: "hadithBooksContinue"
                    ) {
                        target = HadithTarget(collection: collection, collectionTitle: collectionTitle, number: last.number)
                    }
                }

                HadithGoToField(collection: collection, collectionTitle: collectionTitle, identifierPrefix: "hadithBooksGoTo") { number in
                    target = HadithTarget(collection: collection, collectionTitle: collectionTitle, number: number)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: FSRadius.medium)

                MoreCaption(text: "Books")
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)

                switch state {
                case .loading:
                    HadithLoadingCard(identifier: "hadithBooksLoading")
                case .failed(let message):
                    HadithErrorCard(message: message, identifier: "hadithBooksError") {
                        request += 1
                    }
                case .loaded:
                    if books.isEmpty {
                        HadithMessageCard(text: HadithError.notAvailable.userMessage, symbol: "book.closed", identifier: "hadithBooksEmpty")
                    }
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(books.enumerated()), id: \.offset) { index, book in
                            bookRow(book, index: index)
                        }
                    }
                    if let moreError {
                        Text(moreError)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if nextPage != nil {
                        HadithLoadMoreButton(isLoading: loadingMore, identifier: "hadithBooksMore") {
                            Task { await loadMore() }
                        }
                    }
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hadithBooksCredit")
                    .padding(.top, 4)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithBooks")
        .navigationDestination(item: $target) { destination in
            HadithDetailView(
                provider: provider,
                collection: destination.collection,
                collectionTitle: destination.collectionTitle,
                number: destination.number
            )
            .miniPlayer()
        }
        .onAppear {
            last = provider.lastOpened(collection: collection)
        }
        .task(id: request) {
            await loadFirst()
        }
        .task {
            await loadInfo()
        }
    }

    @ViewBuilder
    private func bookRow(_ book: HadithBook, index: Int) -> some View {
        if let number = book.bookNumber {
            NavigationLink {
                HadithBookView(provider: provider, collection: collection, collectionTitle: collectionTitle, book: book)
                    .miniPlayer()
            } label: {
                HadithRowLabel(
                    title: "Book \(number)",
                    detail: book.englishName.map { HadithMarkup.plainText($0) },
                    footnote: HadithLibraryText.bookLine(book)
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithBook-\(index)")
        }
    }

    @MainActor
    private func loadFirst() async {
        guard books.isEmpty else {
            state = .loaded(())
            return
        }
        state = .loading
        do {
            let page = try await provider.books(collection: collection, page: 1)
            guard !Task.isCancelled else { return }
            books = page.items
            nextPage = page.next
            totalBooks = page.total
            state = .loaded(())
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
    }

    /// The counts for the header. A failure only leaves the count line out.
    @MainActor
    private func loadInfo() async {
        guard info == nil else { return }
        guard let answer = try? await provider.collection(collection) else { return }
        guard !Task.isCancelled else { return }
        info = answer
    }

    @MainActor
    private func loadMore() async {
        guard let page = nextPage, !loadingMore else { return }
        loadingMore = true
        moreError = nil
        defer { loadingMore = false }
        do {
            let answer = try await provider.books(collection: collection, page: page)
            books += answer.items
            nextPage = answer.next
        } catch {
            guard !(error is CancellationError) else { return }
            moreError = HadithError.message(for: error)
        }
    }
}
