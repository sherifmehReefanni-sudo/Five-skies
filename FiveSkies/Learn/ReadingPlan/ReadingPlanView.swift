import SwiftUI

/// The reading plan: pick a pace that fits, then one portion a day, shown as surahs and ayahs.
/// A skipped day never grows the next portion: the end day slips, and the reader may catch up
/// or move the end day. Below the plan: the week, the streak, the month, and the reminder.
/// Pushed inside the Learn tab's NavigationStack, and from the Goals screen and the Today card.
@MainActor
struct ReadingPlanView: View {
    let data: QuranData
    let onOpen: (QuranReaderTarget) -> Void

    @ObservedObject private var store: ReadingPlanStore
    @ObservedObject private var reading: DailyReading

    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    /// Read from the clock on appear and whenever the app comes back, so a new day shows.
    @State private var today = Date()
    @State private var isChoosing = false
    @State private var pace = ReadingPlanKind.defaultPace
    @State private var minutes = ReadingPlanKind.defaultMinutes
    @State private var endDate = Date()
    @State private var pendingKind: ReadingPlanKind?
    @State private var confirmsChange = false

    private let calendar = Calendar.current

    init(data: QuranData, onOpen: @escaping (QuranReaderTarget) -> Void) {
        self.data = data
        self.onOpen = onOpen
        let shared = DailyReading.shared
        _reading = ObservedObject(wrappedValue: shared)
        _store = ObservedObject(wrappedValue: shared.plans)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MoreScreenTitle(text: "Reading plan", identifier: "readingPlanTitle")
                Text("Pick a pace that fits your day. You can change it at any time.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)

                if let plan = store.plan, !isChoosing {
                    if plan.isFinished {
                        finishedCard(plan)
                    } else {
                        planCard(plan)
                        if let schedule = plan.schedule(on: today, calendar: calendar) {
                            scheduleCard(plan, schedule)
                        }
                    }
                    ReadingHistoryCard(history: reading.history)
                    DailyReminderCard(store: DailyReminderStore.shared)
                    speedCard
                } else {
                    choices
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("readingPlan")
        .onAppear {
            refresh()
            endDate = calendar.date(byAdding: .day, value: 90, to: clock.now()) ?? clock.now()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refresh()
            }
        }
        .sensoryFeedback(.success, trigger: reading.doneCount)
        .confirmationDialog("Change your plan?", isPresented: $confirmsChange, titleVisibility: .visible) {
            Button("Change plan") {
                if let kind = pendingKind {
                    store.change(to: kind, today: today)
                }
                pendingKind = nil
                isChoosing = false
            }
            Button("Cancel", role: .cancel) {
                pendingKind = nil
            }
        } message: {
            Text("The pages you have read stay read. What is left is spread over the new plan, starting today.")
        }
        .readingMoment(reading)
    }

    private func refresh() {
        today = clock.now()
        store.reload()
        reading.attach(data)
    }

    // MARK: - Choosing a plan

    private var choices: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ReadingPlanKind.dayChoices, id: \.self) { days in
                Button {
                    choose(.days(days))
                } label: {
                    ReadingPlanChoiceLabel(
                        title: ReadingPlanKind.days(days).title,
                        detail: "About \(ReadingPlanText.pagesPerDay(ReadingPlanMath.pagesPerDay(forDays: days)))",
                        symbol: "calendar"
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planDays\(days)")
            }

            Button {
                choose(.pace(pagesPerDay: 1))
            } label: {
                ReadingPlanChoiceLabel(
                    title: ReadingPlanKind.pace(pagesPerDay: 1).title,
                    detail: "One page, at any time of day",
                    symbol: "doc.text"
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("planPageADay")

            VStack(alignment: .leading, spacing: 12) {
                Button {
                    choose(.minutes(minutes))
                } label: {
                    ReadingPlanChoiceLabel(
                        title: ReadingPlanText.minutesPerDay(minutes),
                        detail: "About \(ReadingPlanText.pagesPerDay(ReadingPace.pages(minutes: minutes, wordsPerMinute: store.wordsPerMinute)))",
                        symbol: "clock",
                        hasGlass: false
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planMinutes")

                Picker("Minutes a day", selection: $minutes) {
                    ForEach(ReadingPlanKind.minuteChoices, id: \.self) { count in
                        Text(verbatim: String(count)).tag(count)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .accessibilityIdentifier("planMinutesPicker")
            }
            .moreGlass(.light, cornerRadius: FSRadius.medium)

            Button {
                choose(.juzPerWeek(1))
            } label: {
                ReadingPlanChoiceLabel(
                    title: ReadingPlanKind.juzPerWeek(1).title,
                    detail: "About 3 pages a day, around 30 weeks",
                    symbol: "square.stack.3d.up"
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("planJuzWeek")

            VStack(alignment: .leading, spacing: 12) {
                Button {
                    choose(.pace(pagesPerDay: pace))
                } label: {
                    ReadingPlanChoiceLabel(
                        title: "My own pace",
                        detail: ReadingPlanText.pagesPerDay(pace),
                        symbol: "leaf",
                        hasGlass: false
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planPace")

                Picker("Pages a day", selection: $pace) {
                    ForEach(ReadingPlanKind.paceChoices, id: \.self) { count in
                        Text(verbatim: String(count)).tag(count)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .accessibilityIdentifier("planPacePicker")
            }
            .moreGlass(.light, cornerRadius: FSRadius.medium)

            VStack(alignment: .leading, spacing: 8) {
                Button {
                    choose(.endDate(DayStamp(date: endDate, calendar: calendar).value))
                } label: {
                    ReadingPlanChoiceLabel(
                        title: "Finish by a day I choose",
                        detail: "About \(ReadingPlanText.pagesPerDay(pagesPerDay(endingOn: endDate)))",
                        symbol: "flag",
                        hasGlass: false
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planEndDate")

                DatePicker(
                    "End day",
                    selection: $endDate,
                    in: (calendar.date(byAdding: .day, value: 1, to: today) ?? today)...,
                    displayedComponents: .date
                )
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .accessibilityIdentifier("planEndDatePicker")
            }
            .moreGlass(.light, cornerRadius: FSRadius.medium)

            speedCard

            if store.plan != nil {
                Button {
                    isChoosing = false
                } label: {
                    Text("Keep my plan")
                        .font(.subheadline.weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(ReadingPlanButtonFill(filled: false))
                }
                .buttonStyle(PressScaleButtonStyle())
                .padding(.top, 4)
                .accessibilityIdentifier("planKeep")
            }
        }
    }

    /// The pages a day needed to finish what is left by the chosen day.
    private func pagesPerDay(endingOn date: Date) -> Int {
        let first = min(ReadingPlanMath.pageCount, max(1, store.plan?.nextPage ?? 1))
        let pages = ReadingPlanMath.pageCount - first + 1
        let end = DayStamp(date: date, calendar: calendar)
        let start = DayStamp(date: today, calendar: calendar)
        let days = max(1, end.ordinal - start.ordinal + 1)
        return max(1, (pages + days - 1) / days)
    }

    /// How fast the reader reads. Only changes the time estimates and the minutes plans.
    private var speedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My reading speed")
                .font(.headline.weight(.heavy))
            Text("Used to estimate minutes. Choose what feels true for you.")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Picker("My reading speed", selection: Binding(
                get: { Self.nearestSpeed(store.wordsPerMinute) },
                set: { store.setWordsPerMinute($0) }
            )) {
                ForEach(ReadingPace.choices, id: \.self) { speed in
                    Text(verbatim: ReadingPace.title(speed)).tag(speed)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("planSpeed")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
    }

    static func nearestSpeed(_ value: Int) -> Int {
        ReadingPace.choices.min { abs($0 - value) < abs($1 - value) } ?? ReadingPace.steady
    }

    private func choose(_ kind: ReadingPlanKind) {
        if store.plan == nil {
            store.start(kind, today: today)
            isChoosing = false
        } else {
            pendingKind = kind
            confirmsChange = true
        }
    }

    // MARK: - A plan in progress

    private func planCard(_ plan: ReadingPlan) -> some View {
        let doneToday = plan.isDone(on: today, calendar: calendar)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let range = plan.portion(on: doneToday ? tomorrow : today, calendar: calendar)
        let portion = range.flatMap { reading.portion(for: $0, data: data) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                ReadingPlanRing(pagesRead: plan.pagesRead)
                VStack(alignment: .leading, spacing: 6) {
                    MoreCaption(text: plan.kind.title)
                    if let range {
                        Text(verbatim: headline(range: range, portion: portion, doneToday: doneToday))
                            .font(.title3.weight(.heavy))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("planToday")
                        Text(verbatim: pagesLine(range: range, portion: portion, plan: plan))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("planStartsAt")
                    }
                }
                Spacer(minLength: 0)
            }

            if let portion, portion.pieces.count > 1, portion.pieces.count <= 8 {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(DailyPortionText.lines(portion.pieces).enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("planPieces")
            }

            if let range {
                Button {
                    open(page: range.lowerBound)
                } label: {
                    Label(doneToday ? "Open the next pages" : "Open today's reading", systemImage: "book")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(ReadingPlanButtonFill(filled: true))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planOpenToday")
            }

            Button {
                reading.markTodayDone(today: today, calendar: calendar)
            } label: {
                Label(
                    doneToday ? ReadingPlanText.doneForToday : "I read today's portion",
                    systemImage: doneToday ? "checkmark.circle.fill" : "checkmark.circle"
                )
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(doneToday ? MorePalette.mint : FSColor.text)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(ReadingPlanButtonFill(filled: false))
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(doneToday)
            .accessibilityIdentifier("planDone")

            Button {
                if case .pace(let pagesPerDay) = plan.kind, ReadingPlanKind.paceChoices.contains(pagesPerDay) {
                    pace = pagesPerDay
                }
                if case .minutes(let count) = plan.kind, ReadingPlanKind.minuteChoices.contains(count) {
                    minutes = count
                }
                isChoosing = true
            } label: {
                Text("Change plan")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("planChange")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planCard")
    }

    /// "Today: Al-Baqara 142 to 157", or the pages when the Quran data has no such page.
    private func headline(range: ClosedRange<Int>, portion: DailyPortion?, doneToday: Bool) -> String {
        let what = portion.map { DailyPortionText.range($0.pieces) } ?? ReadingPlanText.pages(range)
        return doneToday ? "Next time: \(what)" : "Today: \(what)"
    }

    /// "Pages 61 to 81, about 40 minutes".
    private func pagesLine(range: ClosedRange<Int>, portion: DailyPortion?, plan: ReadingPlan) -> String {
        let pages = ReadingPlanText.pages(range)
        let line = pages.prefix(1).uppercased() + String(pages.dropFirst())
        guard let portion else { return line }
        return "\(line), \(DailyPortionText.minutes(portion.minutes(wordsPerMinute: plan.wordsPerMinute)))"
    }

    /// Shown only when the plan's own pace now ends after its end day, or while catching up.
    /// Two dates and two choices. No blame.
    @ViewBuilder
    private func scheduleCard(_ plan: ReadingPlan, _ schedule: ReadingPlanSchedule) -> some View {
        if schedule.runsPastEndDay {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: ReadingPlanScheduleText.projected(schedule))
                    .font(.headline.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("planProjected")
                Text(ReadingPlanScheduleText.choose)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if schedule.canCatchUp {
                    Button {
                        store.setCatchUp(true)
                    } label: {
                        Text(verbatim: ReadingPlanScheduleText.catchUp(schedule))
                            .font(.subheadline.weight(.heavy))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(ReadingPlanButtonFill(filled: false))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("planCatchUp")
                }
                Button {
                    store.moveEndDate(today: today, calendar: calendar)
                } label: {
                    Text(verbatim: ReadingPlanScheduleText.moveEnd(schedule))
                        .font(.subheadline.weight(.heavy))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(MorePalette.ink)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(ReadingPlanButtonFill(filled: true))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planMoveEnd")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("planScheduleCard")
        } else if plan.catchUp {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: ReadingPlanScheduleText.catchingUp(schedule))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    store.setCatchUp(false)
                } label: {
                    Text("Back to my usual pace")
                        .font(.footnote.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("planUsualPace")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
            .accessibilityIdentifier("planCatchingUpCard")
        }
    }

    private func finishedCard(_ plan: ReadingPlan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                ReadingPlanRing(pagesRead: plan.pagesRead)
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(FSColor.accentSmallText)
                        .accessibilityHidden(true)
                    Text(ReadingPlanText.finished)
                        .font(.title3.weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("planFinished")
                }
                Spacer(minLength: 0)
            }
            Button {
                store.startAgain(today: today)
            } label: {
                Label("Start again", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(MorePalette.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(ReadingPlanButtonFill(filled: true))
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("planStartAgain")

            Button {
                isChoosing = true
            } label: {
                Text("Choose another plan")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("planChange")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planCard")
    }

    // MARK: - Pages

    /// The first ayah of a page, from the bundled page metadata.
    private func startRef(for page: Int) -> AyahRef? {
        guard data.pageStarts.indices.contains(page - 1) else { return nil }
        return data.pageStarts[page - 1]
    }

    private func open(page: Int) {
        guard let ref = startRef(for: page) else { return }
        onOpen(QuranReaderTarget(sura: ref.sura, aya: ref.aya))
    }
}

/// The words for a plan whose end day has slipped. They state dates and offer choices,
/// and never say what was not done.
enum ReadingPlanScheduleText {
    static let choose = "Both are fine. Pick what suits you."

    /// "At your pace you will finish on 4 Mar 2027."
    static func projected(_ schedule: ReadingPlanSchedule) -> String {
        "At your pace you will finish on \(schedule.projectedDay.mediumText)."
    }

    /// "Catch up: 24 pages a day until 1 Mar 2027".
    static func catchUp(_ schedule: ReadingPlanSchedule) -> String {
        "Catch up: \(ReadingPlanText.pagesPerDay(schedule.catchUpPages)) until \(schedule.endDay.mediumText)"
    }

    /// "Move my end date to 4 Mar 2027".
    static func moveEnd(_ schedule: ReadingPlanSchedule) -> String {
        "Move my end date to \(schedule.projectedDay.mediumText)"
    }

    /// "Catching up: 24 pages a day until 1 Mar 2027."
    static func catchingUp(_ schedule: ReadingPlanSchedule) -> String {
        "Catching up: \(ReadingPlanText.pagesPerDay(schedule.catchUpPages)) until \(schedule.endDay.mediumText)."
    }
}

/// One line for the Learn tab: "Today: pages 12 to 31" or "Make a reading plan".
@MainActor
struct ReadingPlanSummary: View {
    @ObservedObject private var store: ReadingPlanStore
    @Environment(\.appClock) private var clock

    init() {
        _store = ObservedObject(wrappedValue: ReadingPlanStore.shared)
    }

    var body: some View {
        Text(verbatim: ReadingPlanText.summary(plan: store.plan, today: clock.now(), calendar: .current))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("readingPlanSummary")
    }
}

/// Pages read out of 604, as a thin ring. Moves only when motion is on.
struct ReadingPlanRing: View {
    let pagesRead: Int

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        let fraction = ReadingPlanMath.fraction(nextPage: pagesRead + 1)
        return ZStack {
            Circle()
                .stroke(FSColor.hairline, lineWidth: 9)
            Circle()
                .trim(from: 0, to: CGFloat(fraction))
                .stroke(MorePalette.goldGradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(motionEnabled ? .easeOut(duration: 0.6) : nil, value: pagesRead)
            VStack(spacing: 0) {
                Text(verbatim: String(pagesRead))
                    .font(.title2.weight(.black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: "of \(ReadingPlanMath.pageCount)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FSColor.secondary)
            }
            .padding(.horizontal, 12)
        }
        .frame(width: 104, height: 104)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pages read")
        .accessibilityValue(Text(verbatim: "\(pagesRead) of \(ReadingPlanMath.pageCount)"))
        .accessibilityIdentifier("planRing")
    }
}

private struct ReadingPlanChoiceLabel: View {
    let title: String
    let detail: String
    let symbol: String
    /// The pace choice sits inside a card of its own with its picker, so it draws no glass.
    var hasGlass = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(FSColor.panel))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.headline.weight(.heavy))
                Text(verbatim: detail)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
        }
        .foregroundStyle(FSColor.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background {
            if hasGlass {
                Color.clear.moreGlass(.light, cornerRadius: FSRadius.medium)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
    }
}

private struct ReadingPlanButtonFill: View {
    let filled: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if filled {
            shape.fill(MorePalette.goldGradient)
        } else {
            shape.fill(FSColor.panel)
                .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        }
    }
}
