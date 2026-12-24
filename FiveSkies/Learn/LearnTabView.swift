import SwiftUI

/// The Learn tab: a tall evening sky to climb, with a lantern for each lesson (FiveSkies/Lessons), and
/// on the ground below it the tools that are always there. A tapped lamp closes the lantern screen
/// over the sky and the lesson opens inside it; finishing it lights the lamp. The Quran itself opens in
/// the Quran tab through `QuranNavigator`.
struct LearnTabView: View {
    enum Destination: Hashable {
        case review, path, memorize, duas, prophets, stories, hadith, adhkar, words, plan, pronounce, drafts
    }

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @EnvironmentObject private var player: ListenPlayer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var translations: TranslationStore
    @Environment(WorldCamera.self) private var camera
    @Environment(WorldSparks.self) private var sparks
    @Environment(\.appClock) private var clock
    @Environment(\.motionEnabled) private var motion

    @State private var path: [Destination] = []
    @State private var wordsProvider: (any AyahWordsProviding)? = AyahWordsProviderFactory.live()
    @State private var hadithProvider: (any HadithProviding)? = HadithProviderFactory.live()
    /// Stories, and the words of the filmed lessons. Hidden unless reviewed or drafts are on (`StoriesGate`).
    @ObservedObject private var stories = StoriesStore.shared
    /// Ayahs due for review decide which row leads.
    @ObservedObject private var progress = MemorizeProgressStore.shared
    @ObservedObject private var plan = ReadingPlanStore.shared
    @ObservedObject private var lamps = LessonProgressStore.shared

    /// The lesson that is open.
    @State private var lesson: LessonKind?
    @State private var lessonProgress = 0.0
    /// The lamps drawn as lit. A new one lights a moment after the lesson closed.
    @State private var lit = LessonProgressStore.shared.done
    @State private var fresh: LessonKind?
    @State private var lampsLit = 0
    /// Counts the times the page should climb to the next lamp by itself.
    @State private var climbs = 0
    @State private var isDarkBehindClock = true
    @State private var place = LearnPlace()
    /// The height one lamp has. Grows with the text beside it.
    @ScaledMetric(relativeTo: .title3) private var rowHeight: CGFloat = 158

    var body: some View {
        WorldTab {
            NavigationStack(path: $path) {
                GeometryReader { proxy in
                    page(proxy)
                }
                .containerBackground(.clear, for: .navigation)
                .navigationTitle("Learn")
                .toolbar(.hidden, for: .navigationBar)
                .toolbar(lesson == nil ? .automatic : .hidden, for: .tabBar)
                .navigationDestination(for: Destination.self) { destination in
                    screen(destination)
                        .miniPlayer()
                }
                .task {
                    // At most once a day; with drafts off this asks for headers only.
                    await stories.refreshIfDue()
                }
            }
        }
        .sensoryFeedback(.success, trigger: lampsLit)
        .task(id: fresh) { await lightTheLamp() }
        .onChange(of: path) { _, now in
            if !now.isEmpty { sparks.clear() }
        }
        .onChange(of: lamps.done) { _, done in
            // A restored backup. A lamp from a lesson waits for its moment.
            if lesson == nil, fresh == nil { lit = done }
        }
    }

    // MARK: - The page

    private var lessons: [LessonKind] {
        LessonKind.path.filter { !$0.isFilmed || LessonLibrary.availability(of: $0, in: stories) != .hidden }
    }

    private var missing: Set<LessonKind> {
        Set(LessonKind.path.filter { $0.isFilmed && LessonLibrary.availability(of: $0, in: stories) == .missing })
    }

    private func page(_ proxy: GeometryProxy) -> some View {
        let state = LessonPathState(lessons: lessons, done: lit)
        let layout = LearnPathLayout(
            width: Double(proxy.size.width), count: state.lessons.count, rowHeight: Double(rowHeight),
            topInset: Double(proxy.safeAreaInsets.top))
        return ZStack {
            climbView(state, layout: layout)
                .opacity(lesson == nil ? 1 : 0)
                .animation(motion ? .easeOut(duration: 0.4).delay(lesson == nil ? 0.25 : 0) : nil, value: lesson)
                .allowsHitTesting(lesson == nil)
                .accessibilityHidden(lesson != nil)
                .ambientMotionPaused(lesson != nil)
            if let lesson {
                LessonHostView(lesson: lesson, bottomInset: proxy.safeAreaInsets.bottom, progress: $lessonProgress) { isFinished in
                    close(lesson, isFinished: isFinished)
                }
                .transition(lessonTransition)
            }
        }
        // Two pages of the background: the climb, and the lantern closed over it.
        .background {
            if let lesson {
                Color.clear.worldPage(.lesson, value: lessonProgress, scroll: { place.scroll }) { stage in
                    sky(stage, layout: layout).lantern(
                        hole: LessonFrame(isFilmed: lesson.isFilmed).hole(in: stage),
                        from: (x: Double(camera.lampOrigin.x), y: Double(camera.lampOrigin.y)),
                        glow: lessonProgress)
                }
            } else {
                Color.clear.worldPage(.learn, value: layout, scroll: { place.scroll }) { stage in
                    sky(stage, layout: layout)
                }
            }
        }
        .fsLightStatusBar(lesson != nil || isDarkBehindClock)
    }

    /// The lesson comes up once the screen has mostly closed.
    private var lessonTransition: AnyTransition {
        guard motion else { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.45).delay(0.35)),
            removal: .opacity.animation(.easeOut(duration: 0.2)))
    }

    /// The evening sky, with the opening of the lantern screen waiting unseen at the last lamp, so the
    /// screen grows from there and goes back to it.
    private func sky(_ stage: WorldStage, layout: LearnPathLayout) -> WorldShot {
        var shot = WorldShot.learn(stage, groundTop: layout.topInset + layout.groundY)
        aim(&shot, at: camera.lampOrigin)
        return shot
    }

    private func aim(_ shot: inout WorldShot, at lamp: CGPoint) {
        shot.setHole(WorldHole(midX: Double(lamp.x), midY: Double(lamp.y), halfWidth: 10, halfHeight: 10))
        shot.numbers[WorldNumbers.Slot.irisX] = Float(lamp.x)
        shot.numbers[WorldNumbers.Slot.irisY] = Float(lamp.y)
    }

    private func climbView(_ state: LessonPathState, layout: LearnPathLayout) -> some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    LearnPathView(state: state, layout: layout, missing: missing) { lesson in
                        open(lesson, among: state.lessons, layout: layout)
                    }
                    ground
                        .id(Self.groundID)
                }
            }
            .scrollIndicators(.hidden)
            .worldScroll(.learn)
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                place.scroll = offset
                let isDark = LearnSky.isDarkBehindClock(scroll: offset, layout: layout)
                if isDark != isDarkBehindClock { isDarkBehindClock = isDark }
            }
            .miniPlayer()
            .onAppear {
                if !place.isSet { showNext(scroller, in: state) }
            }
            .task {
                // Once more when everything has its size.
                if !place.isSet { showNext(scroller, in: state) }
                place.isSet = true
            }
            .onChange(of: climbs) { _, _ in
                // After the last lamp the finished path stays in view.
                guard state.next != nil else { return }
                withAnimation(motion ? .easeInOut(duration: 0.9) : nil) { showNext(scroller, in: state) }
            }
        }
        // The ground here is night ink by day too.
        .environment(\.colorScheme, .dark)
    }

    private static let groundID = "learnGround"

    /// Brings the next lamp a little below the middle, with what comes after it in sight above.
    private func showNext(_ scroller: ScrollViewProxy, in state: LessonPathState) {
        if let lesson = state.next {
            scroller.scrollTo(lesson, anchor: UnitPoint(x: 0.5, y: 0.6))
        } else {
            // Every lamp is lit: what is left to do is on the ground.
            scroller.scrollTo(Self.groundID, anchor: UnitPoint(x: 0.5, y: 0.45))
        }
    }

    // MARK: - Opening and closing a lesson

    private func open(_ kind: LessonKind, among lessons: [LessonKind], layout: LearnPathLayout) {
        guard lesson == nil, let index = lessons.firstIndex(of: kind) else { return }
        let lamp = layout.lamp(index)
        camera.lampOrigin = CGPoint(x: lamp.x, y: layout.topInset + lamp.y - place.scroll)
        // Put the unseen opening on this lamp first, then let it grow.
        var waiting = camera.shot
        aim(&waiting, at: camera.lampOrigin)
        camera.update(.learn, shot: waiting, animated: false)
        lessonProgress = 0
        withAnimation(motion ? .easeOut(duration: 0.3) : nil) { lesson = kind }
    }

    private func close(_ kind: LessonKind, isFinished: Bool) {
        if isFinished, !lamps.isDone(kind) {
            // First, so the change in the store waits for the lamp's own moment.
            fresh = kind
            lamps.markDone(kind)
        }
        withAnimation(motion ? .easeOut(duration: 0.3) : nil) { lesson = nil }
    }

    /// The lamp lights up, and the gold line runs on to the next one.
    private func lightTheLamp() async {
        guard fresh != nil else { return }
        let lamp = camera.lampOrigin
        if motion {
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
        }
        lit = lamps.done
        lampsLit += 1
        if lesson == nil, path.isEmpty {
            sparks.burst(at: lamp, colors: LessonInk.sparks, count: 34, speed: 230, radius: 6, life: 1.2)
        }
        if motion {
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
        }
        // Unless another lesson was opened in the meantime.
        if lesson == nil { climbs += 1 }
        fresh = nil
    }

    // MARK: - The ground

    private var ground: some View {
        VStack(spacing: 18) {
            LearnShelf(
                plan: ReadingPlanText.summary(plan: plan.plan, today: clock.now(), calendar: .current),
                showsStories: stories.isVisible,
                storiesNote: stories.document?.reviewed == true ? "Prophets, companions, history and how-tos" : "Draft. Not yet reviewed."
            ) { destination in
                path.append(destination)
            }
            VStack(spacing: 0) {
                let rows = LearnLayout.rows(
                    newToIslam: settings.newToIslam, dueCount: dueCount, showsDrafts: OwnerMode.isOn)
                ForEach(rows, id: \.self) { destination in
                    if destination != rows.first {
                        FSRowDivider()
                    }
                    row(destination)
                }
            }
            .buttonStyle(FSRowButtonStyle())
        }
        .padding(.top, 34)
        .padding(.horizontal, 8)
        .padding(.bottom, 28)
    }

    private var dueCount: Int { progress.dueForReview(now: clock.now()).count }

    @ViewBuilder
    private func row(_ destination: Destination) -> some View {
        switch destination {
        case .review:
            row(destination, "Review", symbol: "arrow.triangle.2.circlepath", line: LearnReviewText.summary(count: dueCount), identifier: "learnOpenReview")
        case .path:
            row(destination, "Start here", symbol: "figure.walk", line: "Short surahs in a gentle order", identifier: "learnOpenPath")
        case .words:
            row(destination, "Common words", symbol: "character.book.closed", line: "The words you will meet most often", identifier: "learnOpenWords")
        case .duas:
            row(destination, "Duas from the Quran", symbol: "hands.sparkles", line: LearnLayout.quranDuasCaption, identifier: "learnOpenDuas")
        case .prophets:
            row(destination, ProphetsManifest.title, symbol: "person.2", line: "The Quran's own telling", identifier: "learnOpenProphets")
        case .hadith:
            row(destination, "Hadith", symbol: "book.closed", line: "Sahih al-Bukhari and Sahih Muslim, from sunnah.com", identifier: "learnOpenHadith")
        case .adhkar:
            row(destination, "Duas and adhkar", symbol: "moon.stars", line: LearnLayout.adhkarCaption, identifier: "learnOpenAdhkar")
        case .drafts:
            row(destination, "Draft content", symbol: "eye.slash", line: "Not reviewed yet. For checking only.", identifier: "learnOpenDrafts")
        case .memorize, .pronounce, .plan, .stories:
            // Round buttons above the rows (`LearnShelf`).
            EmptyView()
        }
    }

    private func row(_ destination: Destination, _ title: String, symbol: String, line: String, identifier: String) -> some View {
        Button {
            path.append(destination)
        } label: {
            FSRow(title, symbol: symbol, line: line)
        }
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Destinations

    @ViewBuilder
    private func screen(_ destination: Destination) -> some View {
        if let data = quran.data {
            switch destination {
            case .review:
                LearnReviewView()
            case .path:
                StartHereView(data: data, onLearn: learn, onOpen: openToLearn)
            case .memorize:
                MemorizeView()
            case .duas:
                QuranDuasView(data: data, onOpen: open)
            case .prophets:
                ProphetsView(data: data, onOpen: openToLearn)
            case .stories:
                StoriesHomeView(data: data, hadithProvider: hadithProvider, onOpen: openToLearn)
            case .hadith:
                HadithHomeView(provider: hadithProvider)
            case .adhkar:
                HisnHomeView(provider: hadithProvider)
            case .words:
                CommonWordsView(data: data, provider: wordsProvider, onOpen: open)
            case .plan:
                ReadingPlanView(data: data, onOpen: open)
            case .pronounce:
                PronounceHomeView(data: data)
            case .drafts:
                StoriesDraftSettingsView(showsDone: false)
            }
        } else {
            ProgressView()
                .tint(FSColor.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(FSColor.ground.ignoresSafeArea())
        }
    }

    private func open(_ target: QuranReaderTarget) {
        navigator.open(target)
    }

    /// The guided lesson is the reader in the Memorize preset (docs/READER_EASE_PLAN.md E2.1):
    /// each ayah three times, then your turn with the text hidden.
    private func learn(_ sura: Int) {
        player.modes = ListenPreset.memorize.applied(to: player.modes)
        openToLearn(QuranReaderTarget(sura: sura, aya: nil))
    }

    /// From Start here, the reader shows the meaning and the transliteration (Reef, Nov 28).
    private func openToLearn(_ target: QuranReaderTarget) {
        Task { await translations.fillMissingReadingAids() }
        navigator.open(target)
    }
}

/// Where the climb was left. Not observed: it changes with every point of a scroll.
private final class LearnPlace {
    var scroll = 0.0
    var isSet = false
}

/// Four round buttons on the ground, right under the path.
private struct LearnShelf: View {
    let plan: String
    let showsStories: Bool
    let storiesNote: String
    let open: (LearnTabView.Destination) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shelf = LearnLayout.shelf(showsStories: showsStories)
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : shelf.count),
            spacing: 14
        ) {
            ForEach(shelf, id: \.self) { destination in
                button(destination)
            }
        }
        .padding(.horizontal, 6)
    }

    @ViewBuilder
    private func button(_ destination: LearnTabView.Destination) -> some View {
        switch destination {
        case .memorize:
            round(destination, "Memorize", symbol: "text.alignleft", color: LessonInk.memorize, value: "New ayahs each day, then review", identifier: "learnOpenMemorize")
        case .pronounce:
            round(destination, "Pronounce", symbol: "waveform", color: LessonInk.pronounce, value: PronounceCardModel.learn.caption, identifier: PronounceCardModel.learn.identifier)
        case .plan:
            round(destination, "Plan", symbol: "book", color: LessonInk.plan, value: plan, identifier: "learnOpenPlan")
        case .stories:
            round(destination, "Stories", symbol: "text.bubble", color: LessonInk.stories, value: storiesNote, identifier: "learnOpenStories")
        default:
            EmptyView()
        }
    }

    private func round(
        _ destination: LearnTabView.Destination, _ title: String, symbol: String, color: Color, value: String, identifier: String
    ) -> some View {
        Button {
            open(destination)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(color, in: Circle())
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .fsOneLine()
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(identifier)
    }
}

/// Where the sky is dark enough for a white clock and battery. The evening sky is light at its top.
enum LearnSky {
    static func isDarkBehindClock(scroll: Double, layout: LearnPathLayout) -> Bool {
        let height = layout.topInset + layout.groundY + 40
        return (scroll + Double(FSStatusBarRule.clockLine)) / height > 0.4
    }
}

/// The pure choices behind the Learn layout, kept apart so tests can check them.
enum LearnLayout {
    /// The lines that tell the two dua screens apart.
    static let quranDuasCaption = "Verses of dua from the Quran, with the meaning"
    static let adhkarCaption = "Daily remembrances from Hisn al-Muslim, through sunnah.com"

    /// The row that leads: the path for someone new to Islam and when nothing is due; Review
    /// while ayahs are due for review.
    static func primary(newToIslam: Bool, dueCount: Int) -> LearnTabView.Destination {
        if newToIslam || dueCount <= 0 {
            return .path
        }
        return .review
    }

    /// The round buttons. Stories only when its gate allows.
    static func shelf(showsStories: Bool) -> [LearnTabView.Destination] {
        [.memorize, .pronounce, .plan] + (showsStories ? [.stories] : [])
    }

    /// The rows under them. The draft switch is for the owner only.
    static func rows(newToIslam: Bool, dueCount: Int, showsDrafts: Bool) -> [LearnTabView.Destination] {
        let lead: [LearnTabView.Destination] =
            primary(newToIslam: newToIslam, dueCount: dueCount) == .review ? [.review, .path] : [.path, .review]
        return lead + [.words, .duas, .prophets, .hadith, .adhkar] + (showsDrafts ? [.drafts] : [])
    }
}
