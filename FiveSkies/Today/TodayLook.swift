import Foundation

/// The sizes behind Today: five horizons, one of them open, and the ground that follows below Isha.
/// All in points. No SwiftUI, so the maths can be tested anywhere.
struct TodayLook: Equatable {
    /// Words start here from the left edge.
    static let margin: Double = 24
    /// Kept free on the right for the star.
    static let starZone: Double = 64
    /// The size of a name in a closed horizon against the open one.
    static let closedScale: Double = 0.45
    /// From the crest of a horizon to its words. The horizons curve down towards the sides.
    static let crest: Double = 26
    /// Between the words of the open horizon and its buttons.
    static let buttonGap: Double = 16
    /// The widest name in El Messiri Bold, against its size.
    private static let widestName: Double = 3.7

    /// Name over time instead of side by side, at the accessibility text sizes.
    var isStacked = false
    /// The size of the open name after Dynamic Type.
    var nameSize: Double = 60
    /// One line of body text.
    var textLine: Double = 24
    /// The date, the place line and notices at the top, measured. Without the safe area.
    var headerHeight: Double = 44
    /// The lines under the open name, measured: the time and what comes next.
    var detailHeight: Double = 58
    /// The two buttons, measured. They stack at large text.
    var buttonsHeight: Double = 52

    /// The open name follows the text size, but the longest name always fits beside the star.
    static func nameSize(factor: Double, width: Double, height: Double) -> Double {
        let base: Double = isCompact(height) ? 52 : 60
        let room = width - margin - 8 - starZone
        return max(30, min(base * factor, room / widestName))
    }

    /// An iPhone without the tall screen.
    static func isCompact(_ height: Double) -> Bool { height < 780 }

    var nameHeight: Double { nameSize * 1.1 }

    /// The height of the words in a closed horizon.
    var closedWords: Double {
        let name = nameHeight * Self.closedScale
        return isStacked ? name + 2 + textLine : max(name, textLine)
    }

    func closedHeight(on stage: WorldStage) -> Double {
        max(Self.isCompact(stage.height) ? 64 : 72, Self.crest + closedWords + 12)
    }

    /// From the top of the open horizon to the end of its last line.
    var openWords: Double { Self.crest + 4 + nameHeight + 2 + detailHeight }

    /// The open horizon keeps its words on the darker part of its sky and clear of the sun.
    var minimumOpen: Double {
        max(openWords + Self.buttonGap + buttonsHeight + 20, openWords / (isStacked ? 0.55 : 0.6))
    }

    /// The strip of ground that shows above the tab bar, with its title: one can see that there is more.
    var peek: Double { max(46, textLine + 22) }

    func layout(on stage: WorldStage, open: Prayer) -> TodayWorldLayout {
        TodayWorldLayout(
            stage: stage,
            open: Self.index(of: open),
            header: stage.topInset + headerHeight + 2,
            footer: stage.bottomInset + peek,
            closedHeight: closedHeight(on: stage),
            minimumOpen: minimumOpen
        )
    }

    /// Where the ground begins, right after Isha.
    static func groundTop(_ layout: TodayWorldLayout) -> Double { layout.contentHeight - layout.footer }

    func shot(on stage: WorldStage, open: Prayer) -> WorldShot {
        let layout = layout(on: stage, open: open)
        let ground = Self.groundTop(layout)
        let index = Self.index(of: open)
        var shot = WorldShot.today(stage, layout: layout, open: index)
        // With notices the first sky is tall. Its bright foot then starts below the words.
        let lowestWords = layout.header + (index == 0 ? openWords - Self.crest : closedWords)
        let first = WorldNumbers.bandHeight(0)
        shot.numbers[first] = max(shot.numbers[first], Float(lowestWords / 0.7))
        shot.numbers[WorldNumbers.bandHeight(4)] = Float(ground - layout.tops[4] + (index == 4 ? 50 : 60))
        shot.numbers.setBand(5, top: ground, height: 620, stars: 0, colors: stage.ground)
        // The sun stays below the buttons. Where there is no room it stands partly behind the next horizon.
        let radius = Double(shot.numbers[WorldNumbers.Slot.sunRadius])
        let buttons = layout.contentTop(index) + openWords + Self.buttonGap + buttonsHeight
        let end = layout.contentTop(index) + layout.openHeight
        let lowest = min(buttons + radius + 8, end + 0.35 * radius)
        shot.numbers[WorldNumbers.Slot.sunY] = max(shot.numbers[WorldNumbers.Slot.sunY], Float(lowest))
        return shot
    }

    /// Whether the clock needs to be light with the page scrolled by `scroll`.
    static func clockIsLight(scroll: Double, layout: TodayWorldLayout, isDayGround: Bool) -> Bool {
        // The middle of the clock, less what the horizon falls towards the side.
        let place = scroll + 44 - 11
        if place >= groundTop(layout) { return !isDayGround }
        let band = layout.tops.lastIndex { $0 <= place } ?? 0
        return WorldSky.of(Prayer.allCases[band]).ink == 0xFFFFFF
    }

    static func index(of prayer: Prayer) -> Int { Prayer.allCases.firstIndex(of: prayer) ?? 0 }

    /// The prayer a sideways swipe leads to, or nil when the drag was not one or there is none further on.
    static func swiped(from open: Prayer, across: Double, down: Double) -> Prayer? {
        guard abs(across) > 60, abs(across) > 2 * abs(down) else { return nil }
        let next = index(of: open) + (across < 0 ? 1 : -1)
        return Prayer.allCases.indices.contains(next) ? Prayer.allCases[next] : nil
    }

    /// Behind the quiet button on a sky, as 0xRRGGBB and how much of it shows: dark, or light on a sky
    /// with dark words.
    static func quietButton(on sky: WorldSky) -> (color: UInt32, opacity: Double) {
        sky.ink == 0xFFFFFF ? (0x140A28, 0.4) : (0xFFFFFF, 0.5)
    }
}

/// The time left to a prayer, or since one began, in whole minutes.
enum TodayCountdown {
    /// Whole hours and minutes between two moments, rounded up to the next minute and never less than one.
    static func parts(from start: Date, to end: Date) -> (hours: Int, minutes: Int) {
        let minutes = max(1, Int((end.timeIntervalSince(start) / 60).rounded(.up)))
        return (minutes / 60, minutes % 60)
    }

    /// "1 hour 12 minutes".
    static func words(from start: Date, to end: Date) -> String {
        let (hours, minutes) = parts(from: start, to: end)
        var words: [String] = []
        if hours > 0 {
            words.append(hours == 1 ? "1 hour" : "\(hours) hours")
        }
        if minutes > 0 {
            words.append(minutes == 1 ? "1 minute" : "\(minutes) minutes")
        }
        return words.joined(separator: " ")
    }
}

/// What Today says, apart from names and times.
enum TodayWords {
    /// The one plain line in the open horizon. In the prayer whose time it is: what comes next.
    static func line(for prayer: Prayer, day: PrayerDay, now: Date) -> String {
        if day.currentPrayer(at: now) == prayer {
            let next = day.nextPrayer(after: now)
            return "\(next.prayer.displayName) comes in \(TodayCountdown.words(from: now, to: next.time))."
        }
        let time = day.time(of: prayer)
        if time > now {
            return "Comes in \(TodayCountdown.words(from: now, to: time))."
        }
        return "Began \(TodayCountdown.words(from: time, to: now)) ago."
    }

    /// What VoiceOver says after the name: "3:24 PM, next prayer, marked as prayed".
    static func spokenState(time: String, isNow: Bool, isNext: Bool, isPrayed: Bool) -> String {
        var parts = [time]
        if isNow {
            parts.append("now")
        } else if isNext {
            parts.append("next prayer")
        }
        parts.append(isPrayed ? "marked as prayed" : "not marked")
        return parts.joined(separator: ", ")
    }

    static func markAction(_ prayer: Prayer, isPrayed: Bool) -> String {
        "\(isPrayed ? "Unmark" : "Mark") \(prayer.displayName) as prayed"
    }

    static func marked(_ count: Int) -> String {
        "\(count) of \(Prayer.allCases.count) prayers marked"
    }

    /// "Wednesday 14 Rajab": the weekday and the Hijri day, moved by the user's adjustment as on the
    /// Day view.
    static func date(_ now: Date, adjustment: Int, timeZone: TimeZone) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        let shifted = DayHijriDate.adjustedDate(now, adjustment: adjustment, calendar: gregorian)
        return text(now, "EEEE", gregorian, timeZone) + " " + text(shifted, "d MMMM", hijri, timeZone)
    }

    private static func text(_ date: Date, _ format: String, _ calendar: Calendar, _ timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
