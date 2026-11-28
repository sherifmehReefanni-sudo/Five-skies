import Foundation

/// One tafsir as `GET /resources/tafsirs` lists it. Name and author are kept exactly as the API gives them.
struct TafsirInfo: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let authorName: String?
    let languageName: String?

    init(id: Int, name: String, authorName: String?, languageName: String?) {
        self.id = id
        self.name = name
        self.authorName = authorName
        self.languageName = languageName
    }

    var isEnglish: Bool {
        languageName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "english"
    }

    /// The author, or nil when the API sends none or only spaces.
    var displayAuthor: String? {
        guard let author = authorName, !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return author
    }

    /// "Tafsir: <name>, through Quran Foundation"
    var creditLine: String {
        "Tafsir: \(name), through Quran Foundation"
    }
}

/// Which tafsir to show. Pure.
enum TafsirChoice {
    /// The English tafsirs of a list, in the API's order.
    static func english(_ list: [TafsirInfo]) -> [TafsirInfo] {
        list.filter(\.isEnglish)
    }

    /// The default English tafsir, by name only (never by a fixed id): one named Ibn Kathir
    /// (an abridged one first), then one named Ma'arif or Maarif, then the first English one.
    /// Nil when the list has no English tafsir.
    static func defaultPick(in list: [TafsirInfo]) -> TafsirInfo? {
        let pool = english(list)
        guard !pool.isEmpty else { return nil }
        let kathir = pool.filter { nameContains($0.name, "Ibn Kathir") }
        if let abridged = kathir.first(where: { nameContains($0.name, "Abridged") }) {
            return abridged
        }
        if let first = kathir.first {
            return first
        }
        if let maarif = pool.first(where: { nameContains($0.name, "Ma'arif") || nameContains($0.name, "Maarif") }) {
            return maarif
        }
        return pool.first
    }

    /// The saved English tafsir when the list still has it, otherwise the default pick.
    static func resolve(in list: [TafsirInfo], savedID: Int?) -> TafsirInfo? {
        let pool = english(list)
        if let savedID, let saved = pool.first(where: { $0.id == savedID }) {
            return saved
        }
        return defaultPick(in: list)
    }

    /// Case and accent insensitive; a curly apostrophe counts as a straight one.
    private static func nameContains(_ name: String, _ needle: String) -> Bool {
        let normalized = name.replacingOccurrences(of: "\u{2019}", with: "'")
        return normalized.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}

/// Remembers only the chosen tafsir's id ("tafsir.selectedID"). The text itself is never stored.
struct TafsirSelectionStore {
    static let key = "tafsir.selectedID"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var savedID: Int? {
        guard defaults.object(forKey: Self.key) != nil else { return nil }
        return defaults.integer(forKey: Self.key)
    }

    func save(id: Int) {
        defaults.set(id, forKey: Self.key)
    }
}

/// Turns the API's commentary HTML into plain text. Pure; the sheet never uses a web view.
enum TafsirPlainText {
    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
    }

    private static let hiddenBlocks = regex("<(script|style)\\b[^>]*>.*?</\\1\\s*>")
    private static let comments = regex("<!--.*?-->")
    private static let whitespaceRun = regex("\\s+")
    private static let lineBreak = regex("<br\\b[^>]*>")
    private static let paragraphTags = regex("</?(p|div|h[1-6]|blockquote|ul|ol|section|article|table|tr)\\b[^>]*>")
    private static let listItemTags = regex("<li\\b[^>]*>")
    private static let anyTag = regex("<[^>]*>")
    private static let entity = regex("&(#[xX][0-9A-Fa-f]{1,6}|#[0-9]{1,7}|[A-Za-z][A-Za-z0-9]{1,9});")

    private static let namedEntities: [String: String] = [
        "amp": "&",
        "quot": "\"",
        "apos": "'",
        "lt": "<",
        "gt": ">",
        "nbsp": " ",
        "ndash": "\u{2013}",
        "mdash": "\u{2014}",
        "lsquo": "\u{2018}",
        "rsquo": "\u{2019}",
        "ldquo": "\u{201C}",
        "rdquo": "\u{201D}",
        "hellip": "\u{2026}",
        "middot": "\u{00B7}",
        "laquo": "\u{00AB}",
        "raquo": "\u{00BB}"
    ]

    /// Tags removed, entities decoded, paragraphs and `<br>` turned into line breaks,
    /// spaces trimmed at line ends and runs of blank lines collapsed to one blank line.
    static func from(html: String) -> String {
        var text = html
        text = replace(hiddenBlocks, in: text, with: " ")
        text = replace(comments, in: text, with: " ")
        // In HTML, raw line breaks and runs of spaces are a single space.
        text = replace(whitespaceRun, in: text, with: " ")
        text = replace(lineBreak, in: text, with: "\n")
        text = replace(paragraphTags, in: text, with: "\n\n")
        text = replace(listItemTags, in: text, with: "\n")
        text = replace(anyTag, in: text, with: "")
        text = decodeEntities(text)

        var lines: [String] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if let last = lines.last, !last.isEmpty {
                    lines.append("")
                }
            } else {
                lines.append(line)
            }
        }
        while lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    /// The text split at blank lines, for the sheet to lay out one paragraph at a time.
    static func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Decodes each entity once, so `&amp;lt;` becomes `&lt;`. Unknown entities are left as they are.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&"), let pattern = entity else { return text }
        let source = text as NSString
        let matches = pattern.matches(in: text, options: [], range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        var output = ""
        var cursor = 0
        for match in matches {
            output += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let whole = source.substring(with: match.range)
            let body = source.substring(with: match.range(at: 1))
            output += decoded(body) ?? whole
            cursor = match.range.location + match.range.length
        }
        output += source.substring(from: cursor)
        return output
    }

    private static func decoded(_ body: String) -> String? {
        if body.hasPrefix("#") {
            let digits = body.dropFirst()
            let value: UInt32?
            if digits.first == "x" || digits.first == "X" {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits, radix: 10)
            }
            guard let value, value != 0, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        return namedEntities[body.lowercased()]
    }

    private static func replace(_ regex: NSRegularExpression?, in text: String, with template: String) -> String {
        guard let regex else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(
            in: text,
            options: [],
            range: range,
            withTemplate: NSRegularExpression.escapedTemplate(for: template)
        )
    }
}

// MARK: - Decoding

/// `GET /resources/tafsirs?language=en`. Entries without an id or a name are dropped; nothing else throws.
struct TafsirListResponse: Decodable, Sendable {
    let tafsirs: [TafsirInfo]

    private enum CodingKeys: String, CodingKey {
        case tafsirs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let entries = (try? container.decodeIfPresent([TafsirInfoDTO].self, forKey: .tafsirs)) ?? nil
        tafsirs = (entries ?? []).compactMap(\.info)
    }
}

/// One element of `tafsirs[]`, keys already converted from snake case. Never throws.
struct TafsirInfoDTO: Decodable, Sendable {
    struct TranslatedName: Decodable, Sendable {
        let name: String?

        private enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            let container = try? decoder.container(keyedBy: CodingKeys.self)
            name = (try? container?.decodeIfPresent(String.self, forKey: .name)) ?? nil
        }
    }

    let id: Int?
    let name: String?
    let authorName: String?
    let languageName: String?
    let translatedName: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case authorName
        case languageName
        case translatedName
    }

    init(from decoder: Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        id = TafsirDecoding.int(container, .id)
        name = (try? container?.decodeIfPresent(String.self, forKey: .name)) ?? nil
        authorName = (try? container?.decodeIfPresent(String.self, forKey: .authorName)) ?? nil
        languageName = (try? container?.decodeIfPresent(String.self, forKey: .languageName)) ?? nil
        let translated = (try? container?.decodeIfPresent(TranslatedName.self, forKey: .translatedName)) ?? nil
        translatedName = translated?.name
    }

    /// The name, or the translated name when the name is missing.
    var info: TafsirInfo? {
        guard let id else { return nil }
        let candidates = [name, translatedName].compactMap { $0 }
        guard let chosen = candidates.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }
        return TafsirInfo(id: id, name: chosen, authorName: authorName, languageName: languageName)
    }
}

/// `GET /verses/by_key/{s}:{a}?tafsirs={id}`. Only `verse.tafsirs[]` is read.
struct TafsirVerseResponse: Decodable, Sendable {
    struct Verse: Decodable, Sendable {
        let tafsirs: [TafsirEntryDTO]

        private enum CodingKeys: String, CodingKey {
            case tafsirs
        }

        init(from decoder: Decoder) throws {
            let container = try? decoder.container(keyedBy: CodingKeys.self)
            tafsirs = ((try? container?.decodeIfPresent([TafsirEntryDTO].self, forKey: .tafsirs)) ?? nil) ?? []
        }
    }

    let verse: Verse?

    private enum CodingKeys: String, CodingKey {
        case verse
    }

    init(from decoder: Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        verse = (try? container?.decodeIfPresent(Verse.self, forKey: .verse)) ?? nil
    }

    /// The raw HTML of the entry whose resource id matches. When no entry carries an id at all
    /// and there is exactly one, that one is taken. Nil when none has text.
    func html(for tafsirID: Int) -> String? {
        let entries = (verse?.tafsirs ?? []).filter { entry in
            guard let text = entry.text else { return false }
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if let match = entries.first(where: { $0.resourceId == tafsirID }) {
            return match.text
        }
        if entries.count == 1, entries[0].resourceId == nil {
            return entries[0].text
        }
        return nil
    }
}

/// One element of `verse.tafsirs[]`. Never throws.
struct TafsirEntryDTO: Decodable, Sendable {
    let text: String?
    let resourceId: Int?
    let resourceName: String?

    private enum CodingKeys: String, CodingKey {
        case text
        case resourceId
        case resourceName
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        text = (try? container?.decodeIfPresent(String.self, forKey: .text)) ?? nil
        resourceId = TafsirDecoding.int(container, .resourceId)
        let resource = (try? container?.decodeIfPresent(String.self, forKey: .resourceName)) ?? nil
        let plain = (try? container?.decodeIfPresent(String.self, forKey: .name)) ?? nil
        resourceName = resource ?? plain
    }
}

enum TafsirDecoding {
    /// An Int, or a String holding one. Nil otherwise.
    static func int<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>?, _ key: Key) -> Int? {
        if let number = (try? container?.decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return number
        }
        if let raw = (try? container?.decodeIfPresent(String.self, forKey: key)) ?? nil {
            return Int(raw.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}
