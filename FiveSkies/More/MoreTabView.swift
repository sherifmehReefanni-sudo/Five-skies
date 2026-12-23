import SwiftUI

/// The You tab (the earlier More tab, same screen and identifiers): every tool in the app in three
/// short groups, with the tip row under App. Drawn on the skin ground.
struct MoreTabView: View {
    @State private var showsTipJar = false
    /// Turns true on first appearance to play the tile entrance once.
    @State private var revealed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    /// Three tiles a row, or two when three would leave one tile alone on the last row.
    /// One a row at the accessibility text sizes, so no title is cut off.
    private func columns(for group: MoreGroup) -> [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : group.columnCount
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ShellScreenTitle(text: "You", identifier: "moreTitle")
                        .padding(.horizontal, 4)

                    ForEach(MoreGroup.allCases) { group in
                        section(for: group)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .miniPlayer()
            .onAppear {
                revealed = true
            }
            .navigationTitle("You")
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showsTipJar) {
                TipJarView()
            }
        }
    }

    private func section(for group: MoreGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(group.title)
                .fsSectionHeader()
                .padding(.horizontal, 4)
                .accessibilityIdentifier("moreGroup-\(group.rawValue)")

            LazyVGrid(columns: columns(for: group), spacing: 10) {
                ForEach(group.tiles) { tool in
                    tile(for: tool)
                        .riseIn(
                            revealed: revealed,
                            delay: 0.035 * Double(MoreGroup.position(of: tool)),
                            distance: 12,
                            duration: 0.4
                        )
                }
            }

            if group.showsSupportRow {
                supportRow
            }
        }
    }

    private func tile(for tool: MoreTool) -> some View {
        NavigationLink {
            tool.destination
                .miniPlayer()
        } label: {
            MoreTile(tool: tool)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tool.title))
        .accessibilityIdentifier("moreTile-\(tool.rawValue)")
    }

    /// The row's button carries `supportRow`; the earlier `moreSupport` identifier stays on a
    /// container around it.
    private var supportRow: some View {
        VStack(spacing: 0) {
            supportButton
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moreSupport")
    }

    private var supportButton: some View {
        Button {
            showsTipJar = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Support this app")
                        .font(.headline.weight(.heavy))
                    Text("Free forever. No ads. Tips keep it running.")
                        .font(.caption.weight(.semibold))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.body.weight(.bold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(FSColor.onAccent)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                    .fill(FSColor.accent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                    .strokeBorder(FSColor.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("supportRow")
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

    /// The tiles in this group, in display order.
    var tiles: [MoreTool] {
        switch self {
        case .prayer: return [.tracker, .goals, .timetable, .hijriCalendar, .ramadan, .tasbih]
        case .tools: return [.zakat, .mosques, .halal, .themes, .give]
        case .app: return [.preferences, .glossary, .sources]
        }
    }

    /// How many tiles go on a row in this group.
    var columnCount: Int {
        MoreGroup.columnCount(forTileCount: tiles.count)
    }

    /// Three a row. When that would leave a single tile on the last row and the tiles pair up
    /// evenly (four tiles, for example), two a row instead.
    static func columnCount(forTileCount count: Int) -> Int {
        if count % 3 == 1 && count % 2 == 0 {
            return 2
        }
        return 3
    }

    /// The tip row sits under the App tiles.
    var showsSupportRow: Bool {
        self == .app
    }

    /// Every tile in the order it is shown on screen.
    static var orderedTools: [MoreTool] {
        allCases.flatMap { $0.tiles }
    }

    /// The group a tile belongs to. Every tile is in exactly one (checked by DeclutterTests).
    static func group(of tool: MoreTool) -> MoreGroup {
        allCases.first { $0.tiles.contains(tool) } ?? .app
    }

    /// Where a tile comes on screen, counted from 0, for the entrance delay.
    static func position(of tool: MoreTool) -> Int {
        orderedTools.firstIndex(of: tool) ?? 0
    }
}

/// Every tile on the You screen. Hadith, duas and stories open from Learn, so they have no tile.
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

private struct MoreTile: View {
    let tool: MoreTool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: tool.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(FSColor.accent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(FSColor.emphasisFill))
                .accessibilityHidden(true)
            Text(tool.title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.text)
                .multilineTextAlignment(.center)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 84)
        .fsCard(padding: 0, cornerRadius: MoreMetrics.cardRadius)
        .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
    }
}
