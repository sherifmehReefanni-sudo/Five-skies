import SwiftUI

/// The notable days the calendar marks. They come only from the day card rules the app
/// already has (the two Eids, the Day of Arafah, Ramadan and the white days), with the same
/// titles and notes as the cards on Today. Nothing new is said here.
enum HijriNotableDays {
    /// The card kinds that depend on the Hijri date. Weekday cards are left out.
    static let kinds: Set<DayCardKind> = [.eidAlFitr, .eidAlAdha, .dayOfArafah, .ramadan, .whiteDay]

    /// The kinds listed under the month: single days only, and Ramadan on its first day.
    static let listedKinds: Set<DayCardKind> = [.eidAlFitr, .eidAlAdha, .dayOfArafah, .ramadan]

    /// The Hijri date cards that apply on `date`, most important first.
    static func cards(on date: Date, rules: DayCardRules) -> [DayCard] {
        rules.allCards(for: date).filter { kinds.contains($0.kind) }
    }

    /// "+1 day" or "-2 days" for a Hijri adjustment that is not zero.
    static func adjustmentText(_ days: Int) -> String {
        let count = abs(days)
        return "\(days < 0 ? "-" : "+")\(count) \(count == 1 ? "day" : "days")"
    }

    /// Whether `date` falls in Ramadan by the rules' adjusted Hijri date.
    static func isRamadan(_ date: Date, rules: DayCardRules) -> Bool {
        rules.hijriDay(for: date)?.month == RamadanCalendar.ramadanMonth
    }

    /// The rows under the month grid: each date in `dates` with a listed card.
    /// Ramadan appears once, on its first day in the month shown.
    static func listed(in dates: [Date], rules: DayCardRules) -> [HijriNotableRow] {
        var rows: [HijriNotableRow] = []
        for date in dates {
            for card in cards(on: date, rules: rules) where listedKinds.contains(card.kind) {
                if card.kind == .ramadan && rules.hijriDay(for: date)?.day != 1 {
                    continue
                }
                rows.append(HijriNotableRow(date: date, card: card))
            }
        }
        return rows
    }
}

/// One line in the list of notable days under the month grid.
struct HijriNotableRow: Identifiable, Equatable {
    let date: Date
    let card: DayCard

    var id: String { "\(Int(date.timeIntervalSince1970))-\(card.id)" }

    /// "Ramadan begins" for the first day of Ramadan, otherwise the card's own title.
    var title: String {
        card.kind == .ramadan ? "Ramadan begins" : card.title
    }
}

/// Hijri calendar: a Gregorian month grid with the Umm al-Qura Hijri day under each date,
/// moved by the user's Hijri adjustment like the rest of the app. Notable days are marked,
/// and tapping a day shows its two dates.
struct HijriCalendarView: View {
    @Environment(\.appClock) private var clock
    @Environment(\.motionEnabled) private var motionEnabled
    @EnvironmentObject private var settings: AppSettings
    @State private var monthOffset = 0
    /// The day the user tapped, or nil to show today.
    @State private var selectedDate: Date?

    private let math = HijriCalendarMath()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    private var rules: DayCardRules {
        DayCardRules(timeZone: math.gregorian.timeZone, hijriAdjustment: settings.hijriAdjustment)
    }

    var body: some View {
        let now = clock.now()
        let rules = self.rules
        let monthStart = math.monthStart(containing: now, offset: monthOffset)
        let showsCurrentMonth = monthOffset == 0
        let titleDate = showsCurrentMonth ? now : middleOfMonth(monthStart)
        let slots = math.slots(forMonthStarting: monthStart)
        let dates = slots.compactMap { $0.cell?.date }
        let notable = HijriNotableDays.listed(in: dates, rules: rules)
        let detailDate = selectedDate ?? now

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Hijri calendar", identifier: "hijriTitle")
                VStack(spacing: 10) {
                    header(titleDate: titleDate, monthStart: monthStart)
                    weekdayRow
                    LazyVGrid(columns: columns, spacing: 0) {
                        ForEach(slots) { slot in
                            if let cell = slot.cell {
                                dayCell(
                                    cell,
                                    rules: rules,
                                    isToday: math.gregorian.isDate(cell.date, inSameDayAs: now),
                                    isSelected: selectedDate.map { math.gregorian.isDate(cell.date, inSameDayAs: $0) } ?? false
                                )
                            } else {
                                Color.clear
                                    .frame(minHeight: 50)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    legend
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)

                detailCard(for: detailDate, rules: rules, isToday: math.gregorian.isDate(detailDate, inSameDayAs: now))

                if !notable.isEmpty {
                    notableCard(notable)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Hijri dates use the Umm al-Qura calculation and can differ by a day from local moon sighting.")
                    Text(DayCardRules.calculatedDateNote)
                    if settings.hijriAdjustment != 0 {
                        Text(verbatim: "Your Hijri adjustment is applied: \(HijriNotableDays.adjustmentText(settings.hijriAdjustment)).")
                            .accessibilityIdentifier("hijriAdjustmentNote")
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(MorePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .moreSkyBackground(.calendar)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: monthOffset)
    }

    /// `date` moved by the user's adjustment, for naming the Hijri month.
    private func adjusted(_ date: Date) -> Date {
        math.gregorian.date(byAdding: .day, value: rules.hijriAdjustment, to: date) ?? date
    }

    // MARK: - Header

    private func header(titleDate: Date, monthStart: Date) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                monthButton(symbol: "chevron.left", label: "Previous month", identifier: "hijriPrevious") {
                    changeMonth(by: -1)
                }
                VStack(spacing: 2) {
                    Text(math.hijriMonthTitle(for: adjusted(titleDate)))
                        .fsDisplayFont(size: 26, relativeTo: .title2)
                        .multilineTextAlignment(.center)
                        .fsOneLine(minimumScale: 0.6)
                        .accessibilityIdentifier("hijriMonthTitle")
                    Text(math.gregorianMonthTitle(for: monthStart))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .accessibilityIdentifier("gregorianMonthTitle")
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                monthButton(symbol: "chevron.right", label: "Next month", identifier: "hijriNext") {
                    changeMonth(by: 1)
                }
            }
            if monthOffset != 0 {
                Button {
                    selectedDate = nil
                    monthOffset = 0
                } label: {
                    Label("Back to today", systemImage: "arrow.uturn.backward")
                        .font(.footnote.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hijriToday")
            }
        }
    }

    private func changeMonth(by step: Int) {
        // Twenty years each way is plenty, and keeps the calendar maths well inside its range.
        let next = min(max(monthOffset + step, -240), 240)
        guard next != monthOffset else { return }
        selectedDate = nil
        monthOffset = next
    }

    private func monthButton(
        symbol: String,
        label: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(FSColor.emphasisFill))
                .overlay(Circle().strokeBorder(FSColor.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    private var weekdayRow: some View {
        let symbols = math.weekdaySymbols
        return HStack(spacing: 0) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { item in
                Text(item.element)
                    .font(.caption.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(MorePalette.secondaryText)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Day cells

    private func dayCell(_ cell: HijriDayCell, rules: DayCardRules, isToday: Bool, isSelected: Bool) -> some View {
        let hijriDay = rules.hijriDay(for: cell.date)?.day ?? cell.hijriDay
        let cards = HijriNotableDays.cards(on: cell.date, rules: rules)
        let isRamadan = HijriNotableDays.isRamadan(cell.date, rules: rules)
        // Ramadan days are tinted as a whole month, so only the other days get a dot.
        let showsDot = cards.contains { $0.kind != .ramadan }
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
        return Button {
            selectedDate = cell.date
        } label: {
            VStack(spacing: 0) {
                Text(verbatim: "\(cell.gregorianDay)")
                    .font(.subheadline.weight(isToday ? .black : .semibold))
                Text(verbatim: "\(hijriDay)")
                    .font(.caption2.weight(.semibold))
                    .opacity(0.75)
                Circle()
                    .fill(isToday ? MorePalette.ink : MorePalette.gold)
                    .frame(width: 4, height: 4)
                    .opacity(showsDot ? 1 : 0)
                    .padding(.top, 1)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isToday ? MorePalette.ink : MorePalette.primaryText)
            .frame(width: 40, height: 46)
            .background(dayBackground(shape, isToday: isToday, isRamadan: isRamadan))
            .overlay(shape.strokeBorder(MorePalette.gold, lineWidth: isSelected && !isToday ? 1.5 : 0))
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Seven columns leave no room for more. The card under the grid shows the date at full size.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(Text(dayLabel(cell, hijriDay: hijriDay, cards: cards, isToday: isToday)))
        .accessibilityAddTraits(isSelected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("hijriDay-\(cell.gregorianDay)")
    }

    @ViewBuilder
    private func dayBackground(_ shape: RoundedRectangle, isToday: Bool, isRamadan: Bool) -> some View {
        if isToday {
            shape.fsFill(MorePalette.goldGradient, shadow: MorePalette.gold.opacity(0.4), radius: 10, y: 6)
        } else if isRamadan {
            shape.fill(FSColor.emphasisFill)
        } else {
            Color.clear
        }
    }

    private func dayLabel(_ cell: HijriDayCell, hijriDay: Int, cards: [DayCard], isToday: Bool) -> String {
        var parts = ["\(math.gregorianDayTitle(for: cell.date)), Hijri day \(hijriDay)"]
        parts.append(contentsOf: cards.map(\.title))
        if isToday {
            parts.append("today")
        }
        return parts.joined(separator: ", ")
    }

    private var legend: some View {
        FSAdaptiveStack(spacing: 14, stackedSpacing: 4) {
            legendItem("Today") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous).fill(MorePalette.goldGradient)
            }
            legendItem("Ramadan") {
                RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous)
                    .fill(FSColor.emphasisFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous)
                            .strokeBorder(FSColor.hairline, lineWidth: 1)
                    )
            }
            legendItem("Notable day") {
                Circle().fill(MorePalette.gold).padding(3)
            }
            Spacer(minLength: 0)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(MorePalette.secondaryText)
        .fsOneLine(minimumScale: 0.75)
        .padding(.horizontal, 4)
        .padding(.top, 2)
        .accessibilityHidden(true)
    }

    private func legendItem<Mark: View>(_ title: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 5) {
            mark()
                .frame(width: 11, height: 11)
            Text(title)
        }
    }

    // MARK: - Detail and list

    /// The two dates of the tapped day (or today), with any notable day on it.
    private func detailCard(for date: Date, rules: DayCardRules, isToday: Bool) -> some View {
        let cards = HijriNotableDays.cards(on: date, rules: rules)
        let hijriText = RamadanCalendar(timeZone: math.gregorian.timeZone).hijriDateText(for: adjusted(date))
        return VStack(alignment: .leading, spacing: 6) {
            MoreCaption(text: isToday ? "Today" : "Selected day")
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: hijriText)
                .fsDisplayFont(size: 24, relativeTo: .title2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("hijriDetailHijri")
            Text(Self.fullDateFormatter(math.gregorian).string(from: date))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityIdentifier("hijriDetailGregorian")
            ForEach(cards) { card in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: card.symbol)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(MorePalette.gold)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(card.title)
                            .font(.subheadline.weight(.heavy))
                        // A note written for the day itself is shown only on that day;
                        // the calculated date note always applies.
                        if let subtitle = card.subtitle, isToday || subtitle == DayCardRules.calculatedDateNote || card.kind == .ramadan {
                            Text(subtitle)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MorePalette.secondaryText)
                        }
                    }
                }
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
        .animation(motionEnabled ? .easeOut(duration: 0.2) : nil, value: date)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hijriDetail")
    }

    private func notableCard(_ rows: [HijriNotableRow]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("In this month")
                .font(.headline.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Divider().overlay(FSColor.hairline)
                }
                Button {
                    selectedDate = row.date
                } label: {
                    FSAdaptiveStack(alignment: .firstTextBaseline, spacing: 10, stackedSpacing: 2) {
                        Image(systemName: row.card.symbol)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(MorePalette.gold)
                            .frame(minWidth: 22)
                            .accessibilityHidden(true)
                        Text(row.title)
                            .font(.subheadline.weight(.bold))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(math.gregorianDayTitle(for: row.date))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hijriNotable")
    }

    private static func fullDateFormatter(_ calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = calendar.locale ?? Locale.current
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMMy")
        return formatter
    }

    private func middleOfMonth(_ monthStart: Date) -> Date {
        math.gregorian.date(byAdding: .day, value: 14, to: monthStart) ?? monthStart
    }
}
