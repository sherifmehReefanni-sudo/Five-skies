import Foundation

// The rules of "finish the ayah". Rule W1 holds everywhere: an ayah is shown as the stored string,
// whole. Words are found by their stored ranges (`HifzWords`, from `AyahWordSplitter`). A choice is a
// copy of such a range, nothing trimmed or added. Nothing here builds, joins or changes an ayah.

/// One ayah with one word waiting, and three words to choose from.
struct FinishAyahRound: Equatable {
    struct Choice: Equatable, Identifiable {
        let id: Int
        let word: String
        let isRight: Bool
    }

    /// The ayah's number in its surah.
    let ayah: Int
    /// The stored text and its word ranges.
    let words: HifzWords
    /// The word that waits, 0 based. Always the last one: it stands at the end of the last line, so
    /// a word that rises to it from below never passes over another word of the ayah.
    let hidden: Int
    let choices: [Choice]
}

enum FinishAyahLesson {
    static let sura = 1
    static let choiceCount = 3

    /// One round for every ayah of the surah, in order. The other two words come from the same surah,
    /// and never from the ayah itself. Endings of other ayahs come first: they rhyme, so the choice is real.
    static func rounds<Generator: RandomNumberGenerator>(ayahs: [Ayah], using generator: inout Generator) -> [FinishAyahRound] {
        let texts = ayahs.map { HifzWords(text: $0.displayText) }
        var rounds: [FinishAyahRound] = []
        for (index, words) in texts.enumerated() where words.count > 1 {
            let hidden = words.count - 1
            var seen = Set((0..<words.count).map { letters(of: slice(words, $0)) })
            var others: [String] = []
            func collect(_ candidates: [String]) {
                for word in candidates.shuffled(using: &generator) where others.count < choiceCount - 1 {
                    if seen.insert(letters(of: word)).inserted {
                        others.append(word)
                    }
                }
            }
            let elsewhere = texts.indices.filter { $0 != index && texts[$0].count > 0 }
            collect(elsewhere.map { slice(texts[$0], texts[$0].count - 1) })
            collect(elsewhere.flatMap { place in (0..<texts[place].count).map { slice(texts[place], $0) } })
            guard others.count == choiceCount - 1 else { continue }
            let mixed = ([(slice(words, hidden), true)] + others.map { ($0, false) }).shuffled(using: &generator)
            rounds.append(FinishAyahRound(
                ayah: ayahs[index].number,
                words: words,
                hidden: hidden,
                choices: mixed.enumerated().map { FinishAyahRound.Choice(id: $0.offset, word: $0.element.0, isRight: $0.element.1) }
            ))
        }
        return rounds
    }

    /// The stored characters of one word, by its range (0 based). An empty string when there is no such word.
    static func slice(_ words: HifzWords, _ index: Int) -> String {
        guard words.offsets.indices.contains(index) else { return "" }
        return slice(words, words.offsets[index])
    }

    /// For VoiceOver only, never drawn: the stored characters from the first word up to the hidden one,
    /// so the covered word is not read out.
    static func spokenBefore(_ words: HifzWords, hidden: Int) -> String {
        guard hidden > 0, words.offsets.indices.contains(hidden) else { return "" }
        return slice(words, words.offsets[0].lowerBound..<words.offsets[hidden - 1].upperBound)
    }

    private static func slice(_ words: HifzWords, _ offsets: Range<Int>) -> String {
        let scalars = words.text.unicodeScalars
        let lower = scalars.index(scalars.startIndex, offsetBy: offsets.lowerBound)
        let upper = scalars.index(lower, offsetBy: offsets.count)
        return String(scalars[lower..<upper])
    }

    /// Only to compare words, never shown: the letters without their marks. Two choices that differ in
    /// their marks alone would not be a fair question.
    static func letters(of word: String) -> [UInt32] {
        word.unicodeScalars.filter { AyahWordSplitter.isArabicLetter($0) }.map(\.value)
    }

    /// 0 to 1 for the bar at the top: every ayah, and then the whole surah.
    static func progress(finished: Int, of rounds: Int) -> Double {
        guard rounds > 0 else { return 0 }
        return Double(min(max(finished, 0), rounds)) / Double(rounds + 1)
    }
}

/// Where the hidden word stands, worked out from the last drawn line.
enum FinishAyahGap {
    /// Arabic runs from right to left, so the last word is at the left end of the last line.
    /// Nil when the numbers do not fit the text's own frame.
    static func rect(line: CGRect, wordWidth: CGFloat, in frame: CGSize) -> CGRect? {
        guard wordWidth > 0, line.width > 0, line.height > 0 else { return nil }
        let rect = CGRect(x: line.minX, y: line.minY, width: min(wordWidth, line.width), height: line.height)
        let room = CGRect(x: 0, y: 0, width: frame.width, height: frame.height).insetBy(dx: -8, dy: -8)
        return room.contains(rect) ? rect : nil
    }

    /// The way of the flying word: a bend that ends straight up, so it comes to its place from below
    /// and not along the line, over its neighbours.
    static func path(from: CGPoint, to: CGPoint, at part: CGFloat) -> CGPoint {
        let bend = CGPoint(x: to.x, y: from.y + (to.y - from.y) * 0.35)
        let rest = 1 - part
        return CGPoint(
            x: rest * rest * from.x + 2 * rest * part * bend.x + part * part * to.x,
            y: rest * rest * from.y + 2 * rest * part * bend.y + part * part * to.y
        )
    }
}

/// The words of the lesson around the ayah.
enum FinishAyahText {
    static let question = "Which word is missing?"
    static let wrong = "Not this one"
    static let wrongDetail = "Say the ayah slowly and try again."
    static let right = "Yes"
    static let rightDetail = "Read the whole ayah once more."
    static let wholeDetail = "The words always stay in their place. You only bring the missing one home."
    static let loadFailed = "The Quran text could not be opened"
    static let loadFailedDetail = "Close the lesson and try again later."

    static func place(surah: String, ayah: Int, of count: Int) -> String { "\(surah), ayah \(ayah) of \(count)." }
    static func whole(surah: String) -> String { "\(surah), complete" }
    static func next(isLast: Bool) -> String { isLast ? "See the whole surah" : "Next" }
}
