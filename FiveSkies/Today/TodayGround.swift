import SwiftUI

/// "More for today": the ground below the fifth horizon, for everything that does not belong on the
/// sky. The day's reminders, today's reading, the place to pick up again, the tracker, and where the
/// times are for. Plain rows. Its title shows above the tab bar, so one can see that there is more.
struct TodayGround: View {
    let now: Date
    /// The day the marks belong to, see `PrayerDay.trackedDate`.
    let marked: Date
    let timeZone: TimeZone
    /// The height of the title strip.
    let peek: Double
    let markedToday: Int
    /// "Current location" or the chosen city. nil while the header says where the times are for.
    let place: String?
    let placeHint: String
    /// Brings the ground up. nil where it is in view from the start.
    let reveal: (() -> Void)?
    let openPlace: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            VStack(alignment: .leading, spacing: 0) {
                TodayDayCards(now: now, timeZone: timeZone)
                DailyPortionCard(now: now)
                ContinueCard(now: now)
                TodayTrackerRow(now: marked, isLastNight: !Calendar.current.isDate(marked, inSameDayAs: now), markedToday: markedToday)
                if let place {
                    TodayRowLine()
                    Button(action: openPlace) {
                        FSRow(place, symbol: "location", line: "Where these times are for")
                    }
                    .buttonStyle(FSRowButtonStyle())
                    .accessibilityHint(Text(verbatim: placeHint))
                    .accessibilityIdentifier("locationPill")
                }
            }
            // The rows bring their own 16 points; their words start under the names of the prayers.
            .padding(.horizontal, TodayLook.margin - Double(FSRow.sideInset))
        }
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private var title: some View {
        if let reveal {
            Button(action: reveal) {
                HStack(spacing: 6) {
                    Text("More for today")
                    TodayMoreChevron()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .padding(.horizontal, TodayLook.margin)
                .frame(maxWidth: .infinity)
                .frame(minHeight: peek)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(Text("Shows the rest of the page"))
            .accessibilityIdentifier("todayMore")
        }
    }
}

/// Points down while the ground is still below. A view of its own: only this follows the scrolling.
private struct TodayMoreChevron: View {
    @Environment(WorldCamera.self) private var camera
    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        let isAway = camera.page == .today && camera.scroll > 24
        Image(systemName: "chevron.down")
            .font(.caption.weight(.bold))
            .opacity(isAway ? 0 : 1)
            .animation(motionEnabled ? .easeOut(duration: 0.25) : nil, value: isAway)
            .accessibilityHidden(true)
    }
}

/// The hairline between two rows of the ground.
struct TodayRowLine: View {
    var body: some View {
        FSRowDivider()
            .padding(.trailing, FSCardPadding.regular)
    }
}

/// "3 of 5 today", with the streak or the pause. Opens You, where the tracker is.
/// Read again when a prayer is marked, when Today comes back and after a restored backup.
private struct TodayTrackerRow: View {
    let now: Date
    let isLastNight: Bool
    let markedToday: Int

    @EnvironmentObject private var navigator: QuranNavigator
    @State private var summary: TrackerChipsSummary

    init(now: Date, isLastNight: Bool, markedToday: Int) {
        self.now = now
        self.isLastNight = isLastNight
        self.markedToday = markedToday
        _summary = State(initialValue: TrackerChipsSummary(markedToday: 0, streak: 0, isPausedToday: false))
    }

    var body: some View {
        let isFull = summary.markedToday >= Prayer.allCases.count
        Button {
            navigator.show(AppRoute(tab: .you))
        } label: {
            FSRow(
                "\(summary.markedToday) of \(Prayer.allCases.count) \(isLastNight ? "last night" : "today")",
                symbol: isFull ? "checkmark.circle.fill" : "circle.dashed",
                value: value
            )
        }
        .buttonStyle(FSRowButtonStyle())
        .accessibilityHint(Text("Opens You"))
        .accessibilityIdentifier("trackerChips")
        .onAppear(perform: refresh)
        .onChange(of: markedToday) { _, _ in refresh() }
        .onChange(of: now) { _, _ in refresh() }
        .onBackupRestored(refresh)
    }

    private var value: String? {
        if summary.isPausedToday { return "Paused" }
        return summary.streak > 0 ? "Streak \(summary.streak)" : nil
    }

    private func refresh() {
        let next = TrackerHistory.load().chipsSummary(today: now)
        if next != summary {
            summary = next
        }
    }
}
