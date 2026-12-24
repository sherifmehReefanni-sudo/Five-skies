import Foundation

/// The stories document the relay serves at `/app-content/v1/stories.json` (schema version 1).
/// The text is written for the app and lives only on the relay and in the device copy.
/// It is never in the repository, and nothing here types any of it.
struct StoriesDocument: Codable, Equatable, Sendable {
    static let supportedVersion = 1

    let version: Int
    /// "YYYY-MM-DD", as sent.
    let updated: String
    /// False until a scholar has read the text. Missing counts as false.
    let reviewed: Bool
    let collections: [StoryCollection]
    /// The words of the filmed lessons. Optional: missing, damaged or from a later app is no lessons,
    /// and the stories open all the same.
    let lessons: LessonContent?

    init(version: Int, updated: String, reviewed: Bool, collections: [StoryCollection], lessons: LessonContent? = nil) {
        self.version = version
        self.updated = updated
        self.reviewed = reviewed
        self.collections = collections
        self.lessons = lessons
    }

    private enum CodingKeys: String, CodingKey {
        case version, updated, reviewed, collections, lessons
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        updated = try container.decodeIfPresent(String.self, forKey: .updated) ?? ""
        reviewed = try container.decodeIfPresent(Bool.self, forKey: .reviewed) ?? false
        collections = try container.decode([StoryCollection].self, forKey: .collections)
        lessons = try? container.decodeIfPresent(LessonContent.self, forKey: .lessons)
    }

    /// Decodes a relay answer. Throws `StoriesDecodeError.unsupportedVersion` for any version but 1.
    static func decode(_ data: Data) throws -> StoriesDocument {
        let document: StoriesDocument
        do {
            document = try JSONDecoder().decode(StoriesDocument.self, from: data)
        } catch {
            throw StoriesDecodeError.malformed
        }
        guard document.version == supportedVersion else {
            throw StoriesDecodeError.unsupportedVersion(document.version)
        }
        return document
    }

    /// Collections in the app's fixed order, known ids only, and only those with something to read.
    var shownCollections: [StoryCollection] {
        StoryCollectionKind.allCases.compactMap { kind in
            collections.first { $0.id == kind.rawValue && !$0.items.isEmpty }
        }
    }

    func collection(_ id: String) -> StoryCollection? {
        collections.first { $0.id == id }
    }

    var storyCount: Int {
        shownCollections.reduce(0) { $0 + $1.items.count }
    }
}

enum StoriesDecodeError: Error, Equatable {
    case malformed
    case unsupportedVersion(Int)
}

/// The six collection ids of schema version 1, in the order the home screen shows them.
enum StoryCollectionKind: String, CaseIterable, Sendable {
    case prophets, sahaba, seerah, history, lessons, howto

    /// The heading the app shows for the group. Plain labels of ours, not religious wording.
    var groupTitle: String {
        switch self {
        case .prophets: return "Stories of the prophets"
        case .sahaba: return "Companions"
        case .seerah: return "Life of the Prophet"
        case .history: return "History"
        case .lessons: return "Lessons"
        case .howto: return "How to: wudu and prayer"
        }
    }

    var symbol: String {
        switch self {
        case .prophets: return "person.2"
        case .sahaba: return "person.3"
        case .seerah: return "text.book.closed"
        case .history: return "clock.arrow.circlepath"
        case .lessons: return "lightbulb"
        case .howto: return "list.number"
        }
    }
}

struct StoryCollection: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let intro: String?
    let items: [Story]

    init(id: String, title: String, intro: String?, items: [Story]) {
        self.id = id
        self.title = title
        self.intro = intro
        self.items = items
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, intro, items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        intro = try container.decodeIfPresent(String.self, forKey: .intro)
        items = try container.decodeIfPresent([Story].self, forKey: .items) ?? []
    }

    var kind: StoryCollectionKind? { StoryCollectionKind(rawValue: id) }
}

struct Story: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String?
    let minutes: Int?
    let sections: [StorySection]

    init(id: String, title: String, subtitle: String?, minutes: Int?, sections: [StorySection]) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.minutes = minutes
        self.sections = sections
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, minutes, sections
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
        minutes = try container.decodeIfPresent(Int.self, forKey: .minutes)
        sections = try container.decodeIfPresent([StorySection].self, forKey: .sections) ?? []
    }

    /// "6 min read", or nil when the document gives no usable number.
    var minutesText: String? {
        guard let minutes, minutes > 0 else { return nil }
        return "\(minutes) min read"
    }
}

struct StorySection: Codable, Equatable, Sendable {
    let heading: String?
    let paragraphs: [StoryParagraph]
    /// Optional id of the small drawing a how-to step shows, as sent ("bow", "wash-face", ...).
    /// The content chooses it; the app never works it out from the words. Missing in most content.
    /// Read it through `guideFigure`, which treats an unknown id as no drawing.
    let figure: String?

    init(heading: String?, paragraphs: [StoryParagraph], figure: String? = nil) {
        self.heading = heading
        self.paragraphs = paragraphs
        self.figure = figure
    }

    private enum CodingKeys: String, CodingKey {
        case heading, paragraphs, figure
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        heading = try container.decodeIfPresent(String.self, forKey: .heading)
        paragraphs = try container.decodeIfPresent([StoryParagraph].self, forKey: .paragraphs) ?? []
        // Tolerant: a figure that is not a string (or is missing) is simply no figure.
        figure = try? container.decodeIfPresent(String.self, forKey: .figure)
    }
}

struct StoryParagraph: Codable, Equatable, Sendable {
    let text: String
    let refs: [StoryRef]

    init(text: String, refs: [StoryRef]) {
        self.text = text
        self.refs = refs
    }

    private enum CodingKeys: String, CodingKey {
        case text, refs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        refs = try container.decodeIfPresent([StoryRef].self, forKey: .refs) ?? []
    }
}

/// One reference under a paragraph: a Quran passage or a hadith by collection and number.
/// Fields the type does not use stay nil. An unknown type decodes and is simply not shown.
struct StoryRef: Codable, Hashable, Sendable {
    static let quranType = "quran"
    static let hadithType = "hadith"
    static let suraRange = 1...114

    let type: String
    let sura: Int?
    let first: Int?
    let last: Int?
    let collection: String?
    let number: String?
    let verified: Bool?

    init(
        type: String,
        sura: Int? = nil,
        first: Int? = nil,
        last: Int? = nil,
        collection: String? = nil,
        number: String? = nil,
        verified: Bool? = nil
    ) {
        self.type = type
        self.sura = sura
        self.first = first
        self.last = last
        self.collection = collection
        self.number = number
        self.verified = verified
    }

    static func quran(sura: Int, first: Int, last: Int? = nil) -> StoryRef {
        StoryRef(type: quranType, sura: sura, first: first, last: last)
    }

    static func hadith(collection: String, number: String, verified: Bool? = nil) -> StoryRef {
        StoryRef(type: hadithType, collection: collection, number: number, verified: verified)
    }

    private enum CodingKeys: String, CodingKey {
        case type, sura, first, last, collection, number, verified
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? ""
        sura = try? container.decodeIfPresent(Int.self, forKey: .sura)
        first = try? container.decodeIfPresent(Int.self, forKey: .first)
        last = try? container.decodeIfPresent(Int.self, forKey: .last)
        collection = try? container.decodeIfPresent(String.self, forKey: .collection)
        if let text = try? container.decodeIfPresent(String.self, forKey: .number) {
            number = text
        } else if let value = try? container.decodeIfPresent(Int.self, forKey: .number) {
            // A number sent as 3326 instead of "3326".
            number = String(value)
        } else {
            number = nil
        }
        verified = try? container.decodeIfPresent(Bool.self, forKey: .verified)
    }

    /// What the reader can do with this reference.
    enum Target: Equatable, Sendable {
        /// A passage: sura 1 to 114, first at least 1, first not after last.
        /// Whether the ayahs exist in that sura is checked against the bundled text when shown.
        case quran(AyahRange)
        case hadith(collection: String, number: String, verified: Bool)
    }

    /// The checked target, or nil when the reference is out of range, incomplete or of an unknown type.
    var target: Target? {
        switch type {
        case Self.quranType:
            guard let sura, let first, Self.suraRange.contains(sura), first >= 1 else { return nil }
            let end = last ?? first
            guard first <= end else { return nil }
            return .quran(AyahRange(sura: sura, first: first, last: end))
        case Self.hadithType:
            guard let collection, let number,
                  StoriesRules.hadithCollections.contains(collection),
                  HadithPaths.isValidNumber(number)
            else { return nil }
            return .hadith(collection: collection, number: number, verified: verified ?? false)
        default:
            return nil
        }
    }

    var isValid: Bool { target != nil }
}

/// Small fixed rules for stories content.
enum StoriesRules {
    /// The hadith collections a story may point at: the ones the Hadith browser shows.
    static var hadithCollections: [String] { HadithCatalog.shown }

    /// A stable key for one story, used for reading progress: "prophets/adam".
    static func storyKey(collection: String, story: String) -> String {
        "\(collection)/\(story)"
    }
}

extension StoriesDocument {
    /// How many references the reader could not open (out of range, incomplete or unknown type).
    /// Shown on the draft settings screen so the owner sees bad references before review.
    func invalidRefCount() -> Int {
        var count = 0
        for collection in collections {
            for story in collection.items {
                for section in story.sections {
                    for paragraph in section.paragraphs {
                        count += paragraph.refs.filter { !$0.isValid }.count
                    }
                }
            }
        }
        return count
    }
}
