import Foundation

// Pronunciation practice (round D4): hear the reciter precisely, slowly and in small pieces, then
// compare with your own voice. Pure rules live in this file. Nothing here teaches a rule of
// recitation, scores anyone or holds any Quran text: it only turns Quran Foundation's timings
// into the stretch of the reciter's own recording to play.

/// A stretch of the reciter's surah recording, in seconds from the start of the file.
struct PracticeSpan: Equatable, Sendable {
    let start: Double
    let end: Double

    var length: Double { end - start }

    /// Usable only when both ends are real numbers and the end comes after the start.
    var isUsable: Bool {
        start.isFinite && end.isFinite && start >= 0 && end > start
    }
}

/// What the listener asked to hear.
enum PracticeScope: Equatable, Sendable {
    case ayah
    /// One word, by its number in the ayah (1 based).
    case word(Int)
    /// From one word through another, both included.
    case phrase(ClosedRange<Int>)
}

/// The three ways to practise. Raw values are the picker's labels.
enum PracticeMode: String, CaseIterable, Identifiable, Sendable {
    case ayah = "Whole ayah"
    case word = "One word"
    case phrase = "Phrase"

    var id: String { rawValue }
}

/// Playback speeds offered. The player keeps the pitch, so the reciter's voice stays natural.
enum PracticeRate {
    static let choices: [Float] = [0.5, 0.75, 1]
    static let normal: Float = 1

    /// The nearest offered speed, so a stray value can never reach the player.
    static func nearest(_ requested: Float) -> Float {
        guard requested.isFinite else { return normal }
        var best = normal
        var bestDistance = Float.greatestFiniteMagnitude
        for choice in choices {
            let distance = abs(choice - requested)
            if distance < bestDistance {
                best = choice
                bestDistance = distance
            }
        }
        return best
    }

    static func label(_ rate: Float) -> String {
        if rate == 0.5 { return "0.5x" }
        if rate == 0.75 { return "0.75x" }
        return "1x"
    }

    static func spokenLabel(_ rate: Float) -> String {
        if rate == 0.5 { return "Half speed" }
        if rate == 0.75 { return "Three quarter speed" }
        return "Normal speed"
    }
}

/// Where one ayah sits in the reciter's recording, and where each word sits when the ayah lines up.
///
/// Word spans exist only when the ayah passes the same check follow along uses (rule W3): the
/// reciter is measured as word by word, the ayah is not on the fixed ayah-level list, and Quran
/// Foundation's word numbers are exactly 1 to our word count. Otherwise only the whole ayah plays.
struct PracticePlan: Equatable, Sendable {
    /// A little room around a word or phrase so its first and last sounds are not cut.
    /// Never reaches outside the ayah.
    static let clipPadding: Double = 0.08

    let sura: Int
    let ayah: Int
    let reciterID: Int
    let ayahSpan: PracticeSpan
    /// Index n - 1 holds word n. Empty when the ayah does not line up word by word.
    let wordSpans: [PracticeSpan]
    /// Why there are no word spans, or nil when there are.
    let fallback: TimingFallbackReason?

    var wordCount: Int { wordSpans.count }
    var hasWords: Bool { !wordSpans.isEmpty }

    /// Nil when the timings have no usable entry for this ayah: then nothing can be played precisely.
    init?(text: FollowAlongText, timing: AyahTiming?, reciterID: Int) {
        guard let timing else { return nil }
        let whole = PracticeSpan(start: timing.start, end: timing.end)
        guard whole.isUsable else { return nil }
        sura = text.sura
        ayah = text.ayah
        self.reciterID = reciterID
        ayahSpan = whole

        if ReciterHighlight.ayahLevelOnly.contains(reciterID) {
            wordSpans = []
            fallback = .reciterAyahLevel
            return
        }
        if ReciterHighlight.ayahLevelAyahs.contains(AyahRef(sura: text.sura, aya: text.ayah)) {
            wordSpans = []
            fallback = .countMismatch
            return
        }
        let result = TimingAlignment.evaluate(text, timing: timing)
        guard result.alignment.isWordLevel else {
            wordSpans = []
            fallback = result.fallback ?? .countMismatch
            return
        }
        let spans = Self.spans(for: timing, wordCount: text.wordCount)
        if spans.count == text.wordCount {
            wordSpans = spans
            fallback = nil
        } else {
            wordSpans = []
            fallback = .noWordTimings
        }
    }

    /// One span per word number 1...wordCount, from the first time each word is heard.
    /// Returns fewer than `wordCount` spans when any word has no usable time, so the caller falls back.
    static func spans(for timing: AyahTiming, wordCount: Int) -> [PracticeSpan] {
        guard wordCount > 0 else { return [] }
        var first: [Int: PracticeSpan] = [:]
        for word in timing.words where first[word.position] == nil {
            let span = PracticeSpan(start: word.start, end: word.end)
            if span.isUsable {
                first[word.position] = span
            }
        }
        var spans: [PracticeSpan] = []
        for position in 1...wordCount {
            guard let span = first[position] else { return [] }
            spans.append(span)
        }
        return spans
    }

    /// The stretch to play for a scope, or nil when the scope names a word this plan does not have.
    func span(for scope: PracticeScope) -> PracticeSpan? {
        switch scope {
        case .ayah:
            return ayahSpan
        case .word(let position):
            guard position >= 1, position <= wordSpans.count else { return nil }
            return padded(wordSpans[position - 1])
        case .phrase(let range):
            guard range.lowerBound >= 1, range.upperBound <= wordSpans.count else { return nil }
            let part = wordSpans[(range.lowerBound - 1)...(range.upperBound - 1)]
            guard let start = part.map(\.start).min(), let end = part.map(\.end).max() else { return nil }
            let joined = PracticeSpan(start: start, end: end)
            guard joined.isUsable else { return nil }
            return padded(joined)
        }
    }

    /// The word being recited at `seconds`, or nil between words or when there are no word spans.
    func word(at seconds: Double) -> Int? {
        guard seconds.isFinite else { return nil }
        for (index, span) in wordSpans.enumerated() where seconds >= span.start && seconds < span.end {
            return index + 1
        }
        return nil
    }

    private func padded(_ span: PracticeSpan) -> PracticeSpan {
        let start = max(ayahSpan.start, span.start - Self.clipPadding)
        let end = min(ayahSpan.end, span.end + Self.clipPadding)
        let result = PracticeSpan(start: start, end: end)
        return result.isUsable ? result : span
    }
}

/// The listener's choice of word or phrase. Pure, so the picking rules can be tested.
struct PracticeSelection: Equatable, Sendable {
    var mode: PracticeMode = .ayah
    /// The chosen word in "One word".
    var word: Int = 1
    /// The first word tapped in "Phrase".
    var phraseStart: Int?
    /// The second word tapped in "Phrase". Nil while only one end is chosen.
    var phraseEnd: Int?

    init() {}

    /// What to play now, or nil when the choice is not complete or not possible.
    func scope(wordCount: Int) -> PracticeScope? {
        switch mode {
        case .ayah:
            return .ayah
        case .word:
            guard wordCount > 0 else { return nil }
            return .word(min(max(word, 1), wordCount))
        case .phrase:
            guard wordCount > 0, let range = phraseRange(wordCount: wordCount) else { return nil }
            return .phrase(range)
        }
    }

    /// The chosen phrase, lowest word first, or nil until both ends are chosen.
    func phraseRange(wordCount: Int) -> ClosedRange<Int>? {
        guard let first = phraseStart, let second = phraseEnd, wordCount > 0 else { return nil }
        let low = min(max(min(first, second), 1), wordCount)
        let high = min(max(max(first, second), 1), wordCount)
        return low...high
    }

    /// True when word `position` is part of what is chosen (for drawing the chips).
    func includes(_ position: Int, wordCount: Int) -> Bool {
        switch mode {
        case .ayah:
            return false
        case .word:
            return wordCount > 0 && position == min(max(word, 1), wordCount)
        case .phrase:
            if let range = phraseRange(wordCount: wordCount) {
                return range.contains(position)
            }
            return position == phraseStart
        }
    }

    /// A tap on a word chip. In "Whole ayah" a tap moves to "One word" on that word.
    /// In "Phrase" the first tap sets one end, the second the other, and a third starts over.
    mutating func tap(_ position: Int, wordCount: Int) {
        guard wordCount > 0, position >= 1, position <= wordCount else { return }
        switch mode {
        case .ayah, .word:
            mode = .word
            word = position
        case .phrase:
            if phraseStart == nil || phraseEnd != nil {
                phraseStart = position
                phraseEnd = nil
            } else {
                phraseEnd = position
            }
        }
    }

    /// "Next" and "Back" in "One word". Stops at the ends; returns false when it did not move.
    @discardableResult
    mutating func step(by amount: Int, wordCount: Int) -> Bool {
        guard wordCount > 0 else { return false }
        let current = min(max(word, 1), wordCount)
        let target = min(max(current + amount, 1), wordCount)
        mode = .word
        word = target
        return target != current
    }

    /// One line for the screen and VoiceOver. Numbers only.
    func summary(wordCount: Int) -> String {
        switch mode {
        case .ayah:
            return "The whole ayah"
        case .word:
            guard wordCount > 0 else { return "The whole ayah" }
            return "Word \(min(max(word, 1), wordCount)) of \(wordCount)"
        case .phrase:
            if let range = phraseRange(wordCount: wordCount) {
                if range.lowerBound == range.upperBound {
                    return "Word \(range.lowerBound)"
                }
                return "Words \(range.lowerBound) to \(range.upperBound)"
            }
            if phraseStart != nil {
                return "Now tap the last word"
            }
            return "Tap the first word, then the last"
        }
    }
}

/// Neutral interface text for the practice screen. No teaching text.
enum PronounceText {
    static let title = "Pronunciation practice"
    static let entryLabel = "Practise this ayah"
    static let listenHeader = "Listen"
    static let recordHeader = "Record and compare"
    static let privacyLine = "Your recording stays on this iPhone and is deleted when you leave this screen."
    static let noJudgeLine = "The app does not listen to or check your recitation. You compare by ear."
    static let ayahOnlyLine = "Word by word is not available for this ayah with this reciter. You can still slow down and repeat the whole ayah."
    static let noTimingLine = "This ayah cannot be played on its own with this reciter. Try another reciter."
    static let needsConnectionLine = "Pronunciation practice needs a connection"
    static let micDeniedLine = "Microphone access is off. Turn it on in Settings to record yourself."
    static let loadingLine = "Getting the recitation"
    static let audioFailedLine = "The recitation could not play. Check your connection and try again."

    static func credit(reciterName: String) -> String {
        "\(reciterName) \u{00B7} Quran Foundation"
    }

    static func reasonLine(_ reason: TimingFallbackReason?) -> String? {
        reason == nil ? nil : ayahOnlyLine
    }
}

/// The card the Learn tab shows for this feature. The lead places it; see the round report.
struct PronounceCardModel: Equatable, Sendable {
    let title: String
    let caption: String
    let symbol: String
    let identifier: String

    static let learn = PronounceCardModel(
        title: PronounceText.title,
        caption: "Hear each word slowly, repeat it, and compare with your own voice",
        symbol: "waveform.and.mic",
        identifier: "learnPronounce"
    )
}

/// Whether this build may ask for the microphone. iOS ends an app that asks without the usage
/// line in Info.plist, so recording is hidden unless the line is there.
enum MicrophoneUsage {
    static let infoKey = "NSMicrophoneUsageDescription"

    static func isDeclared(in info: [String: Any]?) -> Bool {
        guard let line = info?[infoKey] as? String else { return false }
        return !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func isDeclared(bundle: Bundle = .main) -> Bool {
        isDeclared(in: bundle.infoDictionary)
    }
}

/// Where practice recordings live: one folder inside the app's temporary folder, emptied when the
/// practice screen opens and again when it closes. Never backed up, never shared, never uploaded.
struct PracticeRecordingFiles: Sendable {
    static let folderName = "pronounce-practice"
    static let fileExtension = "m4a"

    let folder: URL

    init(base: URL = FileManager.default.temporaryDirectory) {
        folder = base.appendingPathComponent(Self.folderName, isDirectory: true)
    }

    /// A fresh file address inside the folder, creating the folder when needed.
    func newFileURL(fileManager: FileManager = .default, name: String = UUID().uuidString) throws -> URL {
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(name).appendingPathExtension(Self.fileExtension)
    }

    /// Deletes every recording. Safe to call when the folder does not exist.
    func removeAll(fileManager: FileManager = .default) {
        guard fileManager.fileExists(atPath: folder.path) else { return }
        try? fileManager.removeItem(at: folder)
    }

    func count(fileManager: FileManager = .default) -> Int {
        ((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []).count
    }
}

/// The order of "reciter, then me".
enum CompareStep: Equatable, Sendable {
    case reciter
    case mine

    /// What plays after `step` finishes, or nil when the comparison is over.
    static func next(after step: CompareStep) -> CompareStep? {
        step == .reciter ? .mine : nil
    }
}
