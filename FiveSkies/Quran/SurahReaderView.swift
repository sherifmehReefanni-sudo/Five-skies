import SwiftUI
import UIKit

/// Reads one sura verse by verse, in the Amiri Quran typeface, exactly as stored.
struct SurahReaderView: View {
    static let textSizeKey = "quranArabicTextSize"
    static let textSizeRange: ClosedRange<Double> = 22...44
    static let defaultTextSize: Double = 30

    let suraNumber: Int
    let initialAyah: Int?
    /// The Quran tab's listening model, for "Play from this ayah". A plain reference, not observed,
    /// so the reader does not redraw when it changes. Nil hides the play option.
    var listen: QuranListenModel? = nil
    /// Tells the tab whether the back button stands on the sky.
    var barIsOverSky: Binding<Bool> = .constant(false)

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var bookmarks: QuranBookmarksStore
    @EnvironmentObject private var lastRead: QuranLastReadStore
    @EnvironmentObject private var translations: TranslationStore
    @EnvironmentObject private var navigator: QuranNavigator

    @AppStorage(SurahReaderView.textSizeKey) private var textSize: Double = SurahReaderView.defaultTextSize
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation
    @AppStorage(ReadingPreferences.backgroundKey) private var background: QuranBackground = ReadingPreferences.defaultBackground

    @Environment(WorldCamera.self) private var camera
    /// Changes only when the page passes one of two marks, not while it scrolls.
    @State private var bar = ReaderBarState(isOverSky: true, showsTitle: false)
    @State private var scrollPlace = QuranScrollPlace()

    /// The ayah whose toolbar is showing (E1.1).
    @State private var toolbarItem: AyahToolbarItem?
    @State private var showsTextSize = false
    @State private var shareItem: QuranShareItem?
    @State private var shareCardAyah: Ayah?
    @State private var didInitialScroll = false
    @State private var visibleAyahs: Set<Int> = []
    @State private var saveTask: Task<Void, Never>?
    /// Word ranges over the stored ayah strings, lined up with the player's timings (rules W1 to W5).
    @State private var followAlong: SurahFollowAlong?
    /// The word or ayah being recited. A row reads it itself, so a new word redraws rows, not the reader.
    @State private var reciting = ReaderReciting()
    /// Keeps the ayah being recited in view. Off once the listener drags the list.
    @State private var followsRecitation = true
    /// True while this surah plays with timings, so following can work.
    @State private var isFollowable = false
    @State private var playFromStartsAtBeginning = false
    /// The ayah picked in "Play from this ayah", handed to `ReaderListenWatcher`.
    @State private var playFromRequest: Int?
    /// Memorize: the ayah whose turn it is, hidden until the listener peeks (E2.1).
    @State private var hiddenAyah: Int?
    @State private var peekedAyah: Int?
    @ObservedObject private var progress = MemorizeProgressStore.shared
    /// A known mark waiting for a yes before it goes, because its review steps go with it.
    @State private var unmarkRequest: AyahRef?
    /// The ayah whose Words sheet is open (E2.2).
    @State private var wordsAyah: Ayah?
    @State private var wordsProvider: (any AyahWordsProviding)? = AyahWordsProviderFactory.live()
    /// See `ReaderGround`.
    @State private var groundIsUp = false
    private var waitsForGround: Bool { !isPlain && !groundIsUp }
    /// The ayah whose tafsir sheet is open.
    @State private var tafsirAyah: Ayah?
    @State private var tafsirProvider: (any TafsirProviding)? = TafsirProviderFactory.live()
    /// "Hadith about this surah" in the header. Nil (no relay) hides the entry.
    @State private var hadithProvider: (any HadithProviding)? = HadithProviderFactory.live()

    var body: some View {
        Group {
            if let data = quran.data, let sura = data.sura(suraNumber) {
                reader(data: data, sura: sura)
            } else {
                ProgressView()
                    .tint(FSColor.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .modifier(ReaderStage(isPlain: isPlain, isBarOverSky: isBarOverSky, tabBar: barIsOverSky, scrollPlace: scrollPlace))
        .navigationTitle(quran.sura(suraNumber)?.transliteratedName ?? "Quran")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The same name as the navigation title, drawn in the skin's display font.
            ToolbarItem(placement: .principal) {
                Text(verbatim: quran.sura(suraNumber)?.transliteratedName ?? "Quran")
                    .fsDisplayFont(size: 22, relativeTo: .title3)
                    .foregroundStyle(isBarOverSky ? Color(hex: camera.sky.ink) : FSColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityAddTraits(.isHeader)
                    // The sun carries the name until it has scrolled away.
                    .opacity(bar.showsTitle ? 1 : 0)
                    .accessibilityHidden(!bar.showsTitle)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsTextSize = true
                } label: {
                    Text("Aa")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(QuranSkyInk.bar(isOverSky: isBarOverSky, sky: camera.sky))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Reading settings")
                .accessibilityIdentifier("readerTextSize")
            }
        }
        .sheet(isPresented: $showsTextSize) {
            ReadingSettingsSheet()
                .environmentObject(translations)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onDisappear {
            saveTask?.cancel()
        }
        .task {
            await translations.readerOpened()
        }
    }

    private var isPlain: Bool { background == .plainDark }
    private var isBarOverSky: Bool { bar.isOverSky && !isPlain }

    private func clampedTextSize() -> CGFloat {
        CGFloat(min(max(textSize, Self.textSizeRange.lowerBound), Self.textSizeRange.upperBound))
    }

    private func reader(data: QuranData, sura: Sura) -> some View {
        let ayahs = data.ayahs(inSura: sura.number)
        let size = clampedTextSize()
        let basmala = ayahs.first?.basmala
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    header(sura)
                        .padding(.bottom, 8)

                    if let basmala {
                        Text(verbatim: basmala)
                            .font(QuranPalette.arabicFont(size: size))
                            .lineSpacing(size * 0.6)
                            .foregroundStyle(QuranPalette.arabicText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 6)
                            .environment(\.layoutDirection, .rightToLeft)
                            .quranSpeechLanguage("ar")
                            .arabicSpeech(basmala)
                            .accessibilityIdentifier("basmalaHeader")
                            .modifier(HiddenDuringNameFlight(sura: sura.number, fades: true, isWaiting: waitsForGround))
                        // The header's aids are those of 1:1 (FABLE approved, D1). Not shown for
                        // surah 9 (no header) or surah 1 (ayah 1 shows its own).
                        AyahAidsView(sura: 1, ayah: 1)
                    }

                    // Once per screen, not under every ayah.
                    AyahAidsNotice()

                    ForEach(ayahs, id: \.number) { ayah in
                        ayahButton(ayah, data: data, size: size)
                            .onAppear { ayahAppeared(ayah.number) }
                            .onDisappear { visibleAyahs.remove(ayah.number) }
                    }

                    surahNavigation(current: sura.number, data: data)
                        .padding(.top, 4)

                    TransliterationAttributionFooter()
                        .padding(.top, 8)
                    if let loaded = translations.loaded, showsTranslation {
                        TranslationAttributionFooter(
                            summary: loaded.summary,
                            needsRefresh: translations.needsRefresh(loaded.summary)
                        )
                        .padding(.top, 8)
                    } else if translations.loaded == nil {
                        Text(translations.isConnected ? "Choose a translation in Aa. Tafsir is under More on any ayah." : "Translations and tafsir need a connection.")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .background(alignment: .top) {
                    if !isPlain {
                        ReaderGround(isUp: $groundIsUp)
                    }
                }
            }
            .worldScroll(.reader)
            .onScrollGeometryChange(for: ReaderBarState.self) { geometry in
                ReaderBarState.at(offset: Double(geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, now in
                bar = now
            }
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                scrollPlace.offset = offset
            }
            .modifier(ReaderStopsFollowingOnDrag(follows: $followsRecitation))
            .onAppear {
                scrollToInitialAyah(proxy, count: ayahs.count)
            }
            // Separate watchers, so the reader itself does not redraw on every player update.
            .background(FollowAlongTimingsWatcher(chapter: sura.number, ayahs: ayahs, followAlong: $followAlong))
            .background(RecitingWatcher(chapter: sura.number, followAlong: followAlong, reciting: reciting))
            .background(MemorizeTurnWatcher(chapter: sura.number, hiddenAyah: $hiddenAyah))
            .background(ReaderSunBreath(chapter: sura.number))
            .onChange(of: hiddenAyah) { _, hidden in
                peekedAyah = nil
                guard let hidden else { return }
                // An open bar still offers copy, words and tafsir for the ayah just covered,
                // and a sheet left open on it shows its text or its words.
                if toolbarItem?.ayah == hidden { toolbarItem = nil }
                if wordsAyah?.number == hidden { wordsAyah = nil }
                if tafsirAyah?.number == hidden { tafsirAyah = nil }
                if shareCardAyah?.number == hidden { shareCardAyah = nil }
                if shareItem?.ayah == hidden { shareItem = nil }
            }
            .background(
                ReaderListenWatcher(
                    chapter: sura.number,
                    chapterName: sura.transliteratedName,
                    ayahCount: ayahs.count,
                    listen: listen,
                    proxy: proxy,
                    follows: $followsRecitation,
                    isFollowable: $isFollowable,
                    playFromStartsAtBeginning: $playFromStartsAtBeginning,
                    playRequest: $playFromRequest
                )
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isFollowable && !followsRecitation {
                ReaderFollowPill {
                    followsRecitation = true
                }
                .padding(.bottom, 6)
            }
        }
        .foregroundStyle(FSColor.text)
        .ayahToolbar(item: $toolbarItem) { item in
            let ref = AyahRef(sura: item.sura, aya: item.ayah)
            let ayah = data.ayahs(inSura: item.sura).first { $0.number == item.ayah }
            return AyahToolbar(
                title: AyahToolbarText.title(suraName: sura.transliteratedName, ayah: item.ayah),
                isBookmarked: bookmarks.contains(ref),
                playTitle: AyahToolbarText.playTitle(
                    offersPlayback: listen?.offersPlayback ?? false,
                    startsAtBeginning: playFromStartsAtBeginning
                ),
                actions: AyahToolbarActions(
                    play: { playFromRequest = item.ayah },
                    toggleBookmark: {
                        if bookmarks.contains(ref) {
                            bookmarks.remove(ref)
                        } else {
                            bookmarks.add(ref)
                        }
                    },
                    share: {
                        if let ayah {
                            shareItem = QuranShareItem(ayah: ayah.number, text: Self.shareText(for: ayah))
                        }
                    },
                    copy: {
                        if let ayah {
                            UIPasteboard.general.string = Self.shareText(for: ayah)
                        }
                    },
                    shareAsImage: { shareCardAyah = ayah },
                    markLastRead: {
                        lastRead.update(ref)
                        ContinueStore.shared.noteReading(sura: item.sura, ayah: item.ayah, at: Date())
                    },
                    words: { wordsAyah = ayah },
                    removeKnownMark: progress.isKnown(ref) ? { removeKnownMark(ref) } : nil,
                    tafsir: { tafsirAyah = ayah }
                ),
                onClose: {}
            )
        }
        .modifier(UnmarkKnownDialog(request: $unmarkRequest) { progress.clear($0) })
        .sheet(item: $shareItem) { item in
            QuranActivityView(items: [item.text])
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $shareCardAyah) { ayah in
            ShareCardView(ayah: ayah, sura: sura)
                .environmentObject(translations)
        }
        .sheet(item: $tafsirAyah) { ayah in
            TafsirSheet(
                title: AyahToolbarText.title(suraName: sura.transliteratedName, ayah: ayah.number),
                sura: ayah.sura,
                ayah: ayah.number,
                provider: tafsirProvider
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $wordsAyah) { ayah in
            AyahWordsSheetHost(
                ayah: ayah,
                title: AyahToolbarText.title(suraName: sura.transliteratedName, ayah: ayah.number),
                provider: wordsProvider
            )
            .presentationDetents([.medium, .large])
        }
    }

    /// Takes a known mark back. Asks first when the ayah has moved on in its reviews.
    private func removeKnownMark(_ ref: AyahRef) {
        if progress.hasReviewProgress(ref) {
            unmarkRequest = ref
        } else {
            progress.clear(ref)
        }
    }

    // MARK: - Moving between surahs (E1.2 c)

    private func surahNavigation(current: Int, data: QuranData) -> some View {
        HStack(spacing: 10) {
            if current > 1, let previous = data.sura(current - 1) {
                surahStep(title: "Previous", name: previous.transliteratedName, symbol: "chevron.left",
                          identifier: "readerPreviousSurah") {
                    navigator.open(QuranReaderTarget(sura: current - 1, aya: nil))
                }
            }
            if current < 114, let next = data.sura(current + 1) {
                surahStep(title: "Next surah", name: next.transliteratedName, symbol: "chevron.right",
                          identifier: "readerNextSurah") {
                    navigator.open(QuranReaderTarget(sura: current + 1, aya: nil))
                }
            }
        }
    }

    private func surahStep(title: String, name: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    if symbol == "chevron.left" { Image(systemName: symbol) }
                    Text(title)
                    if symbol == "chevron.right" { Image(systemName: symbol) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.accentSmallText)
                Text(verbatim: name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(FSColor.emphasisFill, in: RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(title): \(name)"))
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Header

    private func header(_ sura: Sura) -> some View {
        VStack(spacing: 12) {
            ReaderSunHeader(sura: sura, isPlain: isPlain, isWaiting: waitsForGround)
            if listen?.offersPlayback == true {
                Button {
                    playFromRequest = 1
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.onAccent)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(FSColor.accent))
                }
                .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
                .accessibilityLabel("Play this surah")
                .accessibilityIdentifier("readerHeaderPlay")
            }
            if let hadithProvider {
                NavigationLink {
                    HadithTafsirSurahView(
                        provider: hadithProvider,
                        surah: sura.number,
                        surahName: sura.transliteratedName
                    )
                    .miniPlayer()
                    // That page has no sky behind its back button.
                    .onAppear { barIsOverSky.wrappedValue = false }
                } label: {
                    HadithTafsirEntryLabel()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(FSColor.emphasisFill, in: RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("readerSurahHadith")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Ayah rows

    private func ayahButton(_ ayah: Ayah, data: QuranData, size: CGFloat) -> some View {
        let isBookmarked = bookmarks.contains(ayah.ref)
        let captions = Self.captions(for: ayah.ref, in: data)
        let translation = showsTranslation ? translations.text(for: ayah.sura, aya: ayah.number) : nil
        let transliteration = translations.showsTransliteration
            ? translations.transliteration(for: ayah.sura, aya: ayah.number)
            : nil
        // Memorize hides the Arabic with opacity only: same string, same drawing path.
        let isHidden = hiddenAyah == ayah.number && peekedAyah != ayah.number
        let isKnown = progress.isKnown(ayah.ref)
        // The ayah whose toolbar is open gets a soft band, like the ayah being recited.
        let isSelected = toolbarItem == AyahToolbarItem(sura: ayah.sura, ayah: ayah.number)
        return Button {
            let tapped = AyahToolbarItem(sura: ayah.sura, ayah: ayah.number)
            toolbarItem = toolbarItem == tapped ? nil : tapped
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
                        AyahNumberMarker(number: ayah.number)
                            .padding(.top, size * 0.45)
                        FollowAlongAyahText(ayah: ayah, followAlong: followAlong, reciting: reciting, size: size)
                            .opacity(isHidden ? 0 : 1)
                    }

                    // FABLE R1: the shared aids view, the same one every Learn screen uses.
                    AyahAidsView(sura: ayah.sura, ayah: ayah.number)
                        .opacity(isHidden ? 0 : 1)

                    if !captions.isEmpty || isKnown || isBookmarked {
                        HStack(spacing: 6) {
                            ForEach(captions, id: \.self) { caption in
                                Text(verbatim: caption)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(FSColor.accentSmallText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                            }
                            Spacer(minLength: 4)
                            if isKnown {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.footnote)
                                    .foregroundStyle(FSColor.done)
                                    .accessibilityLabel("Known")
                            }
                            if isBookmarked {
                                Image(systemName: "bookmark.fill")
                                    .font(.footnote)
                                    .foregroundStyle(FSColor.accentSmallText)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: isHidden ? 180 : nil, alignment: .topLeading)
                .background(ReaderAyahBand(ayah: ayah, reciting: reciting, isSelected: isSelected))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isHidden)
        .quranFadeIn()
        .modifier(HiddenDuringNameFlight(sura: ayah.sura, fades: true, isWaiting: waitsForGround))
        .accessibilityLabel(Text(verbatim: Self.ayahAccessibilityLabel(ayah: ayah.number, captions: captions, bookmarked: isBookmarked, known: isKnown)))
        .accessibilityValue(ArabicSpeech.text(Self.ayahSpeechParts(arabic: ayah.displayText, transliteration: transliteration, translation: translation)))
        .accessibilityHint("Shows play, bookmark and share")
        .accessibilityIdentifier("ayah-\(ayah.number)")
        .accessibilityHidden(isHidden)
        .overlay {
            if isHidden {
                MemorizeTurnCover(
                    ayah: ayah.number,
                    isKnown: isKnown,
                    onPeek: { peekedAyah = ayah.number },
                    onKnown: {
                        if progress.isKnown(ayah.ref) {
                            removeKnownMark(ayah.ref)
                        } else {
                            progress.markKnown(ayah.ref)
                            progress.recordActivity()
                            peekedAyah = ayah.number
                        }
                    }
                )
            }
        }
    }

    /// What VoiceOver reads for an ayah: the Arabic as stored, in an Arabic voice, then the
    /// transliteration and the translation when they are shown, in the phone's own voice.
    static func ayahSpeechParts(arabic: String, transliteration: String?, translation: String?) -> [ArabicSpeech.Part] {
        var parts: [ArabicSpeech.Part] = [.arabic(arabic)]
        if let transliteration, !transliteration.isEmpty {
            parts.append(.plain("Transliteration: \(transliteration)"))
        }
        if let translation, !translation.isEmpty {
            parts.append(.plain("Translation: \(translation)"))
        }
        return parts
    }

    static func ayahAccessibilityLabel(ayah: Int, captions: [String], bookmarked: Bool, known: Bool) -> String {
        var parts = ["Ayah \(ayah)"]
        parts.append(contentsOf: captions)
        if bookmarked {
            parts.append("Bookmarked")
        }
        if known {
            parts.append("Known")
        }
        return parts.joined(separator: ", ")
    }

    /// "Juz 2", "Page 22" and "Sajda" captions for an ayah, where they apply.
    static func captions(for ref: AyahRef, in data: QuranData) -> [String] {
        var result: [String] = []
        if let juz = data.juzStarting(at: ref) {
            result.append("Juz \(juz)")
        }
        if let page = data.pageStarting(at: ref) {
            result.append("Page \(page)")
        }
        if data.sajda(at: ref) != nil {
            result.append("Sajda")
        }
        return result
    }

    /// The stored Arabic text, a new line, then the reference and source.
    static func shareText(for ayah: Ayah) -> String {
        "\(ayah.text)\nQuran \(ayah.sura):\(ayah.number), text from tanzil.net"
    }

    // MARK: - Scrolling and last read

    private func scrollToInitialAyah(_ proxy: ScrollViewProxy, count: Int) {
        guard !didInitialScroll else { return }
        didInitialScroll = true
        guard let target = initialAyah, target > 1, target <= count else { return }
        // Opened at a chosen ayah: stay there. The Follow pill turns following back on.
        followsRecitation = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            proxy.scrollTo(target, anchor: .top)
        }
        // A far jump in a lazy list can land short while rows above are still sizing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            proxy.scrollTo(target, anchor: .top)
        }
    }

    /// Remembers the top-most ayah once the scroll has rested on it for a moment.
    private func ayahAppeared(_ number: Int) {
        visibleAyahs.insert(number)
        saveTask?.cancel()
        let sura = suraNumber
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let top = visibleAyahs.min() else { return }
            lastRead.update(AyahRef(sura: sura, aya: top))
            ContinueStore.shared.noteReading(sura: sura, ayah: top, at: Date())
        }
    }
}

struct QuranShareItem: Identifiable {
    let id = UUID()
    let ayah: Int
    let text: String
}

/// The system share sheet.
struct QuranActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}


/// The reader's page: the hour's sky with the ground rising into it, or one flat colour.
private struct ReaderStage: ViewModifier {
    let isPlain: Bool
    let isBarOverSky: Bool
    let tabBar: Binding<Bool>
    let scrollPlace: QuranScrollPlace

    func body(content: Content) -> some View {
        content
            // Plain: nothing at all behind the text.
            .background {
                if isPlain {
                    QuranPalette.plainDark.ignoresSafeArea()
                }
            }
            .worldPage(.reader, value: 0, scroll: { scrollPlace.offset }) { stage in
                QuranSkyLayout.readerShot(stage)
            }
            .modifier(QuranSkyBar(isOverSky: isBarOverSky))
            .onAppear { tabBar.wrappedValue = isBarOverSky }
            .onChange(of: isBarOverSky) { _, isOver in tabBar.wrappedValue = isOver }
    }
}

/// What the bar over the reader has to know about the page under it.
struct ReaderBarState: Equatable, Sendable {
    let isOverSky: Bool
    let showsTitle: Bool

    static func at(offset: Double) -> ReaderBarState {
        ReaderBarState(
            isOverSky: QuranSkyBarRule.isOverSky(
                offset: offset,
                groundTop: Double(QuranSkyLayout.readerGroundTop),
                titleDepth: 20,
                barIsClear: QuranSkyBarRule.barIsClear
            ),
            showsTitle: offset > Double(QuranSkyLayout.nameLine)
        )
    }
}

/// What the reader marks as being recited, kept outside the reader's own state. It changes only
/// when the current word or ayah changes, never on the player's frequent position updates.
@Observable
final class ReaderReciting {
    private(set) var current: FollowAlongHighlight?

    func update(_ highlight: FollowAlongHighlight?) {
        if current != highlight {
            current = highlight
        }
    }

    /// The highlight when it is about this ayah, otherwise nil.
    func highlight(forAyah ayah: Int) -> FollowAlongHighlight? {
        current?.ayah == ayah ? current : nil
    }
}

/// Watches the player for the whole surah and hands the current word to `ReaderReciting`.
/// Draws nothing. The one view here that runs on each position update.
private struct RecitingWatcher: View {
    let chapter: Int
    let followAlong: SurahFollowAlong?
    let reciting: ReaderReciting

    @EnvironmentObject private var player: ListenPlayer

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: highlight, initial: true) { _, value in
                reciting.update(value)
            }
    }

    private var highlight: FollowAlongHighlight? {
        #if DEBUG
        if let frozen = FollowAlongFrozenFrame.highlight(chapter: chapter, followAlong: followAlong) {
            return frozen
        }
        #endif
        return FollowAlongState.highlight(
            readerChapter: chapter,
            playingChapter: player.item?.chapter,
            currentAyah: player.currentAyah,
            currentWord: player.currentWord,
            followAlong: followAlong
        )
    }
}

/// Picks this ayah's highlight and draws the ayah again only when that, the size or the stored
/// text changed. Every other ayah on screen keeps its drawing while a word moves on.
private struct FollowAlongAyahText: View {
    let ayah: Ayah
    let followAlong: SurahFollowAlong?
    let reciting: ReaderReciting
    let size: CGFloat

    var body: some View {
        ReaderAyahText(
            ayah: ayah,
            shown: ReaderAyahText.shown(for: ayah, in: followAlong),
            current: reciting.highlight(forAyah: ayah.number),
            size: size
        )
        .equatable()
    }
}

/// The Arabic of one ayah, drawn from the stored string exactly as it is (rule W1).
/// While this surah plays, the current word is drawn in a colour of its own, or the whole ayah is marked when
/// it lines up at ayah level only (W3). The highlight is drawing only: no animation (W8, so
/// nothing moves under Reduce Motion) and nothing is announced to VoiceOver.
struct ReaderAyahText: View, Equatable {
    let ayah: Ayah
    /// The same stored text with its word ranges, once the timings have been lined up.
    let shown: FollowAlongText?
    /// Nil unless this very ayah is being recited.
    let current: FollowAlongHighlight?
    let size: CGFloat

    var body: some View {
        Text(Self.attributedText(ayah: ayah, shown: shown, highlight: current))
            .font(QuranPalette.arabicFont(size: size))
            .lineSpacing(size * 0.6)
            .foregroundStyle(QuranPalette.arabicText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, size * 0.2)
            .environment(\.layoutDirection, .rightToLeft)
            .quranSpeechLanguage("ar")
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(FSColor.emphasisFill.opacity(current == nil ? 0 : 1))
                    .padding(-6)
            )
            .transaction { $0.animation = nil }
    }

    /// The follow-along text of this very ayah. Nil while `followAlong` is still another surah's,
    /// so the words of the wrong surah are never drawn.
    static func shown(for ayah: Ayah, in followAlong: SurahFollowAlong?) -> FollowAlongText? {
        guard let followAlong, followAlong.chapter == ayah.sura else { return nil }
        return followAlong.text(forAyah: ayah.number)
    }

    /// The stored string as an AttributedString, with the playing word coloured.
    /// The ranges come from `SurahFollowAlong` and index this same string; nothing is rebuilt.
    static func attributedText(ayah: Ayah, shown: FollowAlongText?, highlight: FollowAlongHighlight?) -> AttributedString {
        let source = shown?.text ?? ayah.displayText
        var attributed = AttributedString(source)
        guard case let .word(_, range)? = highlight, let shown, shown.text == source else {
            return attributed
        }
        let offsets = shown.scalarOffsets(of: range)
        let scalars = attributed.unicodeScalars
        guard offsets.lowerBound >= 0, offsets.upperBound <= scalars.count, offsets.lowerBound < offsets.upperBound else {
            return attributed
        }
        let lower = scalars.index(scalars.startIndex, offsetBy: offsets.lowerBound)
        let upper = scalars.index(scalars.startIndex, offsetBy: offsets.upperBound)
        attributed[lower..<upper].foregroundColor = QuranPalette.recited
        attributed[lower..<upper].backgroundColor = QuranPalette.recited.opacity(0.2)
        return attributed
    }
}

/// The soft band behind the whole ayah row: shown for the ayah being recited and for the ayah
/// whose toolbar is open. It draws one filled shape; it never touches the text. No animation (W8).
private struct ReaderAyahBand: View {
    let ayah: Ayah
    let reciting: ReaderReciting
    let isSelected: Bool

    var body: some View {
        let isCurrent = reciting.highlight(forAyah: ayah.number) != nil
        return RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
            .fill(FSColor.emphasisFill.opacity(isSelected || isCurrent ? 1 : 0))
            .transaction { $0.animation = nil }
            .accessibilityHidden(true)
    }
}

/// Rebuilds the follow-along ranges when the player's timings change. Draws nothing.
private struct FollowAlongTimingsWatcher: View {
    let chapter: Int
    let ayahs: [Ayah]
    @Binding var followAlong: SurahFollowAlong?

    @EnvironmentObject private var player: ListenPlayer

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: player.timings, initial: true) { _, timings in
                followAlong = SurahFollowAlong(chapter: chapter, ayahs: ayahs, timings: timings)
                #if DEBUG
                if let timings, timings.chapter == chapter {
                    _ = FollowAlongDebugReport.report(timings: timings, ayahs: ayahs)
                }
                #endif
            }
    }
}

#if DEBUG
/// Debug builds only. The `-FSHighlightWord <sura>:<ayah>:<word>` testing hook: draws that word as the playing word,
/// frozen, with no player and no timings, so a screenshot can show how the highlight renders.
/// It uses the same ranges and the same drawing as real playback. No effect without the argument.
enum FollowAlongFrozenFrame {
    static let argument = "-FSHighlightWord"

    private static let target: (sura: Int, ayah: Int, word: Int)? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else {
            return nil
        }
        let parts = arguments[index + 1].split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return (parts[0], parts[1], parts[2])
    }()

    static func highlight(chapter: Int, followAlong: SurahFollowAlong?) -> FollowAlongHighlight? {
        guard let target, target.sura == chapter,
              let range = followAlong?.text(forAyah: target.ayah)?.range(ofWord: target.word)
        else { return nil }
        return .word(ayah: target.ayah, range: range)
    }
}
#endif

// MARK: - Following the recitation

/// Pure rules for following the recitation in the reader.
enum ReaderFollow {
    /// Where the current ayah sits: its top part in the upper third of the screen.
    static let anchor = UnitPoint(x: 0.5, y: 0.25)

    /// The ayah to scroll to, or nil when the reader should stay where it is: following is
    /// off, another surah (or nothing) is playing, or the ayah is not one of this surah's.
    static func target(follows: Bool, readerChapter: Int, playingChapter: Int?, currentAyah: Int?, ayahCount: Int) -> Int? {
        guard follows, playingChapter == readerChapter, let ayah = currentAyah, ayah >= 1, ayah <= ayahCount else {
            return nil
        }
        return ayah
    }
}

/// Follows the recitation and runs "Play from this ayah". Draws nothing.
/// It watches the player so the reader does not: it acts only when the current ayah, the item
/// or the timings change, not on each of the frequent position updates.
private struct ReaderListenWatcher: View {
    let chapter: Int
    let chapterName: String
    let ayahCount: Int
    let listen: QuranListenModel?
    let proxy: ScrollViewProxy
    @Binding var follows: Bool
    @Binding var isFollowable: Bool
    @Binding var playFromStartsAtBeginning: Bool
    @Binding var playRequest: Int?

    @EnvironmentObject private var player: ListenPlayer
    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        let followable = player.item?.chapter == chapter && player.timingsAvailable
        let startsAtBeginning = listen?.playFromAyahStartsAtBeginning(chapter: chapter, in: player) ?? false
        return Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: player.currentAyah) { _, ayah in
                scroll(to: ayah)
            }
            .onChange(of: follows) { _, isOn in
                if isOn {
                    scroll(to: player.currentAyah)
                }
            }
            .onChange(of: player.item?.chapter) { _, playing in
                // A new start of this surah follows again.
                if playing == chapter, !follows {
                    follows = true
                }
            }
            .onChange(of: followable, initial: true) { _, value in
                isFollowable = value
            }
            .onChange(of: startsAtBeginning, initial: true) { _, value in
                playFromStartsAtBeginning = value
            }
            .onChange(of: playRequest) { _, ayah in
                guard let ayah else { return }
                playRequest = nil
                guard let listen else { return }
                follows = true
                listen.play(chapter: chapter, name: chapterName, fromAyah: ayah, on: player)
            }
    }

    /// Scrolls to the ayah being recited. No animation under Reduce Motion (and in screenshot mode).
    private func scroll(to ayah: Int?) {
        guard let target = ReaderFollow.target(
            follows: follows,
            readerChapter: chapter,
            playingChapter: player.item?.chapter,
            currentAyah: ayah,
            ayahCount: ayahCount
        ) else { return }
        if motionEnabled {
            withAnimation(.easeInOut(duration: 0.45)) {
                proxy.scrollTo(target, anchor: ReaderFollow.anchor)
            }
        } else {
            proxy.scrollTo(target, anchor: ReaderFollow.anchor)
        }
    }
}

/// Asks before a known mark goes when the ayah has moved on in its reviews.
private struct UnmarkKnownDialog: ViewModifier {
    @Binding var request: AyahRef?
    let onRemove: (AyahRef) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Remove the known mark?",
            isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }),
            titleVisibility: .visible,
            presenting: request
        ) { ref in
            Button("Remove the mark", role: .destructive) {
                onRemove(ref)
            }
            Button("Keep it", role: .cancel) {}
        } message: { ref in
            Text(verbatim: "Ayah \(ref.aya) has come back for review before. If you mark it known again later, its reviews start over at 1 day.")
        }
    }
}

/// Turns following off as soon as the listener drags the list.
/// The reader's own scrolling does not count; only the listener's finger does.
private struct ReaderStopsFollowingOnDrag: ViewModifier {
    @Binding var follows: Bool

    func body(content: Content) -> some View {
        content.onScrollPhaseChange { _, phase in
            if case .interacting = phase, follows {
                follows = false
            }
        }
    }
}

/// The small "Follow" pill above the play bar, shown after the listener scrolled away.
private struct ReaderFollowPill: View {
    let action: () -> Void

    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Label("Follow", systemImage: "waveform")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.onAccent)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .frame(minHeight: 44)
                .background(Capsule().fill(FSColor.accent))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Follow the recitation")
        .accessibilityHint("Scrolls to the ayah being recited and keeps it in view")
        .accessibilityIdentifier("readerFollow")
    }
}

private struct AyahWordsSheetHost: View {
    let ayah: Ayah
    let title: String
    let provider: (any AyahWordsProviding)?

    var body: some View {
        AyahWordsSheet(
            ayah: ayah,
            storedText: ayah.displayText,
            title: title,
            provider: provider
        )
    }
}
