import SwiftUI

/// A private count of prayers the user wants to make up. The user moves it up and down by hand;
/// the app never changes it and says nothing about what it should be.
struct MakeUpStore {
    static let storageKey = "tracker.makeUpCount"
    static let range = 0...99_999

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var count: Int {
        Self.clamped(defaults.integer(forKey: Self.storageKey))
    }

    /// Saves `value`, held inside `range`, and returns what was saved.
    @discardableResult
    func set(_ value: Int) -> Int {
        let next = Self.clamped(value)
        defaults.set(next, forKey: Self.storageKey)
        return next
    }

    /// Moves the count by `step` and returns the new count.
    @discardableResult
    func adjust(by step: Int) -> Int {
        set(count + step)
    }

    static func clamped(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// Reads a typed count. Only whole numbers inside `range` are accepted.
    static func parse(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 6, let value = Int(trimmed), range.contains(value) else {
            return nil
        }
        return value
    }
}

/// The tracker as plain text, for sharing or keeping.
enum TrackerExport {
    /// The most days a record lists, newest last.
    static let maxDays = 366

    /// One line per day from the first tracked day (or `maxDays` ago, whichever is later) to today.
    static func text(history: TrackerHistory, today: Date, makeUpCount: Int = 0) -> String {
        var lines: [String] = ["Five Skies prayer record"]
        let calculator = history.calculator
        let todayKey = calculator.dayKey(for: today)
        lines.append("Made on \(todayKey)")
        lines.append("")
        lines.append("Current streak: \(daysText(history.currentStreak(today: today)))")
        lines.append("Best streak: \(daysText(history.bestStreak()))")
        lines.append("Days with all five: \(history.fullDayCount)")
        lines.append("Prayers marked: \(history.markedPrayerCount)")
        if makeUpCount > 0 {
            lines.append("To make up: \(makeUpCount)")
        }
        lines.append("")

        let days = exportDays(history: history, today: today)
        if days.isEmpty {
            lines.append("Nothing marked yet.")
        } else {
            for date in days {
                lines.append(line(for: history.status(for: date, today: today)))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The days the record lists, oldest first. Empty before the user ever tracked.
    static func exportDays(history: TrackerHistory, today: Date) -> [Date] {
        guard let firstKey = history.firstTrackedKey else { return [] }
        let all = history.lastDays(maxDays, endingOn: today)
        return all.filter { history.calculator.dayKey(for: $0) >= firstKey }
    }

    /// "2026-11-26  4 of 5  Fajr, Dhuhr, Asr, Isha", with "paused" added on a paused day.
    static func line(for status: TrackerDayStatus) -> String {
        let total = Prayer.allCases.count
        let names = Prayer.allCases.filter { status.prayed.contains($0) }.map(\.displayName)
        var parts = [status.key, "\(names.count) of \(total)"]
        if !names.isEmpty {
            parts.append(names.joined(separator: ", "))
        }
        if status.isPaused {
            parts.append("paused")
        }
        return parts.joined(separator: "  ")
    }

    static func daysText(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }
}

/// The day being edited from the month grid.
struct TrackerEditDay: Identifiable, Equatable {
    let date: Date
    let key: String

    var id: String { key }
}

/// A small sheet to mark or clear the five prayers of one past day.
struct TrackerDayEditor: View {
    let day: TrackerEditDay
    let title: String
    let store: PrayedStore
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var prayed: Set<Prayer> = []

    // Written out so the private state above cannot make the memberwise init private.
    init(day: TrackerEditDay, title: String, store: PrayedStore, onChange: @escaping () -> Void) {
        self.day = day
        self.title = title
        self.store = store
        self.onChange = onChange
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: "\(prayed.count) of \(Prayer.allCases.count) marked")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .accessibilityIdentifier("dayEditorCount")
                    VStack(spacing: 0) {
                        ForEach(Prayer.allCases) { prayer in
                            if prayer != Prayer.allCases.first {
                                Divider().overlay(FSColor.hairline)
                            }
                            row(prayer)
                        }
                    }
                    .padding(.horizontal, 16)
                    .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
                    FSAdaptiveStack(spacing: 10) {
                        bulkButton(title: "Mark all five", identifier: "dayEditorAll") {
                            setAll(true)
                        }
                        bulkButton(title: "Clear the day", identifier: "dayEditorClear") {
                            setAll(false)
                        }
                    }
                }
                .foregroundStyle(MorePalette.primaryText)
                .padding(16)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("dayEditorDone")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            prayed = store.prayers(on: day.date)
        }
    }

    private func row(_ prayer: Prayer) -> some View {
        let isOn = prayed.contains(prayer)
        return Button {
            store.setPrayed(!isOn, prayer, on: day.date)
            prayed = store.prayers(on: day.date)
            onChange()
        } label: {
            HStack(spacing: 12) {
                Text(prayer.displayName)
                    .font(.headline.weight(.bold))
                Spacer(minLength: 8)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isOn ? MorePalette.mint : FSColor.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityLabel(Text(prayer.displayName))
        .accessibilityValue(Text(isOn ? "Prayed" : "Not marked"))
        .accessibilityAddTraits(isOn ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("dayEditor-\(prayer.rawValue)")
    }

    private func bulkButton(title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 48)
                .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
                .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func setAll(_ value: Bool) {
        for prayer in Prayer.allCases {
            store.setPrayed(value, prayer, on: day.date)
        }
        prayed = store.prayers(on: day.date)
        onChange()
    }
}
