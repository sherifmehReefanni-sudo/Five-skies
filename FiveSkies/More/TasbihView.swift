import SwiftUI
import UIKit

/// Tasbih counter: pick a phrase and a target (33, 99, 100 or your own), tap the circle to count.
/// Reset can be undone until the next count. Below the counter: today's total across all
/// phrases, an optional daily goal, the last seven days, the total this week and a history by day.
struct TasbihView: View {
    @AppStorage("tasbih.count") private var storedCount = 0
    @AppStorage("tasbih.target") private var storedTarget = TasbihCounter.defaultTarget
    @AppStorage("tasbih.rounds") private var storedRounds = 0
    @AppStorage("tasbih.phrase") private var phrase: TasbihPhrase = .subhanAllah
    @AppStorage("tasbih.haptics") private var hapticsOn = true
    /// The target the user typed in, or 0 for none.
    @AppStorage("tasbih.customTarget") private var customTarget = 0
    @AppStorage(DhikrLogStore.dailyGoalKey) private var dailyGoal = 0

    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 88
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase
    /// Whole numbers at rest; animating to the next one pulses the ring once when a round completes.
    @State private var roundPulse: Double = 0
    /// Daily dhikr totals across every phrase.
    @State private var totals = DhikrTotals()
    @State private var now = Date()
    /// Goes up by one each time the daily goal is reached, for the success haptic.
    @State private var goalReached = 0
    /// Whole numbers at rest; animating to the next one pulses the today card once.
    @State private var goalPulse: Double = 0
    /// The count as it was before the last reset, kept until the next count so reset can be undone.
    @State private var undoSnapshot: TasbihCounter?
    @State private var showsCustomTarget = false
    @State private var customTargetText = ""
    @State private var showsAllHistory = false

    private let dhikrStore = DhikrLogStore()

    private let circleSize: CGFloat = 250

    private var counter: TasbihCounter {
        TasbihCounter(count: storedCount, target: storedTarget, rounds: storedRounds, customTarget: customTarget)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                MoreScreenTitle(text: "Tasbih", identifier: "tasbihTitle")
                phrasePicker
                counterButton
                    .padding(.vertical, 8)
                controls
                roundsRow
                hintOrUndo
                todayCard
                    .padding(.top, 8)
                weekCard
                historyCard
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .moreSkyBackground(.tasbih)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reloadTotals)
        .onBackupRestored {
            // An undo from before the restore would write the old count over the restored one.
            undoSnapshot = nil
            reloadTotals()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                reloadTotals()
            }
        }
        .sensoryFeedback(trigger: goalReached) { _, _ in
            hapticsOn ? .success : nil
        }
        .alert("Custom target", isPresented: $showsCustomTarget) {
            TextField("Number", text: $customTargetText)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("tasbihCustomField")
            Button("Set") {
                applyCustomTarget()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A whole number from 1 to 10000.")
        }
    }

    /// The hint under the counter, or the undo row right after a reset.
    @ViewBuilder
    private var hintOrUndo: some View {
        if undoSnapshot != nil {
            HStack(spacing: 12) {
                Text("Count cleared")
                    .font(.subheadline.weight(.bold))
                Spacer(minLength: 8)
                Button(action: undoReset) {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.gold)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Brings back the count from before the reset"))
                .accessibilityIdentifier("tasbihUndo")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
        } else {
            Text("Tap anywhere on the circle to count. It starts over after the target.")
                .font(.caption.weight(.medium))
                .foregroundStyle(MorePalette.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
    }

    private var phrasePicker: some View {
        FSAdaptiveStack(spacing: 8) {
            ForEach(TasbihPhrase.allCases) { item in
                let selected = item == phrase
                Button {
                    if !selected {
                        phrase = item
                        storedCount = 0
                        undoSnapshot = nil
                    }
                } label: {
                    Text(item.title)
                        .font(.footnote.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(selected ? MorePalette.ink : MorePalette.primaryText)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(pill(selected: selected))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
                .accessibilityIdentifier("tasbihPhrase-\(item.rawValue)")
            }
        }
    }

    private var counterButton: some View {
        let current = counter
        return Button(action: tap) {
            ZStack {
                // The glow belongs to the still disc, so counting does not draw it again.
                Circle()
                    .fsFill(FSColor.panel, shadow: MorePalette.gold.opacity(0.18), radius: 30, y: 20)
                Circle()
                    .strokeBorder(FSColor.hairline, lineWidth: 1)
                Circle()
                    .stroke(FSColor.emphasisFill, lineWidth: 8)
                    .padding(12)
                Circle()
                    .trim(from: 0, to: CGFloat(current.progress))
                    .stroke(MorePalette.gold, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(12)
                    .animation(motionEnabled ? .easeOut(duration: 0.25) : nil, value: current.count)
                FSSoftOutline(shape: Circle(), color: MorePalette.goldLight, lineWidth: 12)
                    .padding(12)
                    .modifier(PulseEffect(progress: roundPulse, growth: 0.05))
                    .allowsHitTesting(false)
                VStack(spacing: 2) {
                    Text("\(current.count)")
                        .font(.system(size: countSize, weight: .black))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .contentTransition(.numericText())
                        .animation(motionEnabled ? .easeOut(duration: 0.25) : nil, value: current.count)
                    Text(verbatim: "of \(current.target)")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(MorePalette.secondaryText)
                    Text(phrase.title)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 2)
                }
                // The ring is a fixed size, so its text stops growing before it would spill out.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(36)
            }
            .frame(width: circleSize, height: circleSize)
            // The whole width of the screen around the ring counts as a tap.
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityLabel(Text("Count \(phrase.title), target \(current.target)"))
        .accessibilityValue(Text(verbatim: "\(current.count)"))
        .accessibilityHint(Text("Tap to count"))
        .accessibilityIdentifier("tasbihCounter")
    }

    private var controls: some View {
        VStack(spacing: 10) {
            FSAdaptiveStack(spacing: 8) {
                ForEach(TasbihCounter.targets, id: \.self) { value in
                    let selected = value == counter.target
                    Button {
                        var next = counter
                        next.setTarget(value)
                        save(next)
                        undoSnapshot = nil
                    } label: {
                        Text(verbatim: "\(value)")
                            .font(.headline.weight(.black))
                            .monospacedDigit()
                            .foregroundStyle(selected ? MorePalette.ink : MorePalette.gold)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(pill(selected: selected))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Target \(value)"))
                    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
                    .accessibilityIdentifier("tasbihTarget-\(value)")
                }
                customTargetButton
            }

            Button(action: reset) {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.heavy))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
                    .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Clears the count and the rounds. You can undo it."))
            .accessibilityIdentifier("tasbihReset")

            Toggle(isOn: $hapticsOn) {
                Text("Vibration")
                    .font(.subheadline.weight(.heavy))
            }
            .tint(MorePalette.mint)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
            .accessibilityIdentifier("tasbihHaptics")
        }
    }

    /// The fourth target: a number the user types in.
    private var customTargetButton: some View {
        let current = counter
        let selected = current.hasCustomTarget
        return Button {
            customTargetText = selected ? String(current.target) : (customTarget > 0 ? String(customTarget) : "")
            showsCustomTarget = true
        } label: {
            Text(verbatim: selected ? String(current.target) : "Custom")
                .font(selected ? Font.headline.weight(.black) : Font.subheadline.weight(.heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(selected ? MorePalette.ink : MorePalette.gold)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(pill(selected: selected))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(selected ? "Custom target, \(current.target)" : "Custom target"))
        .accessibilityHint(Text("Type your own target"))
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("tasbihTarget-custom")
    }

    private func applyCustomTarget() {
        guard let value = TasbihCounter.parseCustomTarget(customTargetText) else { return }
        var next = counter
        if TasbihCounter.targets.contains(value) {
            next.setTarget(value)
        } else {
            customTarget = value
            next.setCustomTarget(value)
        }
        save(next)
        undoSnapshot = nil
    }

    private var roundsRow: some View {
        HStack {
            Text("Rounds completed")
                .font(.subheadline.weight(.bold))
            Spacer(minLength: 8)
            Text("\(counter.rounds)")
                .font(.headline.weight(.black))
                .foregroundStyle(MorePalette.mint)
                .accessibilityIdentifier("tasbihRounds")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func pill(selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
        if selected {
            shape.fill(MorePalette.goldGradient)
                .overlay(shape.strokeBorder(MorePalette.goldLight, lineWidth: 1))
        } else {
            shape.fill(FSColor.panel)
                .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        }
    }

    // MARK: - Dhikr stats

    private var todayKey: String {
        dhikrStore.counter.dayKey(for: now)
    }

    private var todayCard: some View {
        let total = totals.total(on: todayKey)
        let goal = GoalProgress(count: total, target: dailyGoal)
        return VStack(alignment: .leading, spacing: 10) {
            FSAdaptiveStack(alignment: .firstTextBaseline) {
                MoreCaption(text: "Today, all phrases")
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                goalMenu
            }
            Text(verbatim: String(total))
                .moreScaledFont(size: 44, weight: .black)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(motionEnabled ? .easeOut(duration: 0.25) : nil, value: total)
                .accessibilityLabel(Text("Today's total"))
                .accessibilityValue(Text(verbatim: String(total)))
                .accessibilityIdentifier("dhikrTodayTotal")
            if dailyGoal > 0 {
                goalBar(goal)
                FSAdaptiveStack {
                    Text(verbatim: "\(goal.text) today")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(MorePalette.secondaryText)
                    Spacer(minLength: 8)
                    if goal.isComplete {
                        Label("Reached", systemImage: "checkmark.seal.fill")
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(MorePalette.mint)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("dhikrGoalProgress")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .overlay(
            FSSoftOutline(
                shape: RoundedRectangle(cornerRadius: MoreMetrics.panelRadius, style: .continuous),
                color: MorePalette.mint,
                lineWidth: 3
            )
                .modifier(PulseEffect(progress: goalPulse, growth: 0.03))
                .allowsHitTesting(false)
        )
    }

    private var goalMenu: some View {
        Menu {
            ForEach(DhikrLogStore.dailyGoalChoices, id: \.self) { choice in
                Button {
                    dailyGoal = choice
                } label: {
                    if choice == dailyGoal {
                        Label(Self.goalTitle(choice), systemImage: "checkmark")
                    } else {
                        Text(Self.goalTitle(choice))
                    }
                }
            }
        } label: {
            Label(dailyGoal > 0 ? "Goal \(dailyGoal)" : "Set a goal", systemImage: "flag")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(MorePalette.gold)
                .frame(minHeight: 44)
        }
        .accessibilityLabel(Text(dailyGoal > 0 ? "Daily goal, \(dailyGoal)" : "Set a daily goal"))
        .accessibilityIdentifier("dhikrDailyGoal")
    }

    private func goalBar(_ goal: GoalProgress) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(FSColor.emphasisFill)
                Capsule()
                    .fill(goal.isComplete ? AnyShapeStyle(MorePalette.mint) : AnyShapeStyle(MorePalette.goldGradient))
                    .frame(width: goal.count > 0 ? max(proxy.size.width * CGFloat(goal.fraction), 10) : 0)
                    .animation(motionEnabled ? .easeOut(duration: 0.3) : nil, value: goal.fraction)
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private var weekCard: some View {
        let math = dhikrStore.counter
        let days = math.lastDays(7, endingOn: now)
        let values = days.map { totals.total(on: math.dayKey(for: $0)) }
        let largest = max(values.max() ?? 0, 1)
        let weekTotal = totals.sum(of: math.weekKeys(containing: now))
        return VStack(alignment: .leading, spacing: 12) {
            FSAdaptiveStack(alignment: .firstTextBaseline) {
                Text("Last 7 days")
                    .font(.headline.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(verbatim: "This week: \(weekTotal)")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(MorePalette.mint)
                    .accessibilityIdentifier("dhikrWeekTotal")
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    dayBar(day: day, value: values[index], largest: largest, isToday: index == days.count - 1)
                }
            }
            .frame(height: 132)
            // Seven bars share the width. VoiceOver reads each day and its count in full.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dhikrWeekChart")
    }

    private func dayBar(day: Date, value: Int, largest: Int, isToday: Bool) -> some View {
        let height = 84 * CGFloat(value) / CGFloat(largest)
        return VStack(spacing: 4) {
            Text(verbatim: value > 0 ? String(value) : " ")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(MorePalette.secondaryText)
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: MoreMetrics.markRadius, style: .continuous)
                .fill(isToday ? AnyShapeStyle(MorePalette.goldGradient) : AnyShapeStyle(FSColor.secondary.opacity(0.6)))
                .frame(height: value > 0 ? max(height, 6) : 3)
                .opacity(value > 0 ? 1 : 0.4)
                .animation(motionEnabled ? .easeOut(duration: 0.3) : nil, value: value)
            Text(Self.weekdayFormatter.string(from: day))
                .font(.caption.weight(.bold))
                .foregroundStyle(isToday ? MorePalette.gold : MorePalette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Self.fullDayFormatter.string(from: day)))
        .accessibilityValue(Text(verbatim: String(value)))
    }

    // MARK: - History by day

    private static let historyPreview = 5

    private var historyCard: some View {
        let rows = TasbihHistory.rows(totals: totals, today: now, days: DhikrLogStore.keptDays, counter: dhikrStore.counter)
        let shown = showsAllHistory ? rows : Array(rows.prefix(Self.historyPreview))
        let best = TasbihHistory.best(rows)
        return VStack(alignment: .leading, spacing: 8) {
            FSAdaptiveStack(alignment: .firstTextBaseline) {
                Text("History")
                    .font(.headline.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(verbatim: "Last \(DhikrLogStore.keptDays) days")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
            }
            if rows.isEmpty {
                Text("Your daily counts will show here.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("dhikrHistoryEmpty")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, row in
                        if index > 0 {
                            Divider().overlay(FSColor.hairline)
                        }
                        historyRow(row, isBest: rows.count > 1 && row.total == best)
                    }
                }
                if rows.count > Self.historyPreview {
                    Button {
                        showsAllHistory.toggle()
                    } label: {
                        Text(showsAllHistory ? "Show fewer days" : "Show all \(rows.count) days")
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(MorePalette.gold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dhikrHistoryToggle")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dhikrHistory")
    }

    private func historyRow(_ row: TasbihHistoryRow, isBest: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(row.key == todayKey ? "Today" : Self.fullDayFormatter.string(from: row.date))
                .font(.subheadline.weight(.semibold))
            if isBest {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(MorePalette.gold)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            Text(verbatim: String(row.total))
                .font(.subheadline.weight(.heavy))
                .monospacedDigit()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(row.key == todayKey ? "Today" : Self.fullDayFormatter.string(from: row.date)))
        .accessibilityValue(Text(verbatim: isBest ? "\(TasbihHistory.countText(row.total)), highest day" : TasbihHistory.countText(row.total)))
    }

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter
    }()

    private static let fullDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter
    }()

    private static func goalTitle(_ choice: Int) -> String {
        choice > 0 ? "\(choice) a day" : "No daily goal"
    }

    private func reloadTotals() {
        now = clock.now()
        totals = dhikrStore.load()
    }

    /// Adds one tap to today's total and celebrates once when the daily goal is reached.
    private func recordTap() {
        let date = clock.now()
        let key = dhikrStore.counter.dayKey(for: date)
        let before = dhikrStore.load().total(on: key)
        let updated = dhikrStore.add(1, at: date)
        let after = updated.total(on: key)
        now = date
        totals = updated
        guard dailyGoal > 0, before < dailyGoal, after >= dailyGoal else { return }
        goalReached += 1
        if motionEnabled {
            withAnimation(.easeOut(duration: 0.9)) {
                goalPulse = floor(goalPulse) + 1
            }
        }
    }

    // MARK: - Counting

    private func tap() {
        var next = counter
        next.increment()
        save(next)
        undoSnapshot = nil
        recordTap()
        let reachedTarget = next.count == next.target
        if reachedTarget && motionEnabled {
            withAnimation(.easeOut(duration: 0.8)) {
                roundPulse = floor(roundPulse) + 1
            }
        }
        if hapticsOn {
            if reachedTarget {
                // A stronger buzz when the target is reached.
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    private func reset() {
        let before = counter
        var next = before
        next.reset()
        save(next)
        // Nothing to bring back when the counter was already clear.
        undoSnapshot = (before.count > 0 || before.rounds > 0) ? before : nil
    }

    private func undoReset() {
        guard let snapshot = undoSnapshot else { return }
        save(snapshot)
        undoSnapshot = nil
        if hapticsOn {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func save(_ value: TasbihCounter) {
        storedCount = value.count
        storedTarget = value.target
        storedRounds = value.rounds
    }
}
