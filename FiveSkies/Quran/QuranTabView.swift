import SwiftUI

/// Where the reader should open: a sura, and optionally an ayah to scroll to.
struct QuranReaderTarget: Hashable {
    let sura: Int
    let aya: Int?
}

enum QuranListMode: String, CaseIterable, Identifiable {
    case surahs
    case juz
    case bookmarks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .surahs: return "Surahs"
        case .juz: return "Juz"
        case .bookmarks: return "Bookmarks"
        }
    }
}

/// The Quran tab, reader and player in one place, on the living sky: the sun holds the surah you are
/// reading, "Keep reading" stands on the horizon, and on the ground are the chosen reciter and the
/// sura, juz and bookmark lists, with a play button on each sura and a play bar at the bottom here
/// and in the reader. Reading silently works with nothing playing.
struct QuranTabView: View {
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @EnvironmentObject private var translations: TranslationStore
    @StateObject private var bookmarks = QuranBookmarksStore()
    @StateObject private var lastRead = QuranLastReadStore()
    @StateObject private var listen: QuranListenModel
    @ObservedObject private var plans: ReadingPlanStore

    @Environment(WorldCamera.self) private var camera
    @Environment(\.motionEnabled) private var motion
    /// The surah name that travels into the reader's sun.
    @State private var flights = SurahNameFlights()
    @State private var scrollPlace = QuranScrollPlace()
    /// Whether the sky is behind the bar, here and in the reader.
    @State private var listBarIsOverSky = true
    @State private var readerBarIsOverSky = false
    @State private var listIsInFront = false
    /// The list goes while a reader comes in, so the two clear pages never show through each other.
    @State private var isLeaving = false

    @State private var path: [QuranReaderTarget] = []
    @State private var mode: QuranListMode = .surahs
    @State private var query = ""
    @State private var showsReciters = false
    @State private var showsPlayer = false
    @State private var showsGoTo = false
    @State private var goToTarget: QuranReaderTarget?
    /// Folded once per downloaded translation, so typing does not refold every verse (E2.3).
    @State private var meaningIndex: TranslationSearchIndex?
    /// The copy `meaningIndex` was built from.
    @State private var indexedSummary: TranslationSummary?
    /// The last finished meaning search. Kept on screen until the next one is ready.
    @State private var meaningResult: MeaningSearchResult?

    init() {
        _listen = StateObject(wrappedValue: QuranListenModel(catalog: ListenCatalogFactory.live()))
        _plans = ObservedObject(wrappedValue: ReadingPlanStore.shared)
    }

    init(catalog: any ListenCatalog, defaults: UserDefaults = .standard) {
        _listen = StateObject(wrappedValue: QuranListenModel(catalog: catalog, defaults: defaults))
        _plans = ObservedObject(wrappedValue: ReadingPlanStore.shared)
    }

    var body: some View {
        // The reader's own ground covers the sky once the sun has scrolled away.
        WorldTab(skyRests: !path.isEmpty && !readerBarIsOverSky) {
            NavigationStack(path: $path) {
                root
                    .navigationDestination(for: QuranReaderTarget.self) { target in
                        reader(target)
                    }
            }
            // The back button takes its colour from here before iOS 26; from then on the glass picks its own.
            .tint(QuranSkyInk.bar(isOverSky: path.isEmpty ? listBarIsOverSky : readerBarIsOverSky, sky: camera.sky))
        }
        .overlay { SurahNameFlightLayer() }
        .environment(flights)
        .environmentObject(bookmarks)
        .environmentObject(lastRead)
        .onChange(of: navigator.pending, initial: true) { _, target in
            // Continue card, the now playing bar and Go to land here: show that ayah.
            guard let target else { return }
            flights.end()
            path = [target]
            navigator.pending = nil
        }
        .onChange(of: path.isEmpty) { _, isEmpty in
            if isEmpty {
                withAnimation(motion ? .easeOut(duration: 0.25) : nil) { isLeaving = false }
            } else if listIsInFront {
                withAnimation(motion ? .easeOut(duration: 0.2) : nil) { isLeaving = true }
            }
        }
        .onReceive(MiniPlayerDesk.shared.playerRequested) { _ in
            showsPlayer = true
        }
        .modifier(QuranListenHost(model: listen, showsReciters: $showsReciters, showsPlayer: $showsPlayer))
    }

    /// The surah list with its bar.
    private var root: some View {
        let barInk = QuranSkyInk.bar(isOverSky: listBarIsOverSky, sky: camera.sky)
        return content
            .opacity(isLeaving ? 0 : 1)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                QuranPlayBar(model: listen, readerSura: nil, readerSuraName: nil)
            }
            .worldPage(.quran, value: showsSun, scroll: { scrollPlace.offset }) { stage in
                QuranSkyLayout.listShot(stage, showsSun: showsSun)
            }
            .modifier(QuranSkyBar(isOverSky: listBarIsOverSky))
            .onAppear { listIsInFront = true }
            .onDisappear {
                listIsInFront = false
                // Out of sight now: ready for the way back.
                isLeaving = false
            }
            .navigationTitle("Quran")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .modifier(QuranTitleItem(ink: barInk))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if case .loaded = quran.state {
                        goToButton
                    }
                }
                .skyBarItem(isOverSky: listBarIsOverSky)
            }
            .sheet(isPresented: $showsGoTo, onDismiss: {
                if let target = goToTarget {
                    goToTarget = nil
                    path.append(target)
                }
            }) {
                if case .loaded(let data) = quran.state {
                    QuranGoToSheet(data: data) { target in
                        goToTarget = target
                        showsGoTo = false
                    }
                    .presentationDetents([.large])
                    .tint(FSColor.accent)
                }
            }
    }

    private var goToButton: some View {
        Button {
            showsGoTo = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.right.circle")
                Text("Go to")
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, listBarIsOverSky ? 14 : 0)
            .modifier(SkyBarLabel(isOverSky: listBarIsOverSky, sky: camera.sky))
        }
        .accessibilityHint("Jump to a surah, an ayah such as 2:255, a page or a juz")
        .accessibilityIdentifier("quranGoTo")
    }

    private func reader(_ target: QuranReaderTarget) -> some View {
        // Passed as a plain reference, so the reader does not redraw when the model changes.
        SurahReaderView(
            suraNumber: target.sura,
            initialAyah: target.aya,
            listen: listen,
            barIsOverSky: $readerBarIsOverSky
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
            QuranPlayBar(
                model: listen,
                readerSura: target.sura,
                readerSuraName: quran.sura(target.sura)?.transliteratedName
            )
        }
        .miniPlayerReader(sura: target.sura)
        .tint(FSColor.accent)
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The sun stands over the list, not over search results or a loading page.
    private var showsSun: Bool {
        if case .loaded = quran.state { return !isSearching }
        return false
    }

    /// Opens a surah at its top. Its Arabic name flies along.
    private func openSurah(_ sura: Sura, ayah: Int?, from source: SurahNameFlights.Source) {
        flights.takeOff(sura, ayah: ayah, from: source, motion: motion)
        path.append(QuranReaderTarget(sura: sura.number, aya: ayah))
    }

    @ViewBuilder
    private var content: some View {
        switch quran.state {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                    .tint(FSColor.accent)
                Text("Loading the Quran")
                    .font(.headline)
                    .foregroundStyle(FSColor.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quranLoading")
        case .failed(let message):
            VStack(spacing: 8) {
                Text("The Quran could not be opened")
                    .fsDisplayFont(size: 24, relativeTo: .title3)
                Text(verbatim: message)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
            }
            .foregroundStyle(FSColor.text)
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("quranFailed")
        case .loaded(let data):
            list(data)
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search surahs or meaning"
                )
                .tint(FSColor.accent)
                .task(id: translations.loaded?.summary) {
                    // This also runs when the list comes back from the reader: nothing to redo then.
                    let loaded = translations.loaded
                    guard meaningIndex == nil || indexedSummary != loaded?.summary else { return }
                    meaningIndex = nil
                    meaningResult = nil
                    guard let loaded else { return }
                    let built = await TranslationSearchIndex.building(loaded.verses)
                    guard !Task.isCancelled else { return }
                    indexedSummary = loaded.summary
                    meaningIndex = built
                }
                // A new letter cancels the search before it, so only the last one finishes.
                .task(id: MeaningSearchRequest(query: query, indexID: meaningIndex?.id)) {
                    await searchMeaning()
                }
        }
    }

    private func list(_ data: QuranData) -> some View {
        let searching = isSearching
        return List {
            if !searching, let sura = data.sura(lastRead.position?.sura ?? 1) {
                hero(sura: sura, data: data)
            }

            if !searching {
                QuranReciterRow(model: listen) {
                    showsReciters = true
                }
                .quranGroundRow()
            }

            if !searching {
                QuranListModeTabs(mode: $mode)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("List")
                    .accessibilityIdentifier("quranListMode")
                    .quranGroundRow()
            }

            if searching {
                let suras = QuranSearch.filter(data.suras, query: query)
                let phase = MeaningSearchPhase.current(
                    query: query,
                    hasTranslation: translations.loaded != nil,
                    result: meaningResult
                )
                if !suras.isEmpty || phase.showsNoSurahsLine {
                    suraRows(suras)
                }
                if phase != .off, let loaded = translations.loaded {
                    TranslationSearchSection(
                        phase: phase,
                        translationName: loaded.summary.name,
                        suraName: { data.sura($0)?.transliteratedName },
                        onOpen: { path.append($0) }
                    )
                } else if translations.loaded == nil {
                    TranslationSearchPrompt()
                }
            } else if mode == .surahs {
                suraRows(QuranSearch.filter(data.suras, query: query))
            } else if mode == .juz {
                juzRows(data)
            } else {
                bookmarkRows(data)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .worldScroll(.quran)
        .onScrollGeometryChange(for: Double.self) { geometry in
            Double(geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, offset in
            scrollPlace.offset = offset
            // Written only when it changes, so the page is not worked out again while it scrolls.
            let isOver = QuranSkyBarRule.isOverSky(
                offset: offset,
                groundTop: isSearching ? 0 : Double(QuranSkyLayout.groundTop),
                titleDepth: 60,
                barIsClear: QuranSkyBarRule.barIsClear
            )
            if isOver != listBarIsOverSky { listBarIsOverSky = isOver }
        }
        .foregroundStyle(FSColor.text)
    }

    /// Waits for a pause in typing, then searches off the main thread.
    /// Cancelled as soon as the query changes, so an old answer never replaces a newer one.
    @MainActor
    private func searchMeaning() async {
        let asked = query
        guard TranslationSearch.queryWords(asked) != nil else {
            meaningResult = nil
            return
        }
        guard let index = meaningIndex, meaningResult?.answers(query: asked, indexID: index.id) != true else { return }
        do {
            try await Task.sleep(for: MeaningSearchRequest.typingPause)
            let hits = try await index.hits(for: asked)
            // Another translation may have come in while this ran: its wording is not in these hits.
            guard meaningIndex?.id == index.id else { return }
            meaningResult = MeaningSearchResult(query: asked, indexID: index.id, hits: hits)
        } catch {
            // Cancelled: a newer query is already on its way.
        }
    }

    // MARK: - The sun

    private func hero(sura: Sura, data: QuranData) -> some View {
        let position = lastRead.position?.sura == sura.number ? lastRead.position : nil
        return QuranSunHero(
            sura: sura,
            position: position,
            progress: JuzRingProgress.make(
                nextPlanPage: plans.plan?.nextPage,
                placeJuz: position.flatMap { data.juz(for: $0) }
            ),
            isLeaving: isLeaving,
            onNamePlace: { flights.note(.sun, at: $0) },
            onOpen: { openSurah(sura, ayah: position?.aya, from: .sun) }
        )
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
    }

    // MARK: - Surahs

    @ViewBuilder
    private func suraRows(_ suras: [Sura]) -> some View {
        if suras.isEmpty {
            Text("No surahs match your search.")
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
                .quranListRow()
        }
        let offersPlayback = listen.offersPlayback
        ForEach(suras) { sura in
            Button {
                openSurah(sura, ayah: nil, from: .row(sura.number))
            } label: {
                SuraRowLabel(sura: sura, reservesPlayButton: offersPlayback) { place in
                    flights.note(.row(sura.number), at: place)
                }
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: Self.suraAccessibilityLabel(sura)))
            .accessibilityHint("Opens the reader")
            .accessibilityIdentifier("suraRow-\(sura.number)")
            .overlay(alignment: .trailing) {
                if offersPlayback {
                    QuranSurahPlayButton(model: listen, sura: sura)
                }
            }
            .quranContentsRow()
        }
    }

    static func suraAccessibilityLabel(_ sura: Sura) -> String {
        "\(sura.number), \(sura.transliteratedName), \(sura.englishName), \(sura.ayahCount) ayahs"
    }

    // MARK: - Juz

    @ViewBuilder
    private func juzRows(_ data: QuranData) -> some View {
        ForEach(Array(data.juzStarts.enumerated()), id: \.offset) { offset, ref in
            let juz = offset + 1
            let suraName = data.sura(ref.sura)?.transliteratedName ?? "Surah \(ref.sura)"
            Button {
                path.append(QuranReaderTarget(sura: ref.sura, aya: ref.aya))
            } label: {
                PlainListCard(
                    title: "Juz \(juz)",
                    detail: "Starts at \(suraName), ayah \(ref.aya)",
                    symbol: nil,
                    number: juz
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: "Juz \(juz), starts at \(suraName), ayah \(ref.aya)"))
            .accessibilityIdentifier("juzRow-\(juz)")
            .quranContentsRow()
        }
    }

    // MARK: - Bookmarks

    @ViewBuilder
    private func bookmarkRows(_ data: QuranData) -> some View {
        if bookmarks.bookmarks.isEmpty {
            Text("No bookmarks yet. Tap an ayah in the reader to save it here.")
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
                .quranListRow()
        }
        ForEach(bookmarks.bookmarks, id: \.self) { ref in
            let suraName = data.sura(ref.sura)?.transliteratedName ?? "Surah \(ref.sura)"
            Button {
                path.append(QuranReaderTarget(sura: ref.sura, aya: ref.aya))
            } label: {
                PlainListCard(
                    title: suraName,
                    detail: "Ayah \(ref.aya)",
                    symbol: "bookmark.fill",
                    number: nil
                )
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: "\(suraName), ayah \(ref.aya)"))
            .accessibilityIdentifier("bookmarkRow-\(ref.sura)-\(ref.aya)")
            .quranContentsRow()
        }
        .onDelete { offsets in
            bookmarks.remove(atOffsets: offsets)
        }
    }
}

/// One sura in the list: its name and a quiet line, the Arabic name on the right.
/// Leaves room on the right for the play button drawn over the row.
private struct SuraRowLabel: View {
    let sura: Sura
    let reservesPlayButton: Bool
    /// Where the Arabic name is on the screen, so it can travel into the reader.
    let onNamePlace: (CGRect) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    init(sura: Sura, reservesPlayButton: Bool, onNamePlace: @escaping (CGRect) -> Void) {
        self.sura = sura
        self.reservesPlayButton = reservesPlayButton
        self.onNamePlace = onNamePlace
    }

    var body: some View {
        HStack(spacing: 12) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    names
                    arabicName
                }
                Spacer(minLength: 0)
            } else {
                names
                Spacer(minLength: 8)
                arabicName
            }
            if reservesPlayButton {
                Color.clear
                    .frame(width: QuranSurahPlayButton.size, height: QuranSurahPlayButton.size)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: sura.transliteratedName)
                .fsDisplayFont(size: 21, relativeTo: .headline)
                .foregroundStyle(FSColor.text)
            Text(verbatim: "\(sura.number) · \(sura.englishName) · \(sura.ayahCount) ayahs")
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
        }
        .multilineTextAlignment(.leading)
    }

    private var arabicName: some View {
        Text(verbatim: sura.arabicName)
            .font(QuranPalette.arabicFont(size: 28))
            .foregroundStyle(FSColor.accentSmallText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .quranSpeechLanguage("ar")
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { place in
                onNamePlace(place)
            }
    }
}

/// A plain line with a title and a detail, for the juz and bookmark lists.
/// A juz shows its number in the same marker as the surahs; a bookmark shows its symbol.
private struct PlainListCard: View {
    let title: String
    let detail: String
    let symbol: String?
    let number: Int?

    var body: some View {
        HStack(spacing: 12) {
            if let number {
                QuranContentsNumber(number: number)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .fsDisplayFont(size: 21, relativeTo: .headline)
                    .foregroundStyle(FSColor.text)
                Text(verbatim: detail)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A number inside the reader's star. The number stays small so it fits.
private struct QuranContentsNumber: View {
    let number: Int

    var body: some View {
        Text(verbatim: String(number))
            .font(.caption2.weight(.heavy))
            .foregroundStyle(FSColor.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(width: 21)
            .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
            .background(ReaderMarkerOrnament())
            .accessibilityHidden(true)
    }
}

/// Surahs, Juz and Bookmarks as three quiet words with a short accent line under the chosen one.
private struct QuranListModeTabs: View {
    @Binding var mode: QuranListMode

    var body: some View {
        HStack(spacing: 0) {
            ForEach(QuranListMode.allCases) { item in
                let isSelected = item == mode
                Button {
                    mode = item
                } label: {
                    VStack(spacing: 6) {
                        Text(item.title)
                            .font(.subheadline.weight(isSelected ? .bold : .regular))
                            .foregroundStyle(isSelected ? FSColor.text : FSColor.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Capsule()
                            .fill(isSelected ? FSColor.accent : Color.clear)
                            .frame(width: 28, height: 2)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("quranListMode-\(item.rawValue)")
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FSColor.hairline)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}

private extension View {
    /// The reciter and the three lists, in line with the rows below them.
    func quranGroundRow() -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 2, leading: 24, bottom: 2, trailing: 20))
    }

    /// A line on the contents page: clear background, no system separator, and one hairline
    /// in the skin's colour under the row.
    func quranContentsRow() -> some View {
        self
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(FSColor.hairline)
                    .frame(height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 20))
    }
}
