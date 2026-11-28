import Foundation

/// Prophets in the Quran (HANDOFF.md, Fable decisions Nov 28, 2026, item 4).
/// Names and verse ranges only, in Fable's order. The text is the bundled Tanzil text and the
/// reader shows it; no narrative or summary of ours. Where a range starts or ends is a judgement:
/// the whole list goes on the scholar sheet (docs/SCHOLAR_REVIEW.md).
enum ProphetsManifest {
    struct Entry: Identifiable, Equatable, Sendable {
        /// The name as Fable writes it, such as "Musa".
        let name: String
        /// The English name, such as "Moses". Hud, Salih and Shuayb have none.
        let englishName: String?
        let passages: [AyahRange]

        var id: String { name }

        /// "Musa (Moses)", or just "Hud".
        var displayName: String {
            if let englishName { return "\(name) (\(englishName))" }
            return name
        }
    }

    static let title = "Prophets in the Quran"
    static let intro = "The Quran's own telling, passage by passage."
    static let footer = "Passages chosen by the app. The Quran tells these stories in more places."

    static let entries: [Entry] = [
        Entry(name: "Adam", englishName: nil, passages: [
            AyahRange(sura: 2, first: 30, last: 39),
            AyahRange(sura: 7, first: 11, last: 25),
            AyahRange(sura: 20, first: 115, last: 123),
        ]),
        Entry(name: "Nuh", englishName: "Noah", passages: [
            AyahRange(sura: 11, first: 25, last: 49),
            AyahRange(sura: 71, first: 1, last: 28),
        ]),
        Entry(name: "Hud", englishName: nil, passages: [
            AyahRange(sura: 11, first: 50, last: 60),
        ]),
        Entry(name: "Salih", englishName: nil, passages: [
            AyahRange(sura: 11, first: 61, last: 68),
        ]),
        Entry(name: "Ibrahim", englishName: "Abraham", passages: [
            AyahRange(sura: 6, first: 74, last: 83),
            AyahRange(sura: 21, first: 51, last: 70),
            AyahRange(sura: 37, first: 83, last: 113),
            AyahRange(sura: 14, first: 35, last: 41),
            AyahRange(sura: 2, first: 124, last: 132),
        ]),
        Entry(name: "Lut", englishName: "Lot", passages: [
            AyahRange(sura: 11, first: 77, last: 83),
        ]),
        Entry(name: "Yusuf", englishName: "Joseph", passages: [
            AyahRange(sura: 12, first: 1, last: 111),
        ]),
        Entry(name: "Shuayb", englishName: nil, passages: [
            AyahRange(sura: 11, first: 84, last: 95),
        ]),
        Entry(name: "Ayyub", englishName: "Job", passages: [
            AyahRange(sura: 21, first: 83, last: 84),
            AyahRange(sura: 38, first: 41, last: 44),
        ]),
        Entry(name: "Yunus", englishName: "Jonah", passages: [
            AyahRange(sura: 21, first: 87, last: 88),
            AyahRange(sura: 37, first: 139, last: 148),
        ]),
        Entry(name: "Musa", englishName: "Moses", passages: [
            AyahRange(sura: 28, first: 3, last: 43),
            AyahRange(sura: 20, first: 9, last: 98),
            AyahRange(sura: 18, first: 60, last: 82),
        ]),
        Entry(name: "Dawud", englishName: "David", passages: [
            AyahRange(sura: 38, first: 17, last: 26),
            AyahRange(sura: 21, first: 78, last: 80),
        ]),
        Entry(name: "Sulayman", englishName: "Solomon", passages: [
            AyahRange(sura: 27, first: 15, last: 44),
            AyahRange(sura: 38, first: 30, last: 40),
        ]),
        Entry(name: "Zakariyya and Yahya", englishName: "Zechariah and John", passages: [
            AyahRange(sura: 19, first: 2, last: 15),
            AyahRange(sura: 3, first: 37, last: 41),
        ]),
        Entry(name: "Maryam and Isa", englishName: "Mary and Jesus", passages: [
            AyahRange(sura: 19, first: 16, last: 36),
            AyahRange(sura: 3, first: 42, last: 59),
        ]),
    ]

    /// "1 passage" or "3 passages".
    static func passageCountText(_ count: Int) -> String {
        count == 1 ? "1 passage" : "\(count) passages"
    }

    /// "1 ayah" or "41 ayahs".
    static func ayahCountText(_ count: Int) -> String {
        count == 1 ? "1 ayah" : "\(count) ayahs"
    }
}
