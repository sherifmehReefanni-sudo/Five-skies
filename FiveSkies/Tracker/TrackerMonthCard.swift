import SwiftUI

/// History by month: a month picker and a day grid. Days before the user started and future
/// days show only their number; paused days get a soft periwinkle; a gold dot marks a logged fast.
struct TrackerMonthCard: View {
    let history: TrackerHistory
    let today: Date
    let month: TrackerMonth
    let fastedKeys: Set<String>
    let canGoBack: Bool
    let canGoForward: Bool
    let goBack: () -> Void
    let goForward: () -> Void
    /// Called with a day the user tapped. nil leaves the grid read only.
    /// Only days from the first tracked day up to today can be edited.
    var onSelect: ((Date) -> Void)? = nil

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    /// Tall enough to tap comfortably. The columns touch, so each day is 44 points wide or more too.
    private static let cellHeight: CGFloat = 44

    var body: some View {
        let todayKey = history.calculator.dayKey(for: today)
        let statuses = month.dates.map { history.status(for: $0, today: today) }
        let dayFormatter = history.formatter(template: "MMMMd")
        let leading = max(0, month.leadingBlanks)
        return VStack(alignment: .leading, spacing: 12) {
            header
            weekdayRow
            LazyVGrid(columns: columns, spacing: 4) {
                // One slot per grid position: leading blanks, then the days, so every id is unique.
                ForEach(0..<(leading + statuses.count), id: \.self) { slot in
                    if slot < leading {
                        Color.clear
                            .frame(height: Self.cellHeight)
                            .accessibilityHidden(true)
                    } else {
                        cell(
                            date: month.dates[slot - leading],
                            status: statuses[slot - leading],
                            isToday: statuses[slot - leading].key == todayKey,
                            formatter: dayFormatter
                        )
                    }
                }
            }
            Text(summaryText(statuses))
                .font(.caption.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityIdentifier("historySummary")
            legend
            if onSelect != nil {
                Text("Tap a day to change what is marked.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MorePalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            monthButton(symbol: "chevron.left", label: "Previous month", identifier: "historyPrevious", enabled: canGoBack, action: goBack)
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                MoreCaption(text: "History")
                Text(history.formatter(template: "MMMMy").string(from: month.start))
                    .font(.headline.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fsOneLine()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("historyMonthTitle")
            }
            Spacer(minLength: 0)
            monthButton(symbol: "chevron.right", label: "Next month", identifier: "historyNext", enabled: canGoForward, action: goForward)
        }
    }

    private func monthButton(symbol: String, label: String, identifier: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline.weight(.heavy))
                .foregroundStyle(MorePalette.primaryText)
                .frame(width: 44, height: 44)
                .background(Circle().fill(FSColor.emphasisFill.opacity(enabled ? 1 : 0.4)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    private var weekdayRow: some View {
        let symbols = history.weekdaySymbols
        return HStack(spacing: 0) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { item in
                Text(item.element)
                    .font(.caption2.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(MorePalette.secondaryText)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Cells

    @ViewBuilder
    private func cell(date: Date, status: TrackerDayStatus, isToday: Bool, formatter: DateFormatter) -> some View {
        let fasted = fastedKeys.contains(status.key)
        let label = accessibilityText(name: formatter.string(from: date), status: status, fasted: fasted)
        if let onSelect, status.phase == .active {
            Button {
                onSelect(date)
            } label: {
                cellBody(date: date, status: status, isToday: isToday, fasted: fasted)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
            .accessibilityLabel(Text(label))
            .accessibilityHint(Text("Opens the day to change what is marked"))
            .accessibilityIdentifier("historyDay-\(status.key)")
        } else {
            cellBody(date: date, status: status, isToday: isToday, fasted: fasted)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("historyDay-\(status.key)")
        }
    }

    private func cellBody(date: Date, status: TrackerDayStatus, isToday: Bool, fasted: Bool) -> some View {
        let dayNumber = history.displayCalendar.component(.day, from: date)
        return ZStack {
            cellBackground(status)
            Text(verbatim: String(dayNumber))
                .font(.caption.weight(isToday ? .heavy : .bold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(textColor(status))
        }
        // Seven columns leave no room for more. A tap opens the day at full size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: Self.cellHeight)
        .frame(maxWidth: .infinity)
        .overlay {
            if isToday {
                RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
                    .strokeBorder(markColor(status), lineWidth: 2)
            }
        }
        .overlay(alignment: .bottom) {
            if fasted {
                Circle()
                    .fill(markColor(status))
                    .frame(width: 5, height: 5)
                    .padding(.bottom, 4)
            }
        }
        // The gap between two days, inside the tap target.
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func cellBackground(_ status: TrackerDayStatus) -> some View {
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
        switch status.phase {
        case .notStarted:
            Color.clear
        case .future:
            if status.isPaused {
                shape.fill(TrackerPalette.pause.opacity(0.12))
            } else {
                Color.clear
            }
        case .active:
            if status.isComplete {
                shape.fill(MorePalette.mint)
            } else if status.isPaused {
                shape.fill(TrackerPalette.pause.opacity(0.26))
            } else if status.count > 0 {
                shape.fill(MorePalette.mint.opacity(TrackerPalette.partFillOpacity(count: status.count)))
            } else {
                shape.strokeBorder(FSColor.secondary.opacity(0.45), lineWidth: 1)
            }
        }
    }

    /// Today's ring and the fasting dot. On a full day they lie on the done colour, where the accent
    /// can hardly be seen.
    private func markColor(_ status: TrackerDayStatus) -> Color {
        status.phase == .active && status.isComplete ? FSColor.onDone : FSColor.accent
    }

    private func textColor(_ status: TrackerDayStatus) -> Color {
        switch status.phase {
        case .notStarted, .future:
            // Full strength: any fainter and the light skin falls under 4.5 to 1.
            return FSColor.secondary
        case .active:
            return status.isComplete ? MorePalette.ink : MorePalette.primaryText
        }
    }

    private func accessibilityText(name: String, status: TrackerDayStatus, fasted: Bool) -> String {
        var state: String
        switch status.phase {
        case .notStarted:
            state = "not started"
        case .future:
            state = status.isPaused ? "pause planned" : "upcoming"
        case .active:
            if status.isComplete {
                state = "all five marked"
            } else if status.isPaused {
                state = status.count > 0 ? "paused, \(status.count) of 5 marked" : "paused"
            } else if status.count > 0 {
                state = "\(status.count) of 5 marked"
            } else {
                state = "not marked"
            }
        }
        if fasted {
            state += ", fast logged"
        }
        return "\(name), \(state)"
    }

    // MARK: - Summary and legend

    private func summaryText(_ statuses: [TrackerDayStatus]) -> String {
        let active = statuses.filter { $0.phase == .active }
        let full = active.filter(\.isComplete).count
        let marked = active.reduce(0) { $0 + $1.count }
        let fullText = full == 1 ? "1 day with all five" : "\(full) days with all five"
        let markedText = marked == 1 ? "1 prayer marked" : "\(marked) prayers marked"
        return "\(fullText), \(markedText)"
    }

    private var legend: some View {
        FSAdaptiveStack(spacing: 8, stackedSpacing: 4) {
            legendItem("All five") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous).fill(MorePalette.mint)
            }
            legendItem("Some") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous).fill(MorePalette.mint.opacity(0.45))
            }
            legendItem("None") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous)
                    .strokeBorder(FSColor.secondary.opacity(0.6), lineWidth: 1)
            }
            legendItem("Paused") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous).fill(TrackerPalette.pause.opacity(0.5))
            }
            legendItem("Fast") {
                Circle().fill(MorePalette.gold).padding(2)
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(MorePalette.secondaryText)
        .fsOneLine()
        .accessibilityHidden(true)
    }

    private func legendItem<Mark: View>(_ title: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 4) {
            mark()
                .frame(width: 10, height: 10)
            Text(title)
        }
    }
}
