import Foundation

/// Which reciters follow word by word (FABLE decision, Nov 28, 2026, item 1).
/// The numbers come from docs/W4_PRODUCTION.md (production timings for all 114 surahs).
enum ReciterHighlight {
    /// More than 3% of ayahs do not line up word by word, so the whole reading highlights by ayah:
    /// AbdulBaset (Mujawwad) 10.2%, Khalifah Taniji 5.9%, al-Shatri 3.6%.
    static let ayahLevelOnly: Set<Int> = [1, 161, 4]

    /// Measured at 3% or less, word by word with the per-ayah fallback (rule W3).
    static let wordByWord: Set<Int> = [2, 3, 5, 6, 7, 9, 10, 12, 13, 19, 158, 159, 160, 168, 173, 174, 175, 176]

    /// The picker's label. Reciters not yet measured get no label.
    static func isWordByWord(_ reciterID: Int) -> Bool {
        wordByWord.contains(reciterID)
    }

    static let wordByWordLabel = "Word by word"
}
