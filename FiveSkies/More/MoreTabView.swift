import SwiftUI

/// The More tab: every tool in the app in three short groups, with the tip row under App.
struct MoreTabView: View {
    @State private var showsTipJar = false
    /// Turns true on first appearance to play the tile entrance once.
    @State private var revealed = false

    init() {}

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    MoreScreenTitle(text: "Everything", identifier: "moreTitle")
                        .padding(.horizontal, 4)

                    ForEach(MoreGroup.allCases) { group in
                        section(for: group)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .moreSkyBackground(.more)
            .onAppear {
                revealed = true
            }
            .navigationTitle("Everything")
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showsTipJar) {
                TipJarView()
            }
        }
    }

    private func section(for group: MoreGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MoreCaption(text: group.title)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("moreGroup-\(group.rawValue)")

            LazyVGrid(columns: columns, spacing: 10) {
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
            .foregroundStyle(MorePalette.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                    .fill(MorePalette.goldGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 1)
            )
            .shadow(color: MorePalette.gold.opacity(0.35), radius: 18, y: 14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("supportRow")
    }
}

/// The three groups on the More screen, in display order.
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
        case .tools: return [.zakat, .mosques, .halal, .themes]
        case .app: return [.preferences, .glossary, .sources]
        }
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

/// Every tile on the More screen. Hadith, duas and stories open from Learn, so they have no tile.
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
    case preferences
    case glossary
    case sources

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tracker: return "Prayer tracker"
        case .goals: return "Goals"
        case .timetable: return "Timetable"
        case .preferences: return "Settings and backup"
        case .tasbih: return "Tasbih"
        case .zakat: return "Zakat"
        case .hijriCalendar: return "Hijri calendar"
        case .ramadan: return "Ramadan"
        case .mosques: return "Mosques nearby"
        case .halal: return "Halal food"
        case .themes: return "Themes"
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
        case .glossary: return "character.book.closed"
        case .sources: return "info.circle"
        }
    }

    /// One quiet tint per group, from the shared palette.
    var tint: Color {
        switch MoreGroup.group(of: self) {
        case .prayer: return MorePalette.gold.opacity(0.4)
        case .tools: return MorePalette.mint.opacity(0.3)
        case .app: return Color.white.opacity(0.22)
        }
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .tracker: TrackerView()
        case .goals: GoalsView()
        case .timetable: TimetableView()
        case .preferences: AppPreferencesView()
        case .tasbih: TasbihView()
        case .zakat: ZakatView()
        case .hijriCalendar: HijriCalendarView()
        case .ramadan: RamadanView()
        case .mosques: MosquesView()
        case .halal: HalalFoodView()
        case .themes: ThemesView()
        case .glossary: GlossaryView()
        case .sources: SourcesView()
        }
    }
}

private struct MoreTile: View {
    let tool: MoreTool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: tool.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tool.tint))
                .accessibilityHidden(true)
            Text(tool.title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 84)
        .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
        .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
    }
}
