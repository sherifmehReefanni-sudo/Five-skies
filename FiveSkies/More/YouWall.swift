import SwiftUI

/// The words of You. Pure, so tests can check them. They count what was marked and never what is missing.
enum YouText {
    static func lead(isPaused: Bool) -> String {
        isPaused ? "Your tracker is paused. Your streak is held." : "Each prayer you mark adds a piece."
    }

    static func hint(hasTracked: Bool) -> String {
        hasTracked ? "Tap a day to open it." : "Tap today's tile to begin."
    }

    /// The reading place: "Reading: Al-Baqara, ayah 45".
    static func place(for entry: ContinueEntry, suraName: String?) -> String {
        let name = suraName ?? "Surah \(entry.sura)"
        let kind = entry.kind == .listening ? "Listening" : "Reading"
        if let ayah = entry.ayah {
            return "\(kind): \(name), ayah \(ayah)"
        }
        return "\(kind): \(name)"
    }
}

/// The shape of the wall: weeks of seven places, some of them empty at both ends of the month.
enum YouWallLayout {
    /// Each place holds the index of a day in `TrackerMonth.dates`, or nil.
    static func weeks(of month: TrackerMonth) -> [[Int?]] {
        var places: [Int?] = Array(repeating: nil, count: max(0, month.leadingBlanks))
        places += month.dates.indices.map { Optional($0) }
        while places.count % 7 != 0 {
            places.append(nil)
        }
        return stride(from: 0, to: places.count, by: 7).map { Array(places[$0..<$0 + 7]) }
    }

    /// Which way a drag turns the months: 1 to an earlier one (the finger goes right), -1 to a later
    /// one, 0 when the drag was short or meant for scrolling.
    static func turn(for translation: CGSize) -> Int {
        guard abs(translation.width) > 50, abs(translation.width) > abs(translation.height) * 1.6 else { return 0 }
        return translation.width > 0 ? 1 : -1
    }
}

/// The month as a wall of tiles, one for each day, with the name of the month and the way to earlier
/// ones under it. A day that can be marked is a button; days to come, and days before the first one
/// that was ever marked, are only drawn.
struct YouWall: View {
    let history: TrackerHistory
    let today: Date
    let month: TrackerMonth
    let canGoBack: Bool
    let canGoForward: Bool
    /// Plays the tiles in, one after another, when it turns true.
    let revealed: Bool
    /// 1 for the month before, -1 for the one after.
    let turn: (Int) -> Void
    let open: (Date) -> Void

    @Environment(\.motionEnabled) private var motionEnabled
    @GestureState private var isSwiping = false
    /// When the last swipe ended: the same touch must not also open the tile it started on.
    @State private var swipeEnded = Date.distantPast

    // Written out because the private properties above would make the memberwise init private.
    init(
        history: TrackerHistory,
        today: Date,
        month: TrackerMonth,
        canGoBack: Bool,
        canGoForward: Bool,
        revealed: Bool,
        turn: @escaping (Int) -> Void,
        open: @escaping (Date) -> Void
    ) {
        self.history = history
        self.today = today
        self.month = month
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.revealed = revealed
        self.turn = turn
        self.open = open
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            tiles
                .contentShape(Rectangle())
                .simultaneousGesture(swipe)
            footer
        }
    }

    private var tiles: some View {
        let todayKey = history.calculator.dayKey(for: today)
        let names = history.formatter(template: "MMMMd")
        return VStack(spacing: 0) {
            ForEach(Array(YouWallLayout.weeks(of: month).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, place in
                        if let place {
                            tile(place, todayKey: todayKey, names: names)
                        } else {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        // A new month fades in as a whole.
        .id(month.start)
        .transition(.opacity)
    }

    @ViewBuilder
    private func tile(_ index: Int, todayKey: String, names: DateFormatter) -> some View {
        let date = month.dates[index]
        let status = history.status(for: date, today: today)
        let isToday = status.key == todayKey
        let label = TrackerDayText.spoken(name: names.string(from: date), status: status, isToday: isToday)
        let shown = revealed || !motionEnabled
        let picture = YouTile(status: status, isToday: isToday)
            .rotation3DEffect(.degrees(shown ? 0 : -180), axis: (x: 0, y: 1, z: 0))
            .scaleEffect(shown ? 1 : 0.4)
            .opacity(shown ? 1 : 0)
            .animation(
                motionEnabled ? .spring(response: 0.5, dampingFraction: 0.72).delay(Double(index) * 0.022) : nil,
                value: shown
            )
        if status.phase == .active {
            Button {
                guard !isSwiping, Date().timeIntervalSince(swipeEnded) > 0.3 else { return }
                open(date)
            } label: {
                picture
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.86))
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityHint(Text("Opens the day to change what is marked"))
            .accessibilityIdentifier("youDay-\(status.key)")
        } else {
            picture
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityIdentifier("youDay-\(status.key)")
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: history.formatter(template: "MMMMy").string(from: month.start))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(FSColor.onSky)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("youMonthTitle")
                Text(verbatim: YouText.hint(hasTracked: history.hasTracked))
                    .font(.subheadline)
                    .foregroundStyle(FSColor.onSkySecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            monthButton("chevron.left", label: "Previous month", identifier: "youMonthPrevious", isEnabled: canGoBack, by: 1)
            monthButton("chevron.right", label: "Next month", identifier: "youMonthNext", isEnabled: canGoForward, by: -1)
        }
    }

    private func monthButton(_ symbol: String, label: String, identifier: String, isEnabled: Bool, by step: Int) -> some View {
        Button {
            turn(step)
        } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(WorldRoundButtonStyle(fill: FSColor.onSkyFill))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(identifier)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .updating($isSwiping) { value, swiping, _ in
                swiping = abs(value.translation.width) > abs(value.translation.height)
            }
            .onEnded { value in
                let step = YouWallLayout.turn(for: value.translation)
                guard step != 0 else { return }
                swipeEnded = Date()
                turn(step)
            }
    }
}

/// How the tile of a day is drawn on the night sky.
private struct YouTile: View {
    let status: TrackerDayStatus
    let isToday: Bool

    /// Days to come and days before the user began: only just there.
    private var isFaint: Bool { status.phase != .active }

    var body: some View {
        WorldTile(done: status.prayed, field: field, line: line, lineWidth: isToday ? 2.4 : 1)
            .overlay {
                // The tracker's own mark for a paused day with nothing marked.
                if status.isPaused, status.count == 0 {
                    Image(systemName: "pause.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(TrackerPalette.pause)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            }
            // The gap between two tiles, inside the tap target.
            .padding(2.5)
    }

    private var field: Color {
        if status.isPaused { return TrackerPalette.pause.opacity(isFaint ? 0.1 : 0.24) }
        return FSColor.onSky.opacity(isFaint ? 0.05 : 0.14)
    }

    private var line: Color {
        if isToday { return FSColor.onSky }
        if status.isPaused { return TrackerPalette.pause.opacity(isFaint ? 0.4 : 0.85) }
        return FSColor.onSky.opacity(isFaint ? 0.18 : 0.44)
    }
}
