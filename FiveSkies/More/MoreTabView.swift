import SwiftUI

/// Where the two coloured shelves of You start, in points from the top of the page's content.
struct YouShelves: Equatable {
    // Close to the real places at the usual text size, until they have been measured.
    var first: Double = 430
    var second: Double = 628
}

/// How far You is scrolled, for the background when the page comes back to the front. A plain object
/// and not state: it is only read at that moment, so scrolling draws nothing again.
private final class YouScroll {
    var offset: Double = 0
}

private let youContent = "youContent"

/// The You tab (the earlier More tab, same identifiers): a night sky with the month as a wall of
/// tiles, two coloured shelves with the tools as buttons, then settings, the sources and the tip row.
struct MoreTabView: View {
    @State private var history = TrackerHistory(days: [:], pauses: [], calculator: StreakCalculator())
    @State private var today = Date()
    @State private var monthsBack = 0
    @State private var editDay: TrackerEditDay?
    @State private var shelves = YouShelves()
    @State private var scroll = YouScroll()
    /// False while another screen lies over the page: the sky behind it then rests.
    @State private var isInFront = true
    /// Turns true on first appearance to play the entrance once.
    @State private var revealed = false
    @State private var showsTipJar = false
    @State private var showsGallery = false
    /// The launch argument opens the gallery once, not again on the way back from it.
    @State private var didOpenGallery = false

    @AppStorage(FirstNameStore.storageKey) private var storedName: String = ""
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.motionEnabled) private var motionEnabled
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @ObservedObject private var places = ContinueStore.shared

    private let placeMode = ContinueCardMode()

    init() {}

    var body: some View {
        ZStack {
            // Like `WorldTab`, but the sky stops drifting while a plain page covers it.
            WorldBackdrop()
                .ambientMotionPaused(!isInFront)
            NavigationStack {
                page
            }
            .arrivalRise()
        }
        .sheet(item: $editDay) { day in
            TrackerDayEditor(
                day: day,
                title: history.formatter(template: "EEEEdMMMM").string(from: day.date),
                store: PrayedStore(),
                onChange: { refresh(animated: true) }
            )
        }
        .sheet(isPresented: $showsTipJar) {
            TipJarView()
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                wall
                shelf(.prayer) { shelves.first = $0 }
                shelf(.tools) { shelves.second = $0 }
                rows
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .coordinateSpace(.named(youContent))
            // The page is a night sky at every hour, so its words are light in both skins.
            .environment(\.fsSkin, .mihrab)
            .environment(\.colorScheme, .dark)
        }
        .worldScroll(.you)
        .overlay { YouNightfall() }
        .onScrollGeometryChange(for: Double.self) { geometry in
            Double(geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, offset in
            scroll.offset = offset
        }
        .fsScreenTitle("You", ink: FSColor.onSky)
        // For the bar's own blur before iOS 26, once the page has scrolled under it.
        .toolbarColorScheme(.dark, for: .navigationBar)
        .worldPage(.you, value: shelves, scroll: { scroll.offset }) { stage in
            // The content starts under the bar, the background at the top of the screen.
            WorldShot.you(stage, shelves: (first: stage.topInset + shelves.first, second: stage.topInset + shelves.second))
        }
        .fsLightStatusBar()
        .miniPlayer()
        .onAppear {
            isInFront = true
            refresh(animated: false)
            revealed = true
            if FSGalleryLaunch.isRequested(), !didOpenGallery {
                didOpenGallery = true
                showsGallery = true
            }
        }
        .onDisappear {
            isInFront = false
        }
        .onChange(of: scenePhase) { _, phase in
            // The day may have changed while the app was away.
            if phase == .active {
                refresh(animated: false)
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)
        ) { _ in
            // Midnight, or another time zone, while this screen is showing.
            refresh(animated: true)
        }
        .onBackupRestored {
            refresh(animated: false)
        }
        .sensoryFeedback(.selection, trigger: monthsBack)
        .navigationDestination(isPresented: $showsGallery) {
            FSGallery()
        }
    }

    // MARK: - The wall

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            FSScreenTitle("You", line: greeting, identifier: "moreTitle")
            Text(verbatim: YouText.lead(isPaused: history.activePause(on: today) != nil))
                .font(.body)
                .foregroundStyle(FSColor.onSkySecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("youLead")
        }
        .padding(.bottom, 14)
    }

    /// "Good evening, Yusuf" when a name is stored on this iPhone, nothing otherwise.
    private var greeting: String? {
        GreetingText.make(firstName: storedName, now: clock.now(), timeZone: .current)
    }

    private var wall: some View {
        let starts = history.monthStarts(today: today)
        let last = max(0, starts.count - 1)
        let back = min(monthsBack, last)
        let start = starts.isEmpty ? history.monthStart(containing: today) : starts[last - back]
        return YouWall(
            history: history,
            today: today,
            month: history.month(startingAt: start),
            canGoBack: back < last,
            canGoForward: back > 0,
            revealed: revealed,
            turn: { step in turnMonth(by: step) },
            open: { date in
                editDay = TrackerEditDay(date: date, key: history.calculator.dayKey(for: date))
            }
        )
        .padding(.bottom, 26)
    }

    private func turnMonth(by step: Int) {
        let last = max(0, history.monthStarts(today: today).count - 1)
        let next = min(max(monthsBack + step, 0), last)
        guard next != monthsBack else { return }
        withAnimation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.82) : nil) {
            monthsBack = next
        }
    }

    private func refresh(animated: Bool) {
        // Made here each time: they keep the time zone they were made in, and the phone may have moved.
        let now = clock.now()
        let fresh = TrackerHistory.load(calculator: StreakCalculator())
        withAnimation(animated && motionEnabled ? .spring(response: 0.45, dampingFraction: 0.7) : nil) {
            today = now
            history = fresh
            monthsBack = min(monthsBack, max(0, fresh.monthStarts(today: now).count - 1))
        }
    }

    // MARK: - The shelves

    /// A group of tools on its own horizon. `moved` hears where the shelf starts in the content.
    private func shelf(_ group: MoreGroup, moved: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FSGroupTitle(group.title, identifier: "moreGroup-\(group.rawValue)")
            StoriesFlowLayout(spacing: 8) {
                ForEach(group.tiles) { tool in
                    link(to: tool) {
                        Text(verbatim: tool.shortTitle)
                    }
                    .buttonStyle(YouCapsuleStyle())
                }
            }
        }
        // The horizon is highest in the middle of the screen: the title stands clear of its sides.
        .padding(.top, 34)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Double.self) { proxy in
            Double(proxy.frame(in: .named(youContent)).minY)
        } action: { top in
            moved(top)
        }
    }

    private func link<Label: View>(to tool: MoreTool, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink {
            tool.destination
                .miniPlayer()
                .modifier(YouPlainPage())
        } label: {
            label()
        }
        .accessibilityLabel(Text(verbatim: tool.title))
        .accessibilityIdentifier("moreTile-\(tool.rawValue)")
    }

    // MARK: - The rows under the shelves

    private var rows: some View {
        let now = clock.now()
        let entry = placeMode.displayedEntry(stored: places.entry(now: now), now: now)
        return FSRowGroup {
            if let entry {
                Button {
                    navigator.open(QuranReaderTarget(sura: entry.sura, aya: entry.ayah))
                } label: {
                    FSRow(
                        YouText.place(for: entry, suraName: quran.sura(entry.sura)?.transliteratedName),
                        symbol: "book"
                    )
                }
                .accessibilityHint(Text("Opens the Quran at this place"))
                .accessibilityIdentifier("youPlace")
            }
            ForEach(MoreGroup.app.tiles) { tool in
                link(to: tool) {
                    FSRow(tool.title, symbol: tool.symbol)
                }
            }
            Button {
                showsTipJar = true
            } label: {
                FSRow("Support this app", symbol: "heart", line: "Free forever. No ads. Tips keep it running.")
            }
            .accessibilityIdentifier("supportRow")
            // The owner's builds only (Xcode and TestFlight); App Store builds never show it.
            if OwnerMode.isOn {
                Button {
                    showsGallery = true
                } label: {
                    FSRow("Components", symbol: "square.on.circle", line: "Every shared piece on one screen. For the owner.")
                }
                .accessibilityIdentifier("moreGallery")
            }
        }
        .buttonStyle(FSRowButtonStyle())
        .environment(\.fsIsOnSky, true)
        .padding(.horizontal, -FSRow.sideInset)
    }
}

/// Gives a screen opened from You the page of the hour again, whatever it takes over from the night
/// sky it was opened on. It reads the choice itself, so a change made on the Themes screen shows there.
private struct YouPlainPage: ViewModifier {
    @AppStorage(FSAppearance.storageKey) private var appearance: FSAppearance = FSAppearance.defaultAppearance
    @Environment(WorldCamera.self) private var camera

    // Written out because the private properties above would make the memberwise init private.
    init() {}

    func body(content: Content) -> some View {
        let skin = FSSkin.effective(appearance: appearance, phase: camera.phase, arguments: LaunchOptions.processArguments)
        content
            .environment(\.fsIsOnSky, false)
            .environment(\.fsSkin, skin)
            .environment(\.colorScheme, skin.isDark ? ColorScheme.dark : ColorScheme.light)
    }
}

/// A tool on a shelf: a dark capsule with its name. A long name at a large text size takes two lines.
private struct YouCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressScaleLabel(
            label: configuration.label
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.onSky)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(FSColor.onSkyFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(Rectangle()),
            isPressed: configuration.isPressed,
            pressedScale: 0.95
        )
    }
}

/// The groups on the You screen: two shelves, then the plain rows.
enum MoreGroup: String, CaseIterable, Identifiable {
    case prayer
    case tools
    case app

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: return "Prayer"
        case .tools: return "Around you"
        case .app: return "App"
        }
    }

    /// The tools in this group, in display order.
    var tiles: [MoreTool] {
        switch self {
        case .prayer: return [.tracker, .goals, .timetable, .tasbih, .ramadan, .hijriCalendar]
        case .tools: return [.mosques, .halal, .zakat, .give, .glossary]
        case .app: return [.preferences, .themes, .sources]
        }
    }

    /// Every tool in the order it is shown on screen.
    static var orderedTools: [MoreTool] {
        allCases.flatMap { $0.tiles }
    }

    /// The group a tool belongs to. Every tool is in exactly one (checked by DeclutterTests).
    static func group(of tool: MoreTool) -> MoreGroup {
        allCases.first { $0.tiles.contains(tool) } ?? .app
    }
}

/// Every tool on the You screen. Hadith, duas and stories open from Learn, so they have no row here.
enum MoreTool: String, CaseIterable, Identifiable {
    case tracker
    case goals
    case timetable
    case hijriCalendar
    case ramadan
    case tasbih
    case zakat
    case mosques
    case halal
    case themes
    case give
    case preferences
    case glossary
    case sources

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tracker: return "Prayer tracker"
        case .goals: return "Goals"
        case .timetable: return "Timetable"
        case .preferences: return "Settings"
        case .tasbih: return "Tasbih"
        case .zakat: return "Zakat"
        case .hijriCalendar: return "Hijri calendar"
        case .ramadan: return "Ramadan"
        case .mosques: return "Mosques nearby"
        case .halal: return "Halal food"
        case .themes: return "Themes"
        case .give: return "Give"
        case .glossary: return "Words used in the app"
        case .sources: return "About and sources"
        }
    }

    /// The name on a shelf, where the shelf already says part of it.
    var shortTitle: String {
        switch self {
        case .tracker: return "Tracker"
        case .hijriCalendar: return "Calendar"
        case .mosques: return "Mosques"
        default: return title
        }
    }

    var symbol: String {
        switch self {
        case .tracker: return "checkmark.circle"
        case .goals: return "flag.checkered"
        case .timetable: return "tablecells"
        case .preferences: return "gearshape.2"
        case .tasbih: return "hand.tap"
        case .zakat: return "banknote"
        case .hijriCalendar: return "calendar"
        case .ramadan: return "moon.stars"
        case .mosques: return "mappin.and.ellipse"
        case .halal: return "fork.knife"
        case .themes: return "paintpalette"
        case .give: return "hands.sparkles"
        case .glossary: return "character.book.closed"
        case .sources: return "info.circle"
        }
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .tracker: TrackerView()
        case .goals: GoalsView()
        case .timetable: TimetableView()
        case .preferences: SettingsHomeView()
        case .tasbih: TasbihView()
        case .zakat: ZakatView()
        case .hijriCalendar: HijriCalendarView()
        case .ramadan: RamadanView()
        case .mosques: MosquesView()
        case .halal: HalalFoodView()
        case .themes: ThemesView()
        case .give: GiveView()
        case .glossary: GlossaryView()
        case .sources: SourcesView()
        }
    }
}

/// The page darkens behind the tab bar and the playing bar, so what stands on their glass has a quiet
/// ground. It is measured from the bars, so the last line of the page stays clear of it on every phone.
private struct YouNightfall: View {
    var body: some View {
        let night = Color(hex: WorldSky.nightGround.bottom)
        GeometryReader { proxy in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                LinearGradient(
                    stops: [
                        Gradient.Stop(color: night.opacity(0), location: 0),
                        Gradient.Stop(color: night.opacity(0.9), location: 0.45),
                        Gradient.Stop(color: night, location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: proxy.safeAreaInsets.bottom + 47)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
