import SwiftUI

/// What the hero on You says. Pure, so tests can check the words. It counts what was marked and
/// never what is missing.
enum YouHeroText {
    static func title(marked: Int, isPaused: Bool) -> String {
        if marked >= Prayer.allCases.count { return "All five prayers marked" }
        if marked == 1 { return "One prayer marked" }
        if marked > 1 { return "\(spelled(marked)) prayers marked" }
        return isPaused ? "Your tracker is paused" : "Your five prayers"
    }

    /// The reading place: "Reading: Al-Baqara, ayah 45". Without one, a calm line instead.
    static func place(for entry: ContinueEntry?, suraName: String?) -> String {
        guard let entry else { return "Your place in the Quran will show here." }
        let name = suraName ?? "Surah \(entry.sura)"
        let kind = entry.kind == .listening ? "Listening" : "Reading"
        if let ayah = entry.ayah {
            return "\(kind): \(name), ayah \(ayah)"
        }
        return "\(kind): \(name)"
    }

    static func action(for entry: ContinueEntry?) -> String {
        entry == nil ? "Open the Quran" : "Continue"
    }

    /// What VoiceOver says for the five arches.
    static func spoken(marked: Set<Prayer>, isPaused: Bool) -> String {
        let names = Prayer.allCases.filter { marked.contains($0) }.map(\.displayName)
        return names.isEmpty ? title(marked: 0, isPaused: isPaused) : "Marked today: " + names.joined(separator: ", ")
    }

    private static func spelled(_ count: Int) -> String {
        let words = ["None", "One", "Two", "Three", "Four", "Five"]
        return words.indices.contains(count) ? words[count] : "\(count)"
    }
}

/// The hero of the You screen: today's five prayers as five arches that light up, and the current
/// place in the Quran. The arches open the tracker, the button opens the reader at that place.
struct YouHero: View {
    static let zoomID = "you.tracker"

    let zoom: Namespace.ID

    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @ObservedObject private var places = ContinueStore.shared

    @State private var now = Date()
    @State private var marked: Set<Prayer> = []
    @State private var isPaused = false

    private let pauses = PauseStore()
    private let placeMode = ContinueCardMode()

    // Written out because the private properties above would make the memberwise init private.
    init(zoom: Namespace.ID) {
        self.zoom = zoom
    }

    var body: some View {
        let entry = placeMode.displayedEntry(stored: places.entry(now: now), now: now)
        FSHeroCard(
            art: .star,
            eyebrow: now.formatted(.dateTime.weekday(.wide).month(.wide).day()),
            title: YouHeroText.title(marked: marked.count, isPaused: isPaused),
            line: YouHeroText.place(for: entry, suraName: entry.flatMap { quran.sura($0.sura)?.transliteratedName }),
            action: FSHeroAction(YouHeroText.action(for: entry), symbol: "book", identifier: "youHeroPlace") {
                open(entry)
            }
        ) {
            NavigationLink {
                TrackerView()
                    .miniPlayer()
                    .fsZoomDestination(id: Self.zoomID, in: zoom)
            } label: {
                YouPrayerArches(marked: marked)
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
            .accessibilityLabel(Text(verbatim: YouHeroText.spoken(marked: marked, isPaused: isPaused)))
            .accessibilityHint(Text("Opens the prayer tracker"))
            .accessibilityIdentifier("youHeroPrayers")
        }
        .fsZoomSource(id: Self.zoomID, in: zoom, cornerRadius: FSRadius.large)
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in
            // The day may have changed while the app was away.
            if phase == .active {
                refresh()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)
        ) { _ in
            // Midnight, or another time zone, while this screen is showing.
            refresh()
        }
        .onBackupRestored(refresh)
    }

    private func refresh() {
        now = clock.now()
        // Made here each time: it keeps the time zone it was made in, and the phone may have moved.
        let store = PrayedStore()
        marked = store.prayers(on: now)
        let today = store.dayKey(for: now)
        isPaused = pauses.all().contains { $0.covers(today) }
    }

    private func open(_ entry: ContinueEntry?) {
        if let entry {
            navigator.open(QuranReaderTarget(sura: entry.sura, aya: entry.ayah))
        } else {
            navigator.show(AppRoute(tab: .quran))
        }
    }
}

/// Five pointed arches, one for each prayer: a marked one is lit and carries a tick, the others are
/// drawn in line. A picture only; the link around it says the words.
private struct YouPrayerArches: View {
    let marked: Set<Prayer>

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Five names side by side would be cut off, so they stand under one another.
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Prayer.allCases) { prayer in
                    HStack(spacing: 14) {
                        arch(prayer)
                            .frame(width: 34, height: 46)
                        name(prayer)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Prayer.allCases) { prayer in
                    VStack(spacing: 6) {
                        arch(prayer)
                            .frame(maxWidth: 46)
                            .frame(height: 60)
                        name(prayer)
                            .fsOneLine(minimumScale: 0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .contentShape(Rectangle())
        }
    }

    private func name(_ prayer: Prayer) -> some View {
        Text(verbatim: prayer.displayName)
            .font(.caption.weight(.medium))
            .foregroundStyle(marked.contains(prayer) ? FSColor.heroText : FSColor.heroSecondary)
    }

    private func arch(_ prayer: Prayer) -> some View {
        YouPrayerArch(isOn: marked.contains(prayer))
    }
}

private struct YouPrayerArch: View {
    let isOn: Bool

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        ZStack {
            FSArt.Arch()
                .fill(FSColor.heroMark)
                .opacity(isOn ? 1 : 0)
            FSArt.Arch()
                .stroke(FSColor.heroSecondary, lineWidth: 1.4)
                .opacity(isOn ? 0 : 1)
            FSArt.Tick()
                .trim(from: 0, to: motionEnabled && !isOn ? 0 : 1)
                .stroke(FSColor.onHeroMark, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .aspectRatio(1, contentMode: .fit)
                .padding(5)
                .opacity(isOn ? 1 : 0)
        }
        .animation(.easeOut(duration: motionEnabled ? 0.35 : 0.15), value: isOn)
    }
}
