import SwiftUI

/// The reading part of the Goals screen: today's portion, pages read, the week and the streak.
/// It shows the same plan and the same days as the Today card and the reading plan screen,
/// so there is one plan and one history, wherever they are opened from.
@MainActor
struct GoalsReadingSection: View {
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @ObservedObject private var reading: DailyReading
    @ObservedObject private var plans: ReadingPlanStore
    @ObservedObject private var history: ReadingHistoryStore

    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    @State private var today = Date()

    private let calendar = Calendar.current

    init() {
        let shared = DailyReading.shared
        _reading = ObservedObject(wrappedValue: shared)
        _plans = ObservedObject(wrappedValue: shared.plans)
        _history = ObservedObject(wrappedValue: shared.history)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let data = quran.data {
                loaded(data)
            } else {
                ProgressView()
                    .tint(FSColor.accent)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .onAppear {
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refresh()
            }
        }
        .onChange(of: quran.data == nil) { _, _ in
            refresh()
        }
        .sensoryFeedback(.success, trigger: reading.doneCount)
        .readingMoment(reading)
    }

    private func refresh() {
        today = clock.now()
        plans.reload()
        history.reload()
        if let data = quran.data {
            reading.attach(data)
        }
    }

    private func loaded(_ data: QuranData) -> some View {
        let model = DailyPortionCardModel.make(plan: plans.plan, data: data, today: today, calendar: calendar, resume: nil)
        let stamp = DayStamp(date: today, calendar: calendar)
        let summary = ReadingStreak.summary(days: history.days, today: stamp)
        let week = ReadingStreak.week(containing: stamp, firstWeekday: calendar.firstWeekday, days: history.days)
        return VStack(alignment: .leading, spacing: 14) {
            FSAdaptiveStack(alignment: .center, spacing: 16) {
                if let plan = plans.plan {
                    ReadingPlanRing(pagesRead: plan.pagesRead)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if let plan = plans.plan {
                        MoreCaption(text: plan.kind.title)
                    }
                    Text(verbatim: model.title)
                        .font(.title3.weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("goalsReadingTitle")
                    if !model.detail.isEmpty {
                        Text(verbatim: model.detail)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }

            if plans.plan != nil {
                ReadingWeekStrip(cells: week, calendar: calendar)
                Text(verbatim: Self.streakLine(summary))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("goalsReadingStreak")
            }

            if let target = model.target {
                Button {
                    navigator.open(QuranReaderTarget(sura: target.sura, aya: target.aya))
                } label: {
                    Label(model.state == .doneToday ? "Open the next pages" : "Open today's reading", systemImage: "book")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                                .fill(MorePalette.goldGradient)
                        )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("goalsReadingOpen")
            }

            NavigationLink {
                ReadingPlanView(data: data) { target in
                    navigator.open(target)
                }
                .miniPlayer()
            } label: {
                HStack {
                    Text(plans.plan == nil ? "Choose a reading plan" : "Plan, month and reminder")
                        .font(.subheadline.weight(.heavy))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(MorePalette.primaryText)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                        .fill(FSColor.emphasisFill)
                )
                .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("goalsReadingPlan")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goalsReadingCard")
    }

    /// "Streak: 5 days. Best: 12 days."
    static func streakLine(_ summary: ReadingStreakSummary) -> String {
        "Streak: \(ReadingStreakText.days(summary.current)). Best: \(ReadingStreakText.days(summary.best))."
    }
}
