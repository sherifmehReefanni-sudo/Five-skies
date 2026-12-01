import SwiftUI

/// The books of one collection: "Book {number}" and the English book name from the API.
/// One page of 100 per relay call; the next page only when "Load more" is tapped.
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: collectionTitle, identifier: "hadithBooksTitle")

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
                    ForEach(Array(books.enumerated()), id: \.offset) { index, book in
                        bookRow(book, index: index)
                    }
                    if let moreError {
                        Text(moreError)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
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
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .quranSkyBackground()
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithBooks")
        .task(id: request) {
            await loadFirst()
        }
    }

    @ViewBuilder
    private func bookRow(_ book: HadithBook, index: Int) -> some View {
        if let number = book.bookNumber {
            NavigationLink {
                HadithBookView(provider: provider, collection: collection, collectionTitle: collectionTitle, book: book)
            } label: {
                HadithRowLabel(
                    title: "Book \(number)",
                    detail: book.englishName.map { HadithMarkup.plainText($0) }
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
            state = .loaded(())
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(HadithError.message(for: error))
        }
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
