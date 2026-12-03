import SwiftUI

/// The Learn tab in three titled groups: "Start here" (one primary card, then the other of the
/// path and Review), "Quran tools" and "Library". Each card opens one screen; the Quran itself
/// opens in the Quran tab through `QuranNavigator`. Drawn on the skin ground.
struct LearnTabView: View {
    enum Destination: Hashable {
        case review, path, memorize, duas, prophets, stories, hadith, adhkar, words, plan, pronounce
    }

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @EnvironmentObject private var player: ListenPlayer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var translations: TranslationStore
    @Environment(\.appClock) private var clock

    @State private var path: [Destination] = []
    @State private var wordsProvider: (any AyahWordsProviding)? = AyahWordsProviderFactory.live()
    @State private var hadithProvider: (any HadithProviding)? = HadithProviderFactory.live()
    /// Stories and lessons. Hidden unless the content is reviewed or drafts are switched on (`StoriesGate`).
    @ObservedObject private var stories = StoriesStore.shared
    /// Ayahs due for review decide which card leads the screen.
    @ObservedObject private var progress = MemorizeProgressStore.shared
    @State private var showsDraftSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Small steps with the Quran, at your own pace.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 4)

                    startGroup
                    quranToolsGroup
                    libraryGroup
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .foregroundStyle(FSColor.text)
            .navigationTitle("Learn")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: Destination.self) { destination in
                screen(destination)
            }
            .task {
                // At most once a day; with drafts off this asks for headers only.
                await stories.refreshIfDue()
            }
            .sheet(isPresented: $showsDraftSettings) {
                NavigationStack {
                    StoriesDraftSettingsView(showsDone: true)
                }
            }
        }
    }

    // MARK: - Groups

    /// The path and Review. Someone new to Islam always starts on the path (plan N2);
    /// otherwise Review leads while ayahs are due, and the path leads the rest of the time.
    @ViewBuilder
    private var startGroup: some View {
        let dueCount = progress.dueForReview(now: clock.now()).count
        let leadsWithReview = LearnLayout.primary(newToIslam: settings.newToIslam, dueCount: dueCount) == .review
        groupHeader(.start)
        if leadsWithReview {
            reviewCard(isPrimary: true)
            startHereCard(isPrimary: false)
        } else {
            startHereCard(isPrimary: true)
            reviewCard(isPrimary: false)
        }
    }

    @ViewBuilder
    private var quranToolsGroup: some View {
        groupHeader(.quranTools)
        card(
            .memorize,
            symbol: "brain.head.profile",
            title: "Memorize",
            identifier: "learnOpenMemorize"
        ) {
            LearnCardLine(text: "New ayahs each day, then review")
        }
        card(
            .pronounce,
            symbol: PronounceCardModel.learn.symbol,
            title: PronounceCardModel.learn.title,
            identifier: PronounceCardModel.learn.identifier
        ) {
            LearnCardLine(text: PronounceCardModel.learn.caption)
        }
        card(
            .plan,
            symbol: "calendar",
            title: "Reading plan",
            identifier: "learnOpenPlan"
        ) {
            ReadingPlanSummary()
        }
        card(
            .words,
            symbol: "textformat.abc",
            title: "Common words",
            identifier: "learnOpenWords"
        ) {
            LearnCardLine(text: "The words you will meet most often")
        }
        card(
            .duas,
            symbol: "hands.sparkles",
            title: "Duas from the Quran",
            identifier: "learnOpenDuas"
        ) {
            LearnCardLine(text: LearnLayout.quranDuasCaption)
        }
        card(
            .prophets,
            symbol: "person.2",
            title: ProphetsManifest.title,
            identifier: "learnOpenProphets"
        ) {
            LearnCardLine(text: "The Quran's own telling")
        }
    }

    @ViewBuilder
    private var libraryGroup: some View {
        groupHeader(.library)
        card(
            .hadith,
            symbol: "book.closed",
            title: "Hadith",
            identifier: "learnOpenHadith"
        ) {
            LearnCardLine(text: "Sahih al-Bukhari and Sahih Muslim, from sunnah.com")
        }
        card(
            .adhkar,
            symbol: "moon.stars",
            title: "Duas and adhkar",
            identifier: "learnOpenAdhkar"
        ) {
            LearnCardLine(text: LearnLayout.adhkarCaption)
            HisnCardSubtitle(provider: hadithProvider)
        }
        if stories.isVisible {
            card(
                .stories,
                symbol: "text.book.closed",
                title: StoriesHomeView.title,
                identifier: "learnOpenStories"
            ) {
                LearnCardLine(
                    text: stories.document?.reviewed == true
                        ? "Prophets, companions, history and how-tos"
                        : "Draft. Not yet reviewed."
                )
            }
        }
    }

    private func groupHeader(_ group: LearnGroup) -> some View {
        Text(group.title)
            .fsSectionHeader()
            .padding(.horizontal, 4)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .accessibilityIdentifier("learnGroup-\(group.rawValue)")
    }

    // MARK: - Cards

    private func startHereCard(isPrimary: Bool) -> some View {
        card(
            .path,
            symbol: "figure.walk",
            title: "Start here",
            identifier: "learnOpenPath",
            isPrimary: isPrimary
        ) {
            LearnCardLine(text: "Short surahs in a gentle order")
        }
    }

    private func reviewCard(isPrimary: Bool) -> some View {
        card(
            .review,
            symbol: "arrow.triangle.2.circlepath",
            title: "Review",
            identifier: "learnOpenReview",
            isPrimary: isPrimary
        ) {
            LearnReviewSummary(now: clock.now())
        }
    }

    /// One card. The primary card is taller, with a filled icon, a larger title and an accent
    /// edge; every other card is a compact row.
    private func card<Detail: View>(
        _ destination: Destination,
        symbol: String,
        title: String,
        identifier: String,
        isPrimary: Bool = false,
        @ViewBuilder detail: () -> Detail
    ) -> some View {
        let radius = isPrimary ? FSRadius.large : FSRadius.medium
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return Button {
            path.append(destination)
        } label: {
            HStack(spacing: 14) {
                cardIcon(symbol, isPrimary: isPrimary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(isPrimary ? Font.title2.weight(.heavy) : Font.headline.weight(.bold))
                        .foregroundStyle(FSColor.text)
                    detail()
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: isPrimary ? "arrow.right.circle.fill" : "chevron.right")
                    .font(isPrimary ? Font.title2.weight(.semibold) : Font.footnote.weight(.bold))
                    .foregroundStyle(isPrimary ? FSColor.accent : FSColor.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, FSCardPadding.regular)
            .padding(.vertical, isPrimary ? FSCardPadding.roomy : FSCardPadding.compact)
            .frame(maxWidth: .infinity, minHeight: isPrimary ? 96 : 56, alignment: .leading)
            .fsCard(padding: 0, cornerRadius: radius)
            .overlay(shape.strokeBorder(FSColor.accent.opacity(isPrimary ? 1 : 0), lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func cardIcon(_ symbol: String, isPrimary: Bool) -> some View {
        if isPrimary {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .foregroundStyle(FSColor.onAccent)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous).fill(FSColor.accent))
                .accessibilityHidden(true)
        } else {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.accent)
                .frame(width: 32)
                .accessibilityHidden(true)
        }
    }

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
                CommonWordsView(data: data, provider: wordsProvider, onOpen: open, pauseRecitation: { player.pause() })
            case .plan:
                ReadingPlanView(data: data, onOpen: open)
            case .pronounce:
                PronounceHomeView(data: data, pauseRecitation: { player.pause() })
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

/// One quiet line under a Learn card title.
struct LearnCardLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The three titled groups on the Learn tab, in display order.
enum LearnGroup: String, CaseIterable, Identifiable {
    case start
    case quranTools
    case library

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: return "Start here"
        case .quranTools: return "Quran tools"
        case .library: return "Library"
        }
    }

    /// The cards in this group, in display order. Stories shows only when its gate allows.
    /// The first two of "Start here" swap when Review leads (`LearnLayout.primary`).
    var destinations: [LearnTabView.Destination] {
        switch self {
        case .start: return [.path, .review]
        case .quranTools: return [.memorize, .pronounce, .plan, .words, .duas, .prophets]
        case .library: return [.hadith, .adhkar, .stories]
        }
    }
}

/// The pure choices behind the Learn layout, kept apart so tests can check them.
enum LearnLayout {
    /// The lines that tell the two dua screens apart.
    static let quranDuasCaption = "Verses of dua from the Quran, with the meaning"
    static let adhkarCaption = "Daily remembrances from Hisn al-Muslim, through sunnah.com"

    /// The one large card at the top: the path for someone new to Islam and when nothing is
    /// due; Review while ayahs are due for review.
    static func primary(newToIslam: Bool, dueCount: Int) -> LearnTabView.Destination {
        if newToIslam || dueCount <= 0 {
            return .path
        }
        return .review
    }
}
