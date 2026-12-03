import Foundation

/// The part of one surah inside a portion.
struct DailyPortionPiece: Equatable, Sendable {
    let sura: Int
    /// The surah's name in Latin letters, from the bundled metadata.
    let name: String
    let firstAyah: Int
    let lastAyah: Int
}

/// One day's reading: a run of whole pages, described by the surahs and ayahs on them.
/// Pages and their first ayahs come from the bundled Tanzil metadata (604 Madina mushaf pages).
struct DailyPortion: Equatable, Sendable {
    let pages: ClosedRange<Int>
    let start: AyahRef
    let end: AyahRef
    /// Positions of the first and last ayah among all ayahs, counted from 0.
    let startIndex: Int
    let endIndex: Int
    let pieces: [DailyPortionPiece]
    /// Words in the bundled text of the portion, for the time estimate.
    let words: Int

    func minutes(wordsPerMinute: Int) -> Int {
        ReadingPace.minutes(words: words, wordsPerMinute: wordsPerMinute)
    }

    func contains(index: Int) -> Bool {
        index >= startIndex && index <= endIndex
    }

    /// Builds the portion for a run of pages. Nil when the pages are not in the data.
    static func make(pages: ClosedRange<Int>, data: QuranData) -> DailyPortion? {
        let starts = data.pageStarts
        guard pages.lowerBound >= 1, pages.upperBound <= starts.count,
              let startIndex = data.globalIndex(of: starts[pages.lowerBound - 1])
        else { return nil }
        let endIndex: Int
        if pages.upperBound < starts.count {
            guard let nextStart = data.globalIndex(of: starts[pages.upperBound]) else { return nil }
            endIndex = nextStart - 1
        } else {
            endIndex = data.ayahCount - 1
        }
        guard endIndex >= startIndex else { return nil }

        var pieces: [DailyPortionPiece] = []
        var words = 0
        for sura in data.suras {
            let suraFirst = sura.firstAyahIndex
            let suraLast = sura.firstAyahIndex + sura.ayahCount - 1
            if suraLast < startIndex { continue }
            if suraFirst > endIndex { break }
            let first = max(startIndex, suraFirst) - suraFirst + 1
            let last = min(endIndex, suraLast) - suraFirst + 1
            pieces.append(DailyPortionPiece(sura: sura.number, name: sura.transliteratedName, firstAyah: first, lastAyah: last))
            let ayahs = data.ayahs(inSura: sura.number)
            for number in first...last where ayahs.indices.contains(number - 1) {
                words += wordCount(ayahs[number - 1].text)
            }
        }
        guard let firstPiece = pieces.first, let lastPiece = pieces.last else { return nil }
        return DailyPortion(
            pages: pages,
            start: AyahRef(sura: firstPiece.sura, aya: firstPiece.firstAyah),
            end: AyahRef(sura: lastPiece.sura, aya: lastPiece.lastAyah),
            startIndex: startIndex,
            endIndex: endIndex,
            pieces: pieces,
            words: words
        )
    }

    /// Words in a line of the bundled text, split at spaces. The text itself is never changed.
    static func wordCount(_ text: String) -> Int {
        text.split(separator: " ", omittingEmptySubsequences: true).count
    }
}

/// The portion's words, kept apart so tests can check them.
enum DailyPortionText {
    static let todayTitle = "Today's reading"
    static let doneTitle = "Done for today"
    static let nextTitle = "Next reading"
    static let finishedTitle = ReadingPlanText.finished
    static let noPlanTitle = "Read a little every day"
    static let noPlanDetail = "Pick a plan that fits your day."
    static let choosePlan = "Choose a plan"
    static let continueReading = "Continue"
    static let startReading = "Start"
    static let readAhead = "Read ahead"

    /// "Al-Baqara 142 to 157", "Al-Baqara 142", or across surahs "Al-Baqara 283 to Aal-Imran 9".
    static func range(_ pieces: [DailyPortionPiece]) -> String {
        guard let first = pieces.first, let last = pieces.last else { return "" }
        if first.sura == last.sura {
            if first.firstAyah == last.lastAyah {
                return "\(first.name) \(first.firstAyah)"
            }
            return "\(first.name) \(first.firstAyah) to \(last.lastAyah)"
        }
        return "\(first.name) \(first.firstAyah) to \(last.name) \(last.lastAyah)"
    }

    /// One line for each surah in the portion: "Al-Baqara 283 to 286".
    static func lines(_ pieces: [DailyPortionPiece]) -> [String] {
        pieces.map { range([$0]) }
    }

    /// "about 8 minutes".
    static func minutes(_ count: Int) -> String {
        count == 1 ? "about 1 minute" : "about \(count) minutes"
    }

    /// "Al-Baqara 142 to 157, about 8 minutes".
    static func detail(_ portion: DailyPortion, wordsPerMinute: Int) -> String {
        "\(range(portion.pieces)), \(minutes(portion.minutes(wordsPerMinute: wordsPerMinute)))"
    }

    /// "Today's reading: Al-Baqara 142 to 157, about 8 minutes".
    static func headline(_ portion: DailyPortion, wordsPerMinute: Int) -> String {
        "\(todayTitle): \(detail(portion, wordsPerMinute: wordsPerMinute))"
    }
}

/// What the Today card shows.
struct DailyPortionCardModel: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case noPlan
        case today
        case doneToday
        case finished
    }

    let state: State
    let title: String
    let detail: String
    let buttonTitle: String
    /// Where the button opens the reader. Nil when the button opens the plan screen instead.
    let target: AyahRef?
    /// The portion on the card: today's, or the next one once today is done.
    let portion: DailyPortion?

    /// One sentence for VoiceOver.
    var spokenLabel: String {
        detail.isEmpty ? title : "\(title): \(detail)"
    }

    /// Builds the card. `resume` is the last place read; when it lies inside today's portion
    /// the button says Continue and opens there, otherwise it opens the start of the portion.
    static func make(
        plan: ReadingPlan?,
        data: QuranData,
        today: Date,
        calendar: Calendar,
        resume: AyahRef?
    ) -> DailyPortionCardModel {
        guard let plan else {
            return DailyPortionCardModel(
                state: .noPlan,
                title: DailyPortionText.noPlanTitle,
                detail: DailyPortionText.noPlanDetail,
                buttonTitle: DailyPortionText.choosePlan,
                target: nil,
                portion: nil
            )
        }
        if plan.isFinished {
            return DailyPortionCardModel(
                state: .finished,
                title: DailyPortionText.finishedTitle,
                detail: "",
                buttonTitle: "Open my plan",
                target: nil,
                portion: nil
            )
        }
        let done = plan.isDone(on: today, calendar: calendar)
        let day = done ? (calendar.date(byAdding: .day, value: 1, to: today) ?? today) : today
        guard let pages = plan.portion(on: day, calendar: calendar),
              let portion = DailyPortion.make(pages: pages, data: data)
        else {
            return DailyPortionCardModel(
                state: done ? .doneToday : .today,
                title: done ? DailyPortionText.doneTitle : DailyPortionText.todayTitle,
                detail: "",
                buttonTitle: "Open my plan",
                target: nil,
                portion: nil
            )
        }
        let detail = DailyPortionText.detail(portion, wordsPerMinute: plan.wordsPerMinute)
        if done {
            return DailyPortionCardModel(
                state: .doneToday,
                title: DailyPortionText.doneTitle,
                detail: "Next: \(detail)",
                buttonTitle: DailyPortionText.readAhead,
                target: portion.start,
                portion: portion
            )
        }
        var target = portion.start
        var button = DailyPortionText.startReading
        if let resume, let index = data.globalIndex(of: resume), portion.contains(index: index), index > portion.startIndex {
            target = resume
            button = DailyPortionText.continueReading
        }
        return DailyPortionCardModel(
            state: .today,
            title: DailyPortionText.todayTitle,
            detail: detail,
            buttonTitle: button,
            target: target,
            portion: portion
        )
    }
}

/// Decides when the reader has read past the end of today's portion, from the reading
/// positions the reader already saves. Pure: it is told the position and the time.
///
/// The saved position is the ayah at the top of the screen once scrolling rests, so the very
/// last ayah of a surah may never be reported. The portion counts as passed when a position
/// inside it was seen first, and a later position lies in its last three ayahs or just after
/// it, and enough time went by for the pages to have been read rather than scrolled past.
struct PortionPassTracker: Equatable, Sendable {
    /// Positions this close to the end count as the end.
    static let nearEnd = 2
    /// A position further than this past the end is a jump somewhere else, not reading on.
    static let farPast = 60
    /// The least share of the estimated reading time that must go by.
    static let shareOfEstimate = 0.25
    static let leastSeconds: TimeInterval = 20

    private var day: Int?
    private var startIndex: Int?
    private var endIndex: Int?
    private var firstInsideAt: Date?

    init() {}

    /// The time that must pass between the first position inside the portion and the end.
    static func leastTime(words: Int, wordsPerMinute: Int) -> TimeInterval {
        let estimate = Double(max(0, words)) / Double(max(1, wordsPerMinute)) * 60
        return max(leastSeconds, estimate * shareOfEstimate)
    }

    /// Notes a reading position. Returns true once, when the portion has been read past.
    mutating func note(
        index: Int,
        at date: Date,
        portion: DailyPortion,
        day: DayStamp,
        wordsPerMinute: Int
    ) -> Bool {
        if self.day != day.value || startIndex != portion.startIndex || endIndex != portion.endIndex {
            self.day = day.value
            startIndex = portion.startIndex
            endIndex = portion.endIndex
            firstInsideAt = nil
        }
        if portion.contains(index: index), firstInsideAt == nil {
            firstInsideAt = date
        }
        guard let began = firstInsideAt else { return false }
        let reachedEnd = index >= portion.endIndex - Self.nearEnd && index <= portion.endIndex + Self.farPast
        guard reachedEnd else { return false }
        let needed = Self.leastTime(words: portion.words, wordsPerMinute: wordsPerMinute)
        guard date.timeIntervalSince(began) >= needed else { return false }
        firstInsideAt = nil
        return true
    }
}

/// Decides when a surah has been read to its end, in the same careful way: a position in the
/// first third was seen, then one in the last three ayahs, with enough time between them.
struct SurahFinishTracker: Equatable, Sendable {
    private var sura: Int?
    private var beganAt: Date?
    private var lastFinished: Int?

    init() {}

    /// Notes a reading position. Returns true once for a surah, when it has been read to the end.
    mutating func note(
        sura number: Int,
        ayah: Int,
        ayahCount: Int,
        words: Int,
        at date: Date,
        wordsPerMinute: Int
    ) -> Bool {
        if sura != number {
            sura = number
            beganAt = nil
            if lastFinished != number {
                lastFinished = nil
            }
        }
        guard ayahCount > 0, lastFinished != number else { return false }
        if beganAt == nil, ayah <= max(1, ayahCount / 3) {
            beganAt = date
        }
        guard let began = beganAt, ayah >= ayahCount - PortionPassTracker.nearEnd, ayah > 1 else { return false }
        let needed = PortionPassTracker.leastTime(words: words, wordsPerMinute: wordsPerMinute)
        guard date.timeIntervalSince(began) >= needed else { return false }
        lastFinished = number
        beganAt = nil
        return true
    }
}
