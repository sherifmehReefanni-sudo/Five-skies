import Foundation

/// Where the person last read in one collection: the reference only, never the hadith itself.
struct HadithResume: Codable, Hashable, Sendable {
    let collection: String
    let number: String
    /// The book the hadith sits in, when the API gave one.
    let bookNumber: String?
    let openedAt: Date
}

/// "Continue where you left off" for each collection on the Hadith card. One small entry per
/// collection in UserDefaults (`hadith.resume`): the collection name, the hadith number and its book
/// number. No hadith text is stored here.
final class HadithResumeStore: @unchecked Sendable {
    static let key = "hadith.resume"

    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults
        self.now = now
    }

    /// True for a reference this store keeps: a collection on the Hadith card and a number the API could send.
    static func isKept(collection: String, number: String) -> Bool {
        HadithCatalog.shown.contains(collection) && HadithPaths.isValidNumber(number)
    }

    func resume(collection: String) -> HadithResume? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = load()[collection], Self.isKept(collection: entry.collection, number: entry.number) else {
            return nil
        }
        return entry
    }

    /// Remembers the hadith just opened. Other collections (Hisn al-Muslim) and odd numbers are ignored.
    func note(collection: String, number: String, book: String?) {
        guard Self.isKept(collection: collection, number: number) else { return }
        lock.lock()
        defer { lock.unlock() }
        var all = load()
        let keptBook = book.flatMap { HadithPaths.isValidSegment($0) ? $0 : nil }
        all[collection] = HadithResume(collection: collection, number: number, bookNumber: keptBook, openedAt: now())
        save(all)
    }

    func clear(collection: String) {
        lock.lock()
        defer { lock.unlock() }
        var all = load()
        all[collection] = nil
        save(all)
    }

    private func load() -> [String: HadithResume] {
        guard let data = defaults.data(forKey: Self.key),
              let all = try? JSONDecoder().decode([String: HadithResume].self, from: data)
        else { return [:] }
        return all
    }

    private func save(_ all: [String: HadithResume]) {
        guard let data = try? JSONEncoder().encode(all) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

/// Plain lines of our own for the library screens: counts as the API gives them and nothing else.
enum HadithLibraryText {
    static let goToTitle = "Go to hadith number"
    static let continueTitle = "Continue where you left off"

    /// 7277 becomes "7,277". Negative numbers are shown as zero.
    static func grouped(_ value: Int) -> String {
        let digits = Array(String(max(0, value)))
        var out = ""
        for (index, digit) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 {
                out.append(",")
            }
            out.append(digit)
        }
        return out
    }

    /// "7,277 hadith". The word is the same for one and for many.
    static func hadithCount(_ count: Int) -> String {
        "\(grouped(count)) hadith"
    }

    static func bookCount(_ count: Int) -> String {
        count == 1 ? "1 book" : "\(grouped(count)) books"
    }

    /// The count sunnah.com can serve: `totalAvailableHadith`, or `totalHadith` when that is missing.
    static func availableCount(_ info: HadithCollectionInfo?) -> Int? {
        guard let info else { return nil }
        if let available = info.totalAvailableHadith, available > 0 { return available }
        if let total = info.totalHadith, total > 0 { return total }
        return nil
    }

    /// "7,277 hadith in 97 books", or the part the API gave. Nil when it gave neither.
    static func collectionLine(info: HadithCollectionInfo?, books: Int?) -> String? {
        let hadith = availableCount(info)
        let bookTotal = books.flatMap { $0 > 0 ? $0 : nil }
        switch (hadith, bookTotal) {
        case let (hadith?, bookTotal?):
            return "\(hadithCount(hadith)) in \(bookCount(bookTotal))"
        case let (hadith?, nil):
            return hadithCount(hadith)
        case let (nil, bookTotal?):
            return bookCount(bookTotal)
        case (nil, nil):
            return nil
        }
    }

    /// Under one book's name: "7 hadith, numbers 1 to 7". The range shows only when the API gave a
    /// start above zero and an end that is not before it.
    static func bookLine(_ book: HadithBook) -> String? {
        let range = numberRange(start: book.hadithStartNumber, end: book.hadithEndNumber)
        if let count = book.numberOfHadith, count >= 0 {
            if count > 0, let range {
                return "\(hadithCount(count)), \(range)"
            }
            return hadithCount(count)
        }
        return range
    }

    static func numberRange(start: Int?, end: Int?) -> String? {
        guard let start, let end, start > 0, end >= start else { return nil }
        return start == end ? "number \(grouped(start))" : "numbers \(grouped(start)) to \(grouped(end))"
    }

    /// The typed number with the spaces around it removed, or nil when it is empty or not a shape
    /// sunnah.com uses. Never changed beyond that.
    static func goToNumber(_ typed: String) -> String? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, HadithPaths.isValidNumber(trimmed) else { return nil }
        return trimmed
    }

    /// "Sahih Sample 12", the line under "Continue where you left off".
    static func reference(collectionTitle: String, number: String) -> String {
        "\(collectionTitle) \(number)"
    }

    /// The saved hadith of one collection, in the order given.
    static func saved(_ bookmarks: [HadithBookmark], in collection: String) -> [HadithBookmark] {
        bookmarks.filter { $0.collection == collection }
    }
}

/// What the share action sends: the hadith's own sunnah.com page link. Never the text.
enum HadithShare {
    /// The page of this hadith (or of its book when the number has no page form of its own).
    /// Nil when only the site's front page would be left, so nothing misleading is shared.
    static func url(collection: String, number: String, book: String?) -> URL? {
        guard let url = HadithLinks.pageURL(collection: collection, number: number, book: book),
              url != HadithLinks.site
        else { return nil }
        return url
    }

    /// A book row built from a hadith's own book number, to open that book from one hadith.
    static func book(of hadith: Hadith) -> HadithBook? {
        guard let number = hadith.bookNumber, HadithPaths.isValidSegment(number) else { return nil }
        return HadithBook(bookNumber: number, book: nil, hadithStartNumber: nil, hadithEndNumber: nil, numberOfHadith: nil)
    }
}
