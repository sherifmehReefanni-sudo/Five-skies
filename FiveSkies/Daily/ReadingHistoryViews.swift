import SwiftUI

/// Days read this week, the current and best streak, and a month grid that opens on request.
/// Kind by design: a day with no reading is a plain empty circle, never a warning.
@MainActor
struct ReadingHistoryCard: View {
    @ObservedObject private var history: ReadingHistoryStore
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    @State private var today = Date()
    @State private var showsMonth = false
    /// Months back from the current month; 0 is this month.
    @State private var monthsBack = 0

    private let calendar = Calendar.current

    init(history: ReadingHistoryStore) {
        _history = ObservedObject(wrappedValue: history)
    }

    var body: some View {
        let stamp = DayStamp(date: today, calendar: calendar)
        let summary = ReadingStreak.summary(days: history.days, today: stamp)
        let week = ReadingStreak.week(containing: stamp, firstWeekday: calendar.firstWeekday, days: history.days)
        let readThisWeek = week.filter { $0.state == .read }.count
        return VStack(alignment: .leading, spacing: 14) {
            MoreCaption(text: "This week")
            Text(verbatim: ReadingStreakText.week(readThisWeek))
                .font(.title3.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("readingWeekCount")
            ReadingWeekStrip(cells: week, calendar: calendar)
            HStack(alignment: .top, spacing: 12) {
                ReadingStreakFigure(caption: "Current streak", value: ReadingStreakText.days(summary.current), identifier: "readingStreakCurrent")
                ReadingStreakFigure(caption: "Best streak", value: ReadingStreakText.days(summary.best), identifier: "readingStreakBest")
            }
            Text(summary.isRestingNow ? ReadingStreakText.restingNow : ReadingStreakText.restNote)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showsMonth.toggle()
                monthsBack = 0
            } label: {
                HStack {
                    Text(showsMonth ? "Hide the month" : "Show the month")
                        .font(.footnote.weight(.heavy))
                    Spacer(minLength: 8)
                    Image(systemName: showsMonth ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(FSColor.accentSmallText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("readingMonthToggle")
            if showsMonth {
                monthSection(today: stamp)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityIdentifier("readingHistoryCard")
        .onAppear {
            today = clock.now()
            history.reload()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                today = clock.now()
                history.reload()
            }
        }
    }

    private func monthSection(today stamp: DayStamp) -> some View {
        let shown = Self.month(back: monthsBack, from: stamp)
        let grid = ReadingStreak.month(
            year: shown.year,
            month: shown.month,
            firstWeekday: calendar.firstWeekday,
            days: history.days,
            today: stamp
        )
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    monthsBack += 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(monthsBack >= 35)
                .accessibilityLabel(Text("Earlier month"))
                .accessibilityIdentifier("readingMonthEarlier")
                Text(verbatim: Self.monthTitle(year: shown.year, month: shown.month))
                    .font(.subheadline.weight(.heavy))
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                Button {
                    monthsBack = max(0, monthsBack - 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(monthsBack == 0)
                .opacity(monthsBack == 0 ? 0.4 : 1)
                .accessibilityLabel(Text("Later month"))
                .accessibilityIdentifier("readingMonthLater")
            }
            .foregroundStyle(FSColor.text)
            ReadingMonthGridView(grid: grid)
            Text(verbatim: Self.monthSummary(grid))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("readingMonthSummary")
        }
    }

    /// The year and month `back` months before the month of `stamp`.
    static func month(back: Int, from stamp: DayStamp) -> (year: Int, month: Int) {
        let index = stamp.year * 12 + (stamp.month - 1) - max(0, back)
        return (index / 12, index % 12 + 1)
    }

    static func monthTitle(year: Int, month: Int) -> String {
        let formatter = DateFormatter()
        let names = formatter.standaloneMonthSymbols ?? []
        let name = names.indices.contains(month - 1) ? names[month - 1] : String(month)
        return "\(name) \(year)"
    }

    /// "12 days read" or "12 days read, 2 rest days".
    static func monthSummary(_ grid: ReadingMonthGrid) -> String {
        let read = grid.readCount == 1 ? "1 day read" : "\(grid.readCount) days read"
        guard grid.restCount > 0 else { return read }
        let rest = grid.restCount == 1 ? "1 rest day" : "\(grid.restCount) rest days"
        return "\(read), \(rest)"
    }
}

private struct ReadingStreakFigure: View {
    let caption: String
    let value: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MoreCaption(text: caption)
            Text(verbatim: value)
                .font(.title3.weight(.black))
                .monospacedDigit()
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Seven small marks, one for each day of the week, with the day's first letter above.
struct ReadingWeekStrip: View {
    let cells: [ReadingDayCell]
    let calendar: Calendar

    var body: some View {
        HStack(spacing: 6) {
            ForEach(cells) { cell in
                VStack(spacing: 6) {
                    Text(verbatim: Self.letter(for: cell.day, calendar: calendar))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FSColor.secondary)
                    ReadingDayMark(state: cell.state, label: nil)
                        .frame(width: 30, height: 30)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Days read this week"))
        .accessibilityValue(Text(verbatim: Self.spoken(cells)))
        .accessibilityIdentifier("readingWeekStrip")
    }

    static func letter(for day: DayStamp, calendar: Calendar) -> String {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let index = day.weekday - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    /// "3 read, 1 rest day".
    static func spoken(_ cells: [ReadingDayCell]) -> String {
        let read = cells.filter { $0.state == .read }.count
        let rest = cells.filter { $0.state == .rest }.count
        if rest == 0 {
            return "\(read) of 7"
        }
        return rest == 1 ? "\(read) of 7, 1 rest day" : "\(read) of 7, \(rest) rest days"
    }
}

/// One day: filled when read, a small leaf when it was a rest day, an empty ring otherwise.
/// The state is never told by colour alone: read has a check or a filled disc, rest has a leaf.
struct ReadingDayMark: View {
    let state: ReadingDayState
    /// The day of the month, for the month grid. Nil in the week strip.
    let label: String?

    var body: some View {
        ZStack {
            switch state {
            case .read:
                Circle().fill(FSColor.accent)
                if let label {
                    Text(verbatim: label)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(FSColor.onAccent)
                } else {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(FSColor.onAccent)
                }
            case .rest:
                Circle().fill(FSColor.emphasisFill)
                Image(systemName: "leaf.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
            case .today:
                Circle().strokeBorder(FSColor.accent, lineWidth: 2)
                dayLabel(FSColor.text)
            case .open:
                Circle().strokeBorder(FSColor.hairline, lineWidth: 1)
                dayLabel(FSColor.secondary)
            case .upcoming:
                dayLabel(FSColor.secondary.opacity(0.6))
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func dayLabel(_ color: Color) -> some View {
        if let label {
            Text(verbatim: label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
        }
    }
}

/// The month as rows of seven. Read aloud as one summary rather than thirty separate cells.
struct ReadingMonthGridView: View {
    let grid: ReadingMonthGrid

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(0..<grid.leadingBlanks, id: \.self) { _ in
                Color.clear.frame(height: 30)
            }
            ForEach(grid.cells) { cell in
                ReadingDayMark(state: cell.state, label: String(cell.day.day))
                    .frame(width: 30, height: 30)
                    .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Month"))
        .accessibilityValue(Text(verbatim: ReadingHistoryCard.monthSummary(grid)))
        .accessibilityIdentifier("readingMonthGrid")
    }
}
