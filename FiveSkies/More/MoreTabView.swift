import SwiftUI

/// The You tab (the earlier More tab, same identifiers): one hero with today's prayers and the
/// reading place, then every tool in the app as quiet rows in three short groups, and the tip row.
struct MoreTabView: View {
    @State private var showsTipJar = false
    @State private var showsGallery = false
    /// The launch argument opens the gallery once, not again on the way back from it.
    @State private var didOpenGallery = false
    /// Turns true on first appearance to play the entrance once.
    @State private var revealed = false
    @AppStorage(FirstNameStore.storageKey) private var storedName: String = ""
    @Environment(\.appClock) private var clock
    @Namespace private var zoom

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 16) {
                        FSScreenTitle("You", line: greeting, identifier: "moreTitle")
                            .padding(.horizontal, 4)
                        YouHero(zoom: zoom)
                    }
                    ForEach(MoreGroup.allCases) { group in
                        section(for: group)
                    }
                    if OwnerMode.isOn {
                        galleryRow
                    }
                }
                .buttonStyle(FSRowButtonStyle())
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .riseIn(revealed: revealed, delay: 0, distance: 12, duration: 0.4)
            }
            .fsGround()
            .fsScreenTitle("You")
            .miniPlayer()
            .onAppear {
                revealed = true
                if FSGalleryLaunch.isRequested(), !didOpenGallery {
                    didOpenGallery = true
                    showsGallery = true
                }
            }
            .navigationDestination(isPresented: $showsGallery) {
                FSGallery()
            }
            .sheet(isPresented: $showsTipJar) {
                TipJarView()
            }
        }
    }

    /// "Good evening, Yusuf" when a name is stored on this iPhone, nothing otherwise.
    private var greeting: String? {
        GreetingText.make(firstName: storedName, now: clock.now(), timeZone: .current)
    }

    private func section(for group: MoreGroup) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            rows(for: group)
            if group.showsSupportRow {
                supportRow
            }
        }
    }

    private func rows(for group: MoreGroup) -> some View {
        FSRowGroup(group.title, identifier: "moreGroup-\(group.rawValue)") {
            ForEach(group.tiles) { tool in
                NavigationLink {
                    tool.destination
                        .miniPlayer()
                } label: {
                    FSRow(tool.title, symbol: tool.symbol)
                }
                .accessibilityLabel(Text(tool.title))
                .accessibilityIdentifier("moreTile-\(tool.rawValue)")
            }
        }
    }

    /// Calm on purpose: a row like the others, last on the screen. The button carries `supportRow`;
    /// the earlier `moreSupport` identifier stays on a container around it.
    private var supportRow: some View {
        FSRowGroup {
            Button {
                showsTipJar = true
            } label: {
                FSRow("Support this app", symbol: "heart", line: "Free forever. No ads. Tips keep it running.")
            }
            .accessibilityIdentifier("supportRow")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moreSupport")
    }

    /// The owner's builds only (Xcode and TestFlight); App Store builds never show it.
    private var galleryRow: some View {
        FSRowGroup {
            Button {
                showsGallery = true
            } label: {
                FSRow("Components", symbol: "square.on.circle", line: "Every shared piece on one screen. For the owner.")
            }
            .accessibilityIdentifier("moreGallery")
        }
    }
}

/// The three groups on the You screen, in display order.
enum MoreGroup: String, CaseIterable, Identifiable {
    case prayer
    case tools
    case app

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: return "Prayer"
        case .tools: return "Tools"
        case .app: return "App"
        }
    }

    /// The tools in this group, in display order.
    var tiles: [MoreTool] {
        switch self {
        case .prayer: return [.tracker, .goals, .timetable, .hijriCalendar, .ramadan, .tasbih]
        case .tools: return [.zakat, .mosques, .halal, .themes, .give]
        case .app: return [.preferences, .glossary, .sources]
        }
    }

    /// The tip row sits under the App rows.
    var showsSupportRow: Bool {
        self == .app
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
