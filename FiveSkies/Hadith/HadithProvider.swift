import Foundation

/// Where the Hadith screens get their data and keep saved hadith.
/// Every call fetches only the one page the person opened (H10).
protocol HadithProviding: Sendable {
    func collection(_ name: String) async throws -> HadithCollectionInfo
    func books(collection: String, page: Int) async throws -> HadithPage<HadithBook>
    func chapters(collection: String, book: String, page: Int) async throws -> HadithPage<HadithChapter>
    func hadiths(collection: String, book: String, page: Int) async throws -> HadithPage<Hadith>
    /// One hadith by its number. A saved hadith opens offline.
    func hadith(collection: String, number: String) async throws -> Hadith

    func savedHadith() -> [HadithBookmark]
    func isSaved(collection: String, number: String) -> Bool
    func setSaved(_ saved: Bool, hadith: Hadith, collection: String, number: String, collectionTitle: String)
}

/// sunnah.com through the Five Skies relay (`/sunnah/v1/...`), with the device copy in front.
struct RelayHadithProvider: HadithProviding {
    private let client: any RelayFetching
    private let store: HadithStore

    init(client: any RelayFetching, store: HadithStore) {
        self.client = client
        self.store = store
    }

    func collection(_ name: String) async throws -> HadithCollectionInfo {
        try await load(try HadithPaths.collection(name), as: HadithCollectionInfo.self)
    }

    func books(collection: String, page: Int) async throws -> HadithPage<HadithBook> {
        try await load(try HadithPaths.books(collection, page: page), as: HadithPage<HadithBook>.self)
    }

    func chapters(collection: String, book: String, page: Int) async throws -> HadithPage<HadithChapter> {
        try await load(try HadithPaths.chapters(collection, book: book, page: page), as: HadithPage<HadithChapter>.self)
    }

    func hadiths(collection: String, book: String, page: Int) async throws -> HadithPage<Hadith> {
        try await load(try HadithPaths.hadiths(collection, book: book, page: page), as: HadithPage<Hadith>.self)
    }

    func hadith(collection: String, number: String) async throws -> Hadith {
        do {
            return try await hadithExactly(collection: collection, number: number)
        } catch HadithError.notAvailable {
            // "2552a" as written on the website; the API spells it "2552 a". One more try, only then.
            guard let spaced = HadithPaths.spacedForm(of: number) else { throw HadithError.notAvailable }
            return try await hadithExactly(collection: collection, number: spaced)
        }
    }

    private func hadithExactly(collection: String, number: String) async throws -> Hadith {
        let path = try HadithPaths.hadith(collection, number: number)
        if let saved = store.bookmarkedHadith(collection: collection, number: number) {
            return saved
        }
        let response = try await load(path, as: HadithSingleResponse.self) { response in
            response.hadith != nil
        }
        guard let hadith = response.hadith else { throw HadithError.notAvailable }
        return hadith
    }

    func savedHadith() -> [HadithBookmark] {
        store.bookmarks()
    }

    func isSaved(collection: String, number: String) -> Bool {
        store.isBookmarked(collection: collection, number: number)
    }

    func setSaved(_ saved: Bool, hadith: Hadith, collection: String, number: String, collectionTitle: String) {
        if saved {
            store.addBookmark(hadith, collection: collection, number: number, collectionTitle: collectionTitle)
        } else {
            store.removeBookmark(collection: collection, number: number)
        }
    }

    /// Device copy first (30 days); otherwise one relay call. Only answers that decode are kept.
    private func load<T: Decodable>(
        _ path: String,
        as type: T.Type,
        isUsable: (T) -> Bool = { _ in true }
    ) async throws -> T {
        let decoder = JSONDecoder()
        if let cached = store.cachedData(for: path),
           let value = try? decoder.decode(T.self, from: cached),
           isUsable(value) {
            return value
        }
        let body: Data
        do {
            body = try await client.data(relativePath: path)
        } catch let error as CancellationError {
            throw error
        } catch {
            throw HadithError.from(error)
        }
        let value: T
        do {
            value = try decoder.decode(T.self, from: body)
        } catch {
            throw HadithError.decoding
        }
        if isUsable(value) {
            store.save(body, for: path)
        }
        return value
    }
}

/// Made-up data for UI tests (`-FSFakeHadith`). No relay calls, no real titles and no religious text.
/// Numbers 1 to 20 exist in each collection; any other number answers "not available".
final class FakeHadithProvider: HadithProviding, @unchecked Sendable {
    static let sampleEnglish = "Sample hadith text for testing."
    static let sampleArabicPlaceholder = "Sample placeholder for the Arabic side."
    static let validNumbers = 1...20

    private let lock = NSLock()
    private var saved: [String: (bookmark: HadithBookmark, hadith: Hadith)] = [:]

    static func title(for collection: String) -> String {
        collection == "muslim" ? "Sample Collection Two" : "Sample Collection One"
    }

    func collection(_ name: String) async throws -> HadithCollectionInfo {
        guard HadithCatalog.isAllowed(name) else { throw HadithError.unknownCollection }
        return HadithCollectionInfo(
            name: name,
            hasBooks: "yes",
            hasChapters: "yes",
            totalHadith: 20,
            totalAvailableHadith: 20,
            collection: [HadithCollectionInfo.Text(lang: "en", title: Self.title(for: name), shortIntro: nil)]
        )
    }

    func books(collection: String, page: Int) async throws -> HadithPage<HadithBook> {
        let books = [
            HadithBook(bookNumber: "1", book: [HadithBook.Name(lang: "en", name: "Sample Book One")], hadithStartNumber: 1, hadithEndNumber: 10, numberOfHadith: 10),
            HadithBook(bookNumber: "2", book: [HadithBook.Name(lang: "en", name: "Sample Book Two")], hadithStartNumber: 11, hadithEndNumber: 20, numberOfHadith: 10),
        ]
        return HadithPage(data: page == 1 ? books : [], total: books.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
    }

    func chapters(collection: String, book: String, page: Int) async throws -> HadithPage<HadithChapter> {
        let chapters = ["1", "2"].map { id in
            HadithChapter(
                bookNumber: book,
                chapterId: id,
                chapter: [HadithChapter.Text(
                    lang: "en",
                    chapterNumber: HadithLooseText(id),
                    chapterTitle: "Sample Chapter \(id)",
                    intro: "<p>Sample chapter intro for testing.</p>",
                    ending: nil
                )]
            )
        }
        return HadithPage(data: page == 1 ? chapters : [], total: chapters.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
    }

    func hadiths(collection: String, book: String, page: Int) async throws -> HadithPage<Hadith> {
        let start = book == "2" ? 11 : 1
        let list = (start..<(start + 10)).map { Self.sample(collection: collection, number: $0, book: book) }
        return HadithPage(data: page == 1 ? list : [], total: list.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
    }

    func hadith(collection: String, number: String) async throws -> Hadith {
        guard HadithPaths.isValidNumber(number) else { throw HadithError.invalidNumber }
        if let entry = lock.withLock({ saved[HadithBookmark.key(collection: collection, number: number)] }) {
            return entry.hadith
        }
        guard let value = Int(number), Self.validNumbers.contains(value) else { throw HadithError.notAvailable }
        return Self.sample(collection: collection, number: value, book: value > 10 ? "2" : "1")
    }

    func savedHadith() -> [HadithBookmark] {
        lock.withLock { saved.values.map { $0.bookmark } }.sorted { $0.savedAt > $1.savedAt }
    }

    func isSaved(collection: String, number: String) -> Bool {
        lock.withLock { saved[HadithBookmark.key(collection: collection, number: number)] != nil }
    }

    func setSaved(_ on: Bool, hadith: Hadith, collection: String, number: String, collectionTitle: String) {
        let key = HadithBookmark.key(collection: collection, number: number)
        lock.withLock {
            if on {
                let bookmark = HadithBookmark(collection: collection, number: number, collectionTitle: collectionTitle, savedAt: Date())
                saved[key] = (bookmark: bookmark, hadith: hadith)
            } else {
                saved[key] = nil
            }
        }
    }

    static func sample(collection: String, number: Int, book: String) -> Hadith {
        let chapter = number % 10 <= 5 && number % 10 != 0 ? "1" : "2"
        return Hadith(
            collection: collection,
            bookNumber: book,
            chapterId: chapter,
            hadithNumber: String(number),
            hadith: [
                HadithText(
                    lang: "en",
                    chapterNumber: HadithLooseText(chapter),
                    chapterTitle: "Sample Chapter \(chapter)",
                    urn: 100_000 + number,
                    body: "<p>\(sampleEnglish)</p>",
                    grades: [HadithGrade(grade: "Sample Grade", gradedBy: nil)]
                ),
                HadithText(
                    lang: "ar",
                    chapterNumber: HadithLooseText(chapter),
                    chapterTitle: "Sample Arabic chapter placeholder",
                    urn: 200_000 + number,
                    body: sampleArabicPlaceholder,
                    grades: [HadithGrade(grade: "Sample Arabic grade placeholder", gradedBy: "")]
                ),
            ]
        )
    }
}

/// Picks the provider the app uses. Nil means no relay is configured: the home screen says Hadith
/// needs a connection. Inside unit tests and `-FSFixedPhase` runs `RelayConfig.fromBundle()` gives nil;
/// `-FSFakeHadith` gives the fake, also under `-FSFixedPhase`.
enum HadithProviderFactory {
    static let fakeArgument = "-FSFakeHadith"

    static func live(processInfo: ProcessInfo = .processInfo, bundle: Bundle = .main) -> (any HadithProviding)? {
        if processInfo.arguments.contains(fakeArgument) {
            return FakeHadithProvider()
        }
        guard let config = RelayConfig.fromBundle(bundle, processInfo: processInfo) else {
            return nil
        }
        return RelayHadithProvider(client: RelayClient(config: config), store: HadithStore.live())
    }
}
