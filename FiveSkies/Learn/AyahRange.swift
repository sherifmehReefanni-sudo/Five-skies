import Foundation

/// A run of whole ayahs in one surah, such as 20:25-28. Used by the Learn manifests
/// (Duas from the Quran, Prophets in the Quran). References only; the text comes from the bundle.
struct AyahRange: Hashable, Sendable {
    let sura: Int
    let first: Int
    let last: Int

    init(sura: Int, first: Int, last: Int? = nil) {
        self.sura = sura
        self.first = first
        self.last = max(first, last ?? first)
    }

    var refs: [AyahRef] {
        (first...last).map { AyahRef(sura: sura, aya: $0) }
    }

    var start: AyahRef { AyahRef(sura: sura, aya: first) }

    /// "2:201" or "20:25-28".
    var reference: String {
        first == last ? "\(sura):\(first)" : "\(sura):\(first)-\(last)"
    }

    /// True when every ayah of the range is in the bundled text.
    func isValid(in data: QuranData) -> Bool {
        guard let sura = data.sura(sura) else { return false }
        return first >= 1 && last <= sura.ayahCount
    }
}
