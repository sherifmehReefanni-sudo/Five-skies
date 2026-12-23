import Foundation

/// Hisn al-Muslim ("Duas and adhkar") through sunnah.com (H14; Fable, HANDOFF "Fable decision on the
/// Hisn al-Muslim spans", Dec 1, 2026). The probe found two books: "introduction" (no entries, one
/// chapter whose intro is the collection's introduction with its notes at the end) and "1" (268 entries
/// in 132 chapters).
enum HisnCatalog {
    static let collection = HadithCatalog.hisn
    /// The book whose single chapter carries the introduction.
    static let introductionBook = "introduction"
    /// The book with every entry and chapter.
    static let contentBook = "1"
    /// 132 chapters at 100 a page: two calls, never more.
    static let maxChapterPages = 2
    /// 268 entries at 100 a page: three pages, never more.
    static let maxEntryPages = 3
}

/// Fixed lines of our own on the Duas and adhkar screens. Titles and intros come from sunnah.com.
enum HisnCopy {
    static let screenTitle = "Duas and adhkar"
    static let credit = "As published by sunnah.com"
    static let cardFallback = "From sunnah.com"
    static let needsConnection = "Duas and adhkar needs a connection to the Five Skies service."
    static let noEntries = "This chapter has no entries from sunnah.com."
    static let introduction = "Introduction"
    static let filterPlaceholder = "Filter chapters"
    static let noMatches = "No chapter titles match."
    static let savedEmpty = "Entries you save show here."
    static let notAvailable = "This is not available from sunnah.com right now."
}

/// One chapter in the list. The id is its place in the whole list, also while a filter is on.
struct HisnChapterRow: Identifiable, Equatable {
    let id: Int
    let chapter: HadithChapter
}

/// Chapter titles and the on-device filter. Pure, for tests.
enum HisnChapters {
    /// The chapter's English title as published, read through `HadithMarkup`, or nil when empty.
    static func title(_ chapter: HadithChapter) -> String? {
        guard let raw = chapter.english?.chapterTitle else { return nil }
        let text = HadithMarkup.plainText(raw)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    /// The title shown on a row: theirs, or "Chapter {their number}" when they sent no title.
    static func rowTitle(_ chapter: HadithChapter) -> String {
        if let title = title(chapter) { return title }
        if let number = chapter.english?.chapterNumber?.value, !number.isEmpty {
            return "Chapter \(number)"
        }
        return "Chapter"
    }

    /// One language side's intro as sent, or nil when it is missing or empty.
    static func intro(_ chapter: HadithChapter?, lang: String) -> String? {
        guard let raw = chapter?.chapter?.first(where: { $0.lang == lang })?.intro,
              !HadithMarkup.paragraphs(raw).isEmpty
        else { return nil }
        return raw
    }

    /// `https://sunnah.com/hisn:{number}` (CONFIRMED by the link probe), through `HadithLinks.pageURL`.
    static func pageURL(_ hadith: Hadith) -> URL? {
        guard let number = hadith.hadithNumber, !number.isEmpty else { return nil }
        return HadithLinks.pageURL(collection: HisnCatalog.collection, number: number, book: hadith.bookNumber)
    }

    /// The chapters whose title contains the query, ignoring case and accents, in their order.
    /// An empty query keeps every chapter. Only the titles already on the device are searched.
    static func rows(_ chapters: [HadithChapter], query: String) -> [HisnChapterRow] {
        let all = chapters.enumerated().map { HisnChapterRow(id: $0.offset, chapter: $0.element) }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return all }
        return all.filter { row in
            guard let title = title(row.chapter) else { return false }
            return title.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

/// Finds one chapter's entries in the book "1" hadiths route, 100 per page, by `chapterId`. Pure, for tests.
enum HisnPaging {
    /// Loads page 1, then the next page only while the chapter may continue past the page: its last item
    /// is in the chapter, or the chapter was not reached yet and `next` exists. Stops as soon as an item
    /// from a later chapter appears or pages end, and never asks for more than `maxPages` pages.
    static func entries(
        chapterId: String,
        order: [String],
        maxPages: Int = HisnCatalog.maxEntryPages,
        fetch: (Int) async throws -> HadithPage<Hadith>
    ) async throws -> [Hadith] {
        var found: [Hadith] = []
        var page = 1
        while page <= maxPages {
            let answer = try await fetch(page)
            var sawLater = false
            for item in answer.items {
                if item.chapterId == chapterId {
                    found.append(item)
                } else if isLater(item.chapterId, than: chapterId, order: order) {
                    sawLater = true
                    break
                }
            }
            guard !sawLater, !answer.items.isEmpty, let next = answer.next, next > page else { break }
            let lastIsTarget = answer.items.last?.chapterId == chapterId
            guard lastIsTarget || found.isEmpty else { break }
            page = next
        }
        return found
    }

    /// True when `id` comes after `target`: by the chapter list's order when both are in it,
    /// otherwise by their numbers ("2.00" after "1.00"). Unknown ids are never "later".
    static func isLater(_ id: String?, than target: String, order: [String]) -> Bool {
        guard let id, id != target else { return false }
        if let left = order.firstIndex(of: id), let right = order.firstIndex(of: target) {
            return left > right
        }
        if let left = Double(id), let right = Double(target) {
            return left > right
        }
        return false
    }
}

/// The collection's English title exactly as the API gives it, for the Learn card's subtitle.
enum HisnTitle {
    /// One collection call, served from the device copy after the first time. Nil when it cannot load.
    static func load(provider: (any HadithProviding)?) async -> String? {
        guard let provider,
              let info = try? await provider.collection(HisnCatalog.collection)
        else { return nil }
        return info.englishTitle
    }
}
