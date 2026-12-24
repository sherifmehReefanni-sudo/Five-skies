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

/// The day being edited, from the wall of tiles or the tracker's month.
struct TrackerEditDay: Identifiable, Equatable {
    let date: Date
    let key: String

    var id: String { key }
}

/// One day in full: its tile, large, and the five prayers to mark or clear.
struct TrackerDayEditor: View {
    let day: TrackerEditDay
    let title: String
    let store: PrayedStore
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var prayed: Set<Prayer> = []
    @State private var isOpen = false
    /// Goes up with every mark made here, for the haptic. Opening a day is not one.
    @State private var changes = 0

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
                VStack(spacing: 18) {
                    tile
                    Text(verbatim: "\(prayed.count) of \(Prayer.allCases.count) marked")
                        .font(.body)
                        .foregroundStyle(FSColor.secondary)
                        .accessibilityIdentifier("dayEditorCount")
                    FSRowGroup(dividerInset: Self.dotSize + 12 + FSRow.sideInset) {
                        ForEach(Prayer.allCases) { prayer in
                            row(prayer)
                        }
                    }
                    .buttonStyle(FSRowButtonStyle())
                    .padding(.horizontal, -FSRow.sideInset)
                    FSAdaptiveStack(spacing: 10) {
                        bulkButton(title: "Mark all five", identifier: "dayEditorAll") {
                            setAll(true)
                        }
                        bulkButton(title: "Clear the day", identifier: "dayEditorClear") {
                            setAll(false)
                        }
                    }
                }
                .foregroundStyle(FSColor.text)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .fsGround()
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
        .presentationDetents([.large])
        .sensoryFeedback(trigger: changes) { _, _ in
            prayed.count == Prayer.allCases.count ? SensoryFeedback.success : SensoryFeedback.selection
        }
        .onAppear {
            prayed = store.prayers(on: day.date)
            withAnimation(motionEnabled ? .spring(response: 0.6, dampingFraction: 0.72) : nil) {
                isOpen = true
            }
        }
    }

    private var tile: some View {
        let shown = isOpen || !motionEnabled
        return WorldTile(done: prayed, field: FSColor.emphasisFill, line: FSColor.secondary, lineWidth: 2)
            .frame(width: 190, height: 190)
            .scaleEffect(shown ? 1 : 0.2)
            .rotationEffect(.degrees(shown ? 0 : -135))
            .opacity(shown ? 1 : 0)
            .padding(.top, 12)
    }

    private static let dotSize: CGFloat = 16

    private func row(_ prayer: Prayer) -> some View {
        let isOn = prayed.contains(prayer)
        return Button {
            change { store.setPrayed(!isOn, prayer, on: day.date) }
        } label: {
            HStack(spacing: 12) {
                // The colour this prayer adds to the tile.
                WorldStar()
                    .fill(Color(hex: WorldSky.of(prayer).tile))
                    .frame(width: Self.dotSize, height: Self.dotSize)
                    .accessibilityHidden(true)
                Text(verbatim: prayer.displayName)
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                FSCheck(isOn: isOn)
            }
            .padding(.horizontal, FSRow.sideInset)
            .frame(minHeight: FSRow.minHeight)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: prayer.displayName))
        .accessibilityValue(Text(isOn ? "Prayed" : "Not marked"))
        .accessibilityAddTraits(isOn ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("dayEditor-\(prayer.rawValue)")
    }

    private func bulkButton(title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .fsOneLine()
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(FSColor.emphasisFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func setAll(_ value: Bool) {
        change {
            for prayer in Prayer.allCases {
                store.setPrayed(value, prayer, on: day.date)
            }
        }
    }

    /// Writes to the store, then shows what is stored.
    private func change(_ write: () -> Void) {
        write()
        withAnimation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.7) : nil) {
            prayed = store.prayers(on: day.date)
        }
        changes += 1
        onChange()
    }
}
