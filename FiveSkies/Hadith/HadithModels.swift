import Foundation

/// The collections the relay allows (H2, H14) and the ones this round shows (H4).
/// Add a name to `shown` to bring `hisn` or `nawawi40` into the browser.
enum HadithCatalog {
    /// Every collection name the relay route accepts.
    static let allowed: [String] = ["bukhari", "muslim", "hisn", "nawawi40"]
    /// The collections listed on the Hadith home screen this round.
    static let shown: [String] = ["bukhari", "muslim"]
    /// Hisn al-Muslim, shown on its own "Duas and adhkar" screen (H14), never on the Hadith card.
    /// nawawi40 stays out of the app (Fable, Dec 1).
    static let hisn = "hisn"

    /// A plain UI label used until the API's own title has loaded.
    static func fallbackTitle(_ name: String) -> String {
        switch name {
        case "bukhari": return "Sahih al-Bukhari"
        case "muslim": return "Sahih Muslim"
        case HadithCatalog.hisn: return HisnCopy.screenTitle
        default: return name
        }
    }

    static func isAllowed(_ name: String) -> Bool {
        allowed.contains(name)
    }
}

/// Builds the relay paths for the sunnah.com route. Only these paths are ever requested.
enum HadithPaths {
    static let prefix = "/sunnah/v1"
    /// Items per page for every list (H10).
    static let pageSize = 100
    static let maxSegmentLength = 16

    /// True for 1 to 16 ASCII letters or digits, the only book and hadith numbers we send.
    static func isValidSegment(_ value: String) -> Bool {
        guard (1...maxSegmentLength).contains(value.unicodeScalars.count) else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 48...57, 65...90, 97...122:
                return true
            default:
                return false
            }
        }
    }

    static let maxNumberLength = 24

    /// Hadith numbers as sunnah.com sends them (F1 probe, Dec 1): digits, letters, and in Sahih Muslim
    /// also spaces and commas ("8 a", "digits letters, letters"). First and last characters are a letter
    /// or digit. Sent back exactly as given, percent-encoded.
    static func isValidNumber(_ value: String) -> Bool {
        let scalars = Array(value.unicodeScalars)
        guard (1...maxNumberLength).contains(scalars.count),
              let first = scalars.first, let last = scalars.last,
              isASCIIAlphanumeric(first), isASCIIAlphanumeric(last)
        else { return false }
        return scalars.allSatisfy { isASCIIAlphanumeric($0) || $0 == " " || $0 == "," }
    }

    private static func isASCIIAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 48...57, 65...90, 97...122:
            return true
        default:
            return false
        }
    }

    /// "2552a" typed by someone who copied it from the website: digits straight followed by letters.
    /// sunnah.com's API writes these numbers with a space ("2552 a"); nil when the shape is different.
    static func spacedForm(of typed: String) -> String? {
        guard let match = typed.range(of: "^[0-9]{1,6}[A-Za-z]{1,3}$", options: .regularExpression), match == typed.startIndex..<typed.endIndex,
              let split = typed.firstIndex(where: { $0.isLetter })
        else { return nil }
        return "\(typed[..<split]) \(typed[split...])"
    }

    static func collection(_ name: String) throws -> String {
        "\(prefix)/collections/\(try checked(name))"
    }

    static func books(_ name: String, page: Int) throws -> String {
        "\(prefix)/collections/\(try checked(name))/books?limit=\(pageSize)&page=\(try checked(page))"
    }

    static func chapters(_ name: String, book: String, page: Int) throws -> String {
        "\(prefix)/collections/\(try checked(name))/books/\(try encoded(book))/chapters?limit=\(pageSize)&page=\(try checked(page))"
    }

    static func hadiths(_ name: String, book: String, page: Int) throws -> String {
        "\(prefix)/collections/\(try checked(name))/books/\(try encoded(book))/hadiths?limit=\(pageSize)&page=\(try checked(page))"
    }

    static func hadith(_ name: String, number: String) throws -> String {
        "\(prefix)/collections/\(try checked(name))/hadiths/\(try encodedNumber(number))"
    }

    private static func checked(_ name: String) throws -> String {
        guard HadithCatalog.isAllowed(name) else { throw HadithError.unknownCollection }
        return name
    }

    private static func checked(_ page: Int) throws -> Int {
        guard page >= 1 else { throw HadithError.invalidNumber }
        return page
    }

    /// Space becomes %20 and comma %2C; letters and digits stay as they are.
    static func encodedNumber(_ number: String) throws -> String {
        guard isValidNumber(number),
              let value = number.addingPercentEncoding(withAllowedCharacters: asciiAlphanumerics)
        else {
            throw HadithError.invalidNumber
        }
        return value
    }

    private static let asciiAlphanumerics = CharacterSet(charactersIn: "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    private static func encoded(_ segment: String) throws -> String {
        guard isValidSegment(segment),
              let value = segment.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        else {
            throw HadithError.invalidNumber
        }
        return value
    }
}

/// Links back to sunnah.com (H5).
enum HadithLinks {
    static let site = URL(string: "https://sunnah.com")

    /// The hadith's own page. CONFIRMED on the site (link probe, Dec 1): `bukhari:1`, `hisn:1`, and
    /// `muslim:8a` for the API's "8 a" (the site writes it without the space; `muslim:8%20a` is 404).
    /// A number with a comma has no confirmed page form, so it links to its book page (`muslim/1`, CONFIRMED),
    /// or to the site when the book is unknown.
    static func pageURL(collection: String, number: String, book: String? = nil) -> URL? {
        guard HadithCatalog.isAllowed(collection), HadithPaths.isValidNumber(number) else { return nil }
        if number.contains(",") {
            guard let book, HadithPaths.isValidSegment(book) else { return site }
            return URL(string: "https://sunnah.com/\(collection)/\(book)")
        }
        let compact = number.replacingOccurrences(of: " ", with: "")
        guard HadithPaths.isValidSegment(compact) else { return site }
        return URL(string: "https://sunnah.com/\(collection):\(compact)")
    }
}

/// A field the API may send as a string or a number. Kept as the text it was sent as.
struct HadithLooseText: Codable, Hashable, Sendable {
    let value: String

    init(_ value: String) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            value = text
        } else if let number = try? container.decode(Int.self) {
            value = String(number)
        } else if let number = try? container.decode(Double.self) {
            value = String(number)
        } else {
            throw DecodingError.typeMismatch(
                String.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Not text or a number")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// `GET /collections/{name}`.
struct HadithCollectionInfo: Codable, Hashable, Sendable {
    struct Text: Codable, Hashable, Sendable {
        let lang: String?
        let title: String?
        let shortIntro: String?
    }

    let name: String?
    let hasBooks: String?
    let hasChapters: String?
    let totalHadith: Int?
    let totalAvailableHadith: Int?
    let collection: [Text]?

    /// The English title as the API gives it, or nil.
    var englishTitle: String? {
        guard let title = collection?.first(where: { $0.lang == "en" })?.title,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return title
    }
}

/// The list wrapper: `data`, `total`, `limit`, `previous`, `next`.
struct HadithPage<Item: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    let data: [Item]?
    let total: Int?
    let limit: Int?
    let previous: Int?
    let next: Int?

    init(data: [Item]?, total: Int? = nil, limit: Int? = nil, previous: Int? = nil, next: Int? = nil) {
        self.data = data
        self.total = total
        self.limit = limit
        self.previous = previous
        self.next = next
    }

    var items: [Item] { data ?? [] }
}

/// One book of a collection.
struct HadithBook: Codable, Hashable, Sendable {
    struct Name: Codable, Hashable, Sendable {
        let lang: String?
        let name: String?
    }

    let bookNumber: String?
    let book: [Name]?
    let hadithStartNumber: Int?
    let hadithEndNumber: Int?
    let numberOfHadith: Int?

    var englishName: String? {
        book?.first(where: { $0.lang == "en" })?.name
    }
}

/// One chapter of a book.
struct HadithChapter: Codable, Hashable, Sendable {
    struct Text: Codable, Hashable, Sendable {
        let lang: String?
        let chapterNumber: HadithLooseText?
        let chapterTitle: String?
        let intro: String?
        let ending: String?
    }

    let bookNumber: String?
    let chapterId: String?
    let chapter: [Text]?

    var english: Text? {
        chapter?.first(where: { $0.lang == "en" })
    }
}

/// One grade as the API gives it.
struct HadithGrade: Codable, Hashable, Sendable {
    let grade: String?
    let gradedBy: String?

    enum CodingKeys: String, CodingKey {
        case grade
        case gradedBy = "graded_by"
    }

    init(grade: String?, gradedBy: String?) {
        self.grade = grade
        self.gradedBy = gradedBy
    }
}

/// One language side of a hadith.
struct HadithText: Codable, Hashable, Sendable {
    let lang: String?
    let chapterNumber: HadithLooseText?
    let chapterTitle: String?
    let urn: Int?
    let body: String?
    let grades: [HadithGrade]?
}

/// One hadith: the reference fields and its `en` and `ar` sides.
struct Hadith: Codable, Hashable, Sendable {
    let collection: String?
    let bookNumber: String?
    let chapterId: String?
    let hadithNumber: String?
    let hadith: [HadithText]?

    var texts: [HadithText] { hadith ?? [] }
    var english: HadithText? { texts.first(where: { $0.lang == "en" }) }
    var arabic: HadithText? { texts.first(where: { $0.lang == "ar" }) }
}

/// The single hadith answer. Read as a hadith object, or as a list wrapper holding one.
struct HadithSingleResponse: Decodable, Sendable {
    let hadith: Hadith?

    init(from decoder: Decoder) throws {
        if let direct = try? Hadith(from: decoder), !direct.texts.isEmpty {
            hadith = direct
        } else if let page = try? HadithPage<Hadith>(from: decoder), let first = page.items.first {
            hadith = first
        } else {
            hadith = nil
        }
    }
}

/// The grade lines (Fable answer 2): what the API gives and nothing more.
enum HadithGradeText {
    /// "Grade: {grade} ({graded_by})" with a grader, "Grade: {grade}" without. Empty grades give no line.
    static func englishLines(_ grades: [HadithGrade]?) -> [String] {
        (grades ?? []).compactMap { grade in
            guard let text = nonEmpty(grade.grade) else { return nil }
            if let grader = nonEmpty(grade.gradedBy) {
                return "Grade: \(text) (\(grader))"
            }
            return "Grade: \(text)"
        }
    }

    /// The Arabic side's grade, as given, with its grader in brackets when one is given.
    static func arabicLines(_ grades: [HadithGrade]?) -> [String] {
        (grades ?? []).compactMap { grade in
            guard let text = nonEmpty(grade.grade) else { return nil }
            if let grader = nonEmpty(grade.gradedBy) {
                return "\(text) (\(grader))"
            }
            return text
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }
}

/// A saved hadith: the reference only. The hadith itself is kept on the device by `HadithStore`.
struct HadithBookmark: Codable, Hashable, Identifiable, Sendable {
    let collection: String
    let number: String
    let collectionTitle: String
    let savedAt: Date

    var id: String { HadithBookmark.key(collection: collection, number: number) }
    var reference: String { "\(collectionTitle) \(number)" }

    static func key(collection: String, number: String) -> String {
        "\(collection):\(number)"
    }
}

/// Everything that can go wrong, each with one calm line for the person.
enum HadithError: Error, Equatable, Sendable {
    /// 404: sunnah.com has no such item.
    case notAvailable
    /// 503 daily limit at the relay.
    case resting
    /// 429.
    case rateLimited
    /// 401, 403, 502 and other server trouble.
    case unavailable
    /// No connection.
    case offline
    /// No relay configured.
    case notConnected
    /// A book or hadith number that is not 1 to 16 letters or digits.
    case invalidNumber
    /// A collection outside the relay's allow list.
    case unknownCollection
    /// An answer we could not read.
    case decoding

    static func from(_ error: Error) -> HadithError {
        if let hadith = error as? HadithError {
            return hadith
        }
        guard let relay = error as? RelayError else { return .unavailable }
        switch relay {
        case .client(let status, _) where status == 404:
            return .notAvailable
        case .server(let status) where status == 503:
            return .resting
        case .rateLimited:
            return .rateLimited
        case .unauthorized, .server:
            return .unavailable
        case .transport:
            return .offline
        case .notConfigured:
            return .notConnected
        case .decoding:
            return .decoding
        case .invalidPath:
            return .invalidNumber
        case .client:
            return .unavailable
        }
    }

    var userMessage: String {
        switch self {
        case .notAvailable:
            return "This hadith is not available from sunnah.com."
        case .resting:
            return "Hadith from sunnah.com is resting for today. Try again later."
        case .rateLimited:
            return "Too many requests. Try again in a minute."
        case .unavailable:
            return "Hadith is not available right now. Try again later."
        case .offline:
            return "No connection. Try again when you are online."
        case .notConnected:
            return HadithCopy.needsConnection
        case .invalidNumber:
            return "Use letters and digits only, like 25 or 25a."
        case .unknownCollection, .decoding:
            return "Something went wrong. Try again."
        }
    }

    static func message(for error: Error) -> String {
        from(error).userMessage
    }
}

/// Fixed lines of our own on the Hadith screens.
enum HadithCopy {
    static let needsConnection = "Hadith needs a connection to the Five Skies service."
    static let englishCredit = "English as published by sunnah.com"
    static let fromSunnah = "From sunnah.com"

    /// The credit line under one entry: Hisn al-Muslim sends the transliteration and translation
    /// together, so its line is "As published by sunnah.com"; Bukhari and Muslim keep the English line.
    static func credit(for collection: String) -> String {
        collection == HadithCatalog.hisn ? HisnCopy.credit : englishCredit
    }
}
