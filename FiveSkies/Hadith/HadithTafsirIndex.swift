import Foundation

/// "Hadith about this surah": the hadith of Sahih al-Bukhari's Book of Tafsir (book 65 on sunnah.com),
/// grouped by surah the way sunnah.com publishes them (Fable, Dec 2).
///
/// The chapter ids of that book have the form `<surah>.<two digits>`. The whole number in front is the
/// surah. This is sunnah.com's own structure, not a judgement of ours. Surah level only: no verse links.
/// Sahih Muslim's tafsir book has no such markers and is not used here.
enum HadithTafsirSource {
    static let collection = "bukhari"
    static let book = "65"
    static let surahs = 1...114

    /// The surah a chapter id of book 65 belongs to, or nil when the id does not have the published
    /// form: one to three digits, a dot, then one to four digits, with the first part from 1 to 114.
    static func surah(fromChapterId chapterId: String?) -> Int? {
        guard let chapterId else { return nil }
        let trimmed = chapterId.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let whole = String(parts[0])
        let fraction = String(parts[1])
        guard (1...3).contains(whole.unicodeScalars.count), isASCIIDigits(whole),
              (1...4).contains(fraction.unicodeScalars.count), isASCIIDigits(fraction),
              let value = Int(whole), surahs.contains(value)
        else { return nil }
        return value
    }

    /// The surah of one hadith of book 65, from its chapter id.
    static func surah(of hadith: Hadith) -> Int? {
        surah(fromChapterId: hadith.chapterId)
    }

    /// The hadith on one page that sit under the given surah, in the API's order.
    static func hadiths(_ hadiths: [Hadith], inSurah surah: Int) -> [Hadith] {
        hadiths.filter { self.surah(of: $0) == surah }
    }

    /// True when a page already reaches past the surah, so no later page can hold more of it.
    /// The chapter ids of book 65 never go down (probe, Dec 2).
    static func isPast(surah: Int, page hadiths: [Hadith]) -> Bool {
        guard let highest = hadiths.compactMap({ self.surah(of: $0) }).max() else { return false }
        return highest > surah
    }

    private static func isASCIIDigits(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.allSatisfy { (48...57).contains($0.value) }
    }
}

/// A small map of book 65 kept on the device: for each page seen, the hadith numbers and chapter ids
/// on it. Numbers and ids only, never any text. It lets a later visit ask only for the pages a surah needs.
struct HadithTafsirIndex: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        let number: String
        let chapterId: String
    }

    /// One page of the book as it was seen.
    struct Page: Codable, Equatable, Sendable {
        let page: Int
        let entries: [Entry]
    }

    /// Seven days: the map is thrown away and built again after that.
    static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    /// When this map was started.
    let fetchedAt: Date
    private(set) var pages: [Page]
    /// The number of the book's last page, once it has been seen.
    private(set) var lastPage: Int?

    init(fetchedAt: Date, pages: [Page] = [], lastPage: Int? = nil) {
        self.fetchedAt = fetchedAt
        self.pages = pages
        self.lastPage = lastPage
    }

    /// True from seven days after the map was started, and for a date in the future.
    func isStale(now: Date) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        return age < 0 || age >= Self.maxAge
    }

    /// True when every page from 1 to the last one has been seen.
    var isComplete: Bool {
        guard let lastPage, lastPage >= 1 else { return false }
        let seen = Set(pages.map(\.page))
        return (1...lastPage).allSatisfy { seen.contains($0) }
    }

    /// Remembers one page. Hadith without a number or a chapter id are left out.
    mutating func record(page: Int, hadiths: [Hadith], isLast: Bool) {
        guard page >= 1 else { return }
        let entries: [Entry] = hadiths.compactMap { hadith in
            guard let number = hadith.hadithNumber, let chapterId = hadith.chapterId else { return nil }
            return Entry(number: number, chapterId: chapterId)
        }
        pages.removeAll { $0.page == page }
        pages.append(Page(page: page, entries: entries))
        pages.sort { $0.page < $1.page }
        if isLast {
            lastPage = page
        }
    }

    /// The pages that hold a hadith of the surah, lowest first.
    func pages(forSurah surah: Int) -> [Int] {
        pages
            .filter { page in
                page.entries.contains { HadithTafsirSource.surah(fromChapterId: $0.chapterId) == surah }
            }
            .map(\.page)
            .sorted()
    }

    /// The hadith numbers listed under the surah, in page order.
    func numbers(forSurah surah: Int) -> [String] {
        pages
            .sorted { $0.page < $1.page }
            .flatMap(\.entries)
            .filter { HadithTafsirSource.surah(fromChapterId: $0.chapterId) == surah }
            .map(\.number)
    }
}

/// Keeps the map in UserDefaults (`hadith.tafsirIndex`). A map older than seven days is removed.
final class HadithTafsirIndexStore: @unchecked Sendable {
    static let key = "hadith.tafsirIndex"

    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults
        self.now = now
    }

    /// The stored map when it is younger than seven days, or nil.
    func load() -> HadithTafsirIndex? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: Self.key),
              let index = try? JSONDecoder().decode(HadithTafsirIndex.self, from: data)
        else { return nil }
        guard !index.isStale(now: now()) else {
            defaults.removeObject(forKey: Self.key)
            return nil
        }
        return index
    }

    /// The stored map, or an empty one started now.
    func loadOrStart() -> HadithTafsirIndex {
        load() ?? HadithTafsirIndex(fetchedAt: now())
    }

    func save(_ index: HadithTafsirIndex) {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? JSONEncoder().encode(index) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: Self.key)
    }
}

/// Loads the hadith of one surah from book 65 through the usual provider, so the device copy and the
/// relay's rules (H3, H10, H11) apply unchanged. Nothing is fetched until a person opens the list.
///
/// With a full map it asks only for the pages that hold the surah. Without one it reads the book's
/// pages in order, one call each, and stops at the first page that reaches past the surah.
struct HadithTafsirLoader: Sendable {
    /// A guard against a paging answer that never ends. Book 65 has 5 pages of 100.
    static let maxPages = 20

    let provider: any HadithProviding
    /// Nil keeps no map (made-up data in UI tests).
    let indexStore: HadithTafsirIndexStore?

    init(provider: any HadithProviding, indexStore: HadithTafsirIndexStore?) {
        self.provider = provider
        self.indexStore = indexStore
    }

    func hadiths(forSurah surah: Int) async throws -> [Hadith] {
        guard HadithTafsirSource.surahs.contains(surah) else { return [] }
        var index = indexStore?.loadOrStart() ?? HadithTafsirIndex(fetchedAt: Date())

        if index.isComplete {
            var found: [Hadith] = []
            for page in index.pages(forSurah: surah) {
                try Task.checkCancellation()
                let answer = try await provider.hadiths(
                    collection: HadithTafsirSource.collection,
                    book: HadithTafsirSource.book,
                    page: page
                )
                found += HadithTafsirSource.hadiths(answer.items, inSurah: surah)
            }
            return found
        }

        var found: [Hadith] = []
        var page = 1
        var pagesRead = 0
        while pagesRead < Self.maxPages {
            try Task.checkCancellation()
            let answer = try await provider.hadiths(
                collection: HadithTafsirSource.collection,
                book: HadithTafsirSource.book,
                page: page
            )
            pagesRead += 1
            let items = answer.items
            let next = answer.next
            let isLast = items.isEmpty || next == nil
            index.record(page: page, hadiths: items, isLast: isLast)
            indexStore?.save(index)
            found += HadithTafsirSource.hadiths(items, inSurah: surah)
            if isLast || HadithTafsirSource.isPast(surah: surah, page: items) {
                break
            }
            guard let next, next > page else { break }
            page = next
        }
        return found
    }
}

/// Fixed lines of our own on the "Hadith about this surah" screens.
enum HadithTafsirCopy {
    static let entryTitle = "Hadith about this surah"
    static let entryCaption = "From Sahih al-Bukhari, Book of Tafsir"
    static let homeTitle = "Tafsir by surah"
    static let empty = "Sahih al-Bukhari's Book of Tafsir has no hadith listed under this surah."
    static let grouping = "Grouped by surah as in Sahih al-Bukhari's Book of Tafsir on sunnah.com."
    static let pickerHint = "Choose a surah."

    /// The book's own page on sunnah.com (the `collection/book` form, CONFIRMED Dec 1 for another book).
    static let bookURL = URL(string: "https://sunnah.com/\(HadithTafsirSource.collection)/\(HadithTafsirSource.book)")

    static func surahLabel(_ surah: Int) -> String {
        "Surah \(surah)"
    }
}
