import SwiftUI

/// The day reminders, as the first rows of the ground on Today: Friday, Ramadan, the white days,
/// Monday and Thursday, the Eid days and the Day of Arafah (`DayCardRules`). At most two show. Each
/// can be hidden for the day. Shows nothing, and takes no space, when none applies.
/// No timer of its own: it follows `now`, which Today already refreshes.
struct TodayDayCards: View {
    let now: Date
    let timeZone: TimeZone

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.motionEnabled) private var motionEnabled
    /// Bumped on each dismissal, so the view reads the store again and plays a light haptic.
    @State private var dismissCount = 0

    private let store: DayCardDismissals
    private let overrideDate: Date?

    init(now: Date, timeZone: TimeZone) {
        self.now = now
        self.timeZone = timeZone
        store = DayCardDismissals()
        overrideDate = DayCardsLaunchOptions().date(in: timeZone)
    }

    var body: some View {
        let rules = DayCardRules(timeZone: timeZone, hijriAdjustment: settings.hijriAdjustment)
        let date = overrideDate ?? now
        let key = rules.dayKey(for: date)
        // Reading `dismissCount` here ties the store read to each dismissal.
        let _ = dismissCount
        let shown = rules.cards(for: date, hiding: store.hidden(on: key))
        // An empty stack takes no space, and keeps the haptic alive when the last card goes.
        VStack(spacing: 0) {
            if !shown.isEmpty {
                VStack(spacing: 0) {
                    ForEach(shown) { card in
                        row(card, dayKey: key)
                        TodayRowLine()
                    }
                }
                .transition(.opacity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dayCards")
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: dismissCount)
    }

    private func row(_ card: DayCard, dayKey: String) -> some View {
        HStack(spacing: 0) {
            FSRow(card.title, symbol: card.symbol, line: card.subtitle, trailing: .none)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("dayCard-\(card.id)")
            Button {
                dismiss(card, dayKey: dayKey)
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.85))
            .accessibilityLabel(Text("Hide \(card.title) for today"))
            .accessibilityIdentifier("dayCardHide-\(card.id)")
        }
        .padding(.trailing, 4)
        .transition(.opacity)
    }

    private func dismiss(_ card: DayCard, dayKey: String) {
        store.hide(card.id, on: dayKey)
        if motionEnabled {
            withAnimation(.easeOut(duration: 0.25)) {
                dismissCount += 1
            }
        } else {
            dismissCount += 1
        }
    }
}
