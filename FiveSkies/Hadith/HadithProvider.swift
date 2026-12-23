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

    /// "Continue where you left off": the last hadith opened in a collection, by reference only.
    func lastOpened(collection: String) -> HadithResume?
    func noteOpened(collection: String, number: String, book: String?)

    /// Whether the map of Sahih al-Bukhari's Book of Tafsir may be kept on the device.
    /// False only for made-up data.
    var keepsTafsirIndex: Bool { get }
}

extension HadithProviding {
    var keepsTafsirIndex: Bool { true }
}

/// sunnah.com through the Five Skies relay (`/sunnah/v1/...`), with the device copy in front.
struct RelayHadithProvider: HadithProviding {
    private let client: any RelayFetching
    private let store: HadithStore
    private let resume: HadithResumeStore

    init(client: any RelayFetching, store: HadithStore, resume: HadithResumeStore = HadithResumeStore()) {
        self.client = client
        self.store = store
        self.resume = resume
    }

    func lastOpened(collection: String) -> HadithResume? {
        resume.resume(collection: collection)
    }

    func noteOpened(collection: String, number: String, book: String?) {
        resume.note(collection: collection, number: number, book: book)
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

#if DEBUG
/// Made-up data for UI tests (`-FSFakeHadith`). Not compiled into Release builds. No relay calls, no real titles and no religious text.
/// Numbers 1 to 20 exist in each collection (1 to 5 in hisn); any other number answers "not available".
final class FakeHadithProvider: HadithProviding, @unchecked Sendable {
    static let sampleEnglish = "Sample hadith text for testing."
    static let sampleArabicPlaceholder = "Sample placeholder for the Arabic side."
    static let validNumbers = 1...20

    private let lock = NSLock()
    private var saved: [String: (bookmark: HadithBookmark, hadith: Hadith)] = [:]
    private var opened: [String: HadithResume] = [:]

    let keepsTafsirIndex = false

    func lastOpened(collection: String) -> HadithResume? {
        lock.withLock { opened[collection] }
    }

    func noteOpened(collection: String, number: String, book: String?) {
        guard HadithResumeStore.isKept(collection: collection, number: number) else { return }
        let entry = HadithResume(collection: collection, number: number, bookNumber: book, openedAt: Date())
        lock.withLock { opened[collection] = entry }
    }

    static func title(for collection: String) -> String {
        collection == "muslim" ? "Sample Collection Two" : "Sample Collection One"
    }

    func collection(_ name: String) async throws -> HadithCollectionInfo {
        guard HadithCatalog.isAllowed(name) else { throw HadithError.unknownCollection }
        if name == HadithCatalog.hisn {
            return HadithCollectionInfo(
                name: name,
                hasBooks: "yes",
                hasChapters: "yes",
                totalHadith: Self.hisnNumbers.count,
                totalAvailableHadith: Self.hisnNumbers.count,
                collection: [HadithCollectionInfo.Text(lang: "en", title: Self.hisnTitle, shortIntro: Self.hisnShortIntro)]
            )
        }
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
        if collection == HadithCatalog.hisn {
            let books = [
                HadithBook(bookNumber: HisnCatalog.introductionBook, book: [HadithBook.Name(lang: "en", name: "Sample Introduction")], hadithStartNumber: 0, hadithEndNumber: 0, numberOfHadith: 0),
                HadithBook(bookNumber: HisnCatalog.contentBook, book: [HadithBook.Name(lang: "en", name: "Sample Book One")], hadithStartNumber: 1, hadithEndNumber: Self.hisnNumbers.upperBound, numberOfHadith: Self.hisnNumbers.count),
            ]
            return HadithPage(data: page == 1 ? books : [], total: books.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
        }
        let books = [
            HadithBook(bookNumber: "1", book: [HadithBook.Name(lang: "en", name: "Sample Book One")], hadithStartNumber: 1, hadithEndNumber: 10, numberOfHadith: 10),
            HadithBook(bookNumber: "2", book: [HadithBook.Name(lang: "en", name: "Sample Book Two")], hadithStartNumber: 11, hadithEndNumber: 20, numberOfHadith: 10),
        ]
        return HadithPage(data: page == 1 ? books : [], total: books.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
    }

    func chapters(collection: String, book: String, page: Int) async throws -> HadithPage<HadithChapter> {
        if collection == HadithCatalog.hisn {
            let chapters = book == HisnCatalog.introductionBook ? [Self.hisnIntroductionChapter] : Self.hisnChapters
            return HadithPage(data: page == 1 ? chapters : [], total: chapters.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
        }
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
        if collection == HadithCatalog.hisn {
            let list = book == HisnCatalog.contentBook ? Self.hisnNumbers.map { Self.hisnSample(number: $0) } : []
            return HadithPage(data: page == 1 ? list : [], total: list.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
        }
        if collection == HadithTafsirSource.collection, book == HadithTafsirSource.book {
            let list = Self.tafsirNumbers.map { Self.tafsirSample(number: $0) }
            return HadithPage(data: page == 1 ? list : [], total: list.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
        }
        let start = book == "2" ? 11 : 1
        let list = (start..<(start + 10)).map { Self.sample(collection: collection, number: $0, book: book) }
        return HadithPage(data: page == 1 ? list : [], total: list.count, limit: HadithPaths.pageSize, previous: nil, next: nil)
    }

    func hadith(collection: String, number: String) async throws -> Hadith {
        guard HadithPaths.isValidNumber(number) else { throw HadithError.invalidNumber }
        if let entry = lock.withLock({ saved[HadithBookmark.key(collection: collection, number: number)] }) {
            return entry.hadith
        }
        if collection == HadithCatalog.hisn {
            guard let value = Int(number), Self.hisnNumbers.contains(value) else { throw HadithError.notAvailable }
            return Self.hisnSample(number: value)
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

    // MARK: Hisn al-Muslim placeholders (made up: no real titles, no religious text, no Arabic letters)

    static let hisnTitle = "Sample Duas Collection"
    static let hisnShortIntro = "<p>Sample short intro for testing.</p>"
    static let hisnTransliteration = "Sample transliteration line."
    static let hisnTranslation = "Sample translation line."
    static let hisnReferenceLabel = "Reference:"
    /// Entries 1 to 3 are in chapter "1.00", 4 and 5 in "2.00".
    static let hisnNumbers = 1...5

    static let hisnChapters: [HadithChapter] = [
        hisnChapter(id: "1.00", number: "1", title: "Sample Chapter One"),
        hisnChapter(id: "2.00", number: "2", title: "Sample Chapter Two"),
    ]

    private static func hisnChapter(id: String, number: String, title: String) -> HadithChapter {
        HadithChapter(
            bookNumber: HisnCatalog.contentBook,
            chapterId: id,
            chapter: [
                HadithChapter.Text(lang: "en", chapterNumber: HadithLooseText(number), chapterTitle: title, intro: nil, ending: nil),
                HadithChapter.Text(lang: "ar", chapterNumber: HadithLooseText(number), chapterTitle: "Sample Arabic chapter placeholder", intro: nil, ending: nil),
            ]
        )
    }

    /// The introduction: a raised note number in the text and the note paragraph at its end.
    static let hisnIntroductionChapter = HadithChapter(
        bookNumber: HisnCatalog.introductionBook,
        chapterId: "0.00",
        chapter: [
            HadithChapter.Text(
                lang: "en",
                chapterNumber: HadithLooseText("0"),
                chapterTitle: "Sample Introduction Title",
                intro: "<p>Sample introduction paragraph for testing.<sup>1</sup></p><p><sup>1</sup> Sample note for testing.</p>",
                ending: nil
            ),
            HadithChapter.Text(
                lang: "ar",
                chapterNumber: HadithLooseText("0"),
                chapterTitle: "Sample Arabic chapter placeholder",
                intro: "<p>Sample placeholder for the Arabic introduction.<sup>1</sup></p>",
                ending: nil
            ),
        ]
    )

    static func hisnSample(number: Int) -> Hadith {
        let chapter = number <= 3 ? hisnChapters[0] : hisnChapters[1]
        let englishTitle = chapter.english?.chapterTitle
        let english = "<span class=\"transliteration\">\(hisnTransliteration)</span> "
            + "<span class=\"translation\">\(hisnTranslation)</span> "
            + "<span class=\"reference_label\">\(hisnReferenceLabel)</span> "
            + "<span class=\"hisn_english_reference\">Sample Reference \(number)</span>"
        let arabic = "<p>\(sampleArabicPlaceholder)</p>"
            + "<span class=\"hisn_arabic_instructions\">Sample placeholder for the Arabic instructions.</span>"
        return Hadith(
            collection: HadithCatalog.hisn,
            bookNumber: HisnCatalog.contentBook,
            chapterId: chapter.chapterId,
            hadithNumber: String(number),
            hadith: [
                HadithText(lang: "en", chapterNumber: chapter.english?.chapterNumber, chapterTitle: englishTitle, urn: 300_000 + number, body: english, grades: []),
                HadithText(lang: "ar", chapterNumber: chapter.english?.chapterNumber, chapterTitle: "Sample Arabic chapter placeholder", urn: 400_000 + number, body: arabic, grades: []),
            ]
        )
    }

    // MARK: "Hadith about this surah" placeholders (made up: chapter ids only shaped like the real ones)

    /// Six made-up hadith in the tafsir book: 1 and 2 under surah 1, 3 to 5 under surah 2 in two
    /// chapters, 6 under surah 114. Surah 3 and the rest have none.
    static let tafsirNumbers = 1...6

    static func tafsirChapterId(number: Int) -> String {
        switch number {
        case 1, 2: return "1.01"
        case 3: return "2.01"
        case 4, 5: return "2.02"
        default: return "114.01"
        }
    }

    static func tafsirSample(number: Int) -> Hadith {
        let base = sample(collection: HadithTafsirSource.collection, number: number, book: HadithTafsirSource.book)
        let chapterId = tafsirChapterId(number: number)
        let texts = base.texts.map { text in
            HadithText(
                lang: text.lang,
                chapterNumber: HadithLooseText(chapterId),
                chapterTitle: text.lang == "en" ? "Sample Tafsir Chapter \(chapterId)" : text.chapterTitle,
                urn: text.urn,
                body: text.body,
                grades: text.grades
            )
        }
        return Hadith(
            collection: base.collection,
            bookNumber: base.bookNumber,
            chapterId: chapterId,
            hadithNumber: base.hadithNumber,
            hadith: texts
        )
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

#endif

/// Picks the provider the app uses. Nil means no relay is configured: the home screen says Hadith
/// needs a connection. Inside unit tests and `-FSFixedPhase` runs `RelayConfig.fromBundle()` gives nil;
/// `-FSFakeHadith` gives the fake, also under `-FSFixedPhase`, in Debug builds only.
enum HadithProviderFactory {
    #if DEBUG
    static let fakeArgument = "-FSFakeHadith"
    #endif

    static func live(processInfo: ProcessInfo = .processInfo, bundle: Bundle = .main) -> (any HadithProviding)? {
        #if DEBUG
        if processInfo.arguments.contains(fakeArgument) {
            return FakeHadithProvider()
        }
        #endif
        guard let config = RelayConfig.fromBundle(bundle, processInfo: processInfo) else {
            return nil
        }
        return RelayHadithProvider(client: RelayClient(config: config), store: HadithStore.live())
    }
}
