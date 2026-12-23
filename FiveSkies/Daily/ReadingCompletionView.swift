import SwiftUI

/// The words of the completion card. Plain and neutral: what was finished, nothing more.
enum ReadingMomentText {
    static func title(_ moment: ReadingMoment, suraName: String?) -> String {
        switch moment {
        case .planFinished:
            return ReadingPlanText.finished
        case .surahFinished(let number):
            return "You finished \(suraName ?? "Surah \(number)")"
        }
    }

    static func detail(_ moment: ReadingMoment, ayahCount: Int?) -> String {
        switch moment {
        case .planFinished:
            return "All \(ReadingPlanMath.pageCount) pages, from the first to the last."
        case .surahFinished(let number):
            guard let ayahCount else { return "Surah \(number)" }
            return ayahCount == 1 ? "Surah \(number), 1 ayah" : "Surah \(number), \(ayahCount) ayahs"
        }
    }

    static let done = "Done"
    static let startAgain = "Start again"
}

/// A calm full screen card for a finished plan or surah. The ornament sits at the edges only:
/// a pointed arch line in Mihrab, tile strips in Iznik, and one rosette above the words.
/// With Reduce Motion or the still screenshot mode everything is simply in place.
struct ReadingCompletionView: View {
    let moment: ReadingMoment
    let suraName: String?
    let ayahCount: Int?
    /// Shown for a finished plan only.
    let onStartAgain: (() -> Void)?
    let onDone: () -> Void

    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var revealed = false

    // Written out because the private state above would make the memberwise init private.
    init(
        moment: ReadingMoment,
        suraName: String?,
        ayahCount: Int?,
        onStartAgain: (() -> Void)?,
        onDone: @escaping () -> Void
    ) {
        self.moment = moment
        self.suraName = suraName
        self.ayahCount = ayahCount
        self.onStartAgain = onStartAgain
        self.onDone = onDone
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)
                    FSRosette()
                        .stroke(FSColor.accent, lineWidth: 1.5)
                        .frame(width: 84, height: 84)
                        .rotationEffect(.degrees(motionEnabled && !revealed ? -20 : 0))
                        .opacity(motionEnabled && !revealed ? 0 : 1)
                        .accessibilityHidden(true)
                    Text(verbatim: ReadingMomentText.title(moment, suraName: suraName))
                        .fsDisplayFont(size: 38, relativeTo: .largeTitle)
                        .foregroundStyle(FSColor.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("readingMomentTitle")
                        .fsRise(revealed: revealed, delay: 0.15)
                    Text(verbatim: ReadingMomentText.detail(moment, ayahCount: ayahCount))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .fsRise(revealed: revealed, delay: 0.25)
                    VStack(spacing: 10) {
                        Button(action: onDone) {
                            Text(ReadingMomentText.done)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FSAccentButtonStyle())
                        .accessibilityIdentifier("readingMomentDone")
                        if moment == .planFinished, let onStartAgain {
                            Button(action: onStartAgain) {
                                Text(ReadingMomentText.startAgain)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FSColor.accentSmallText)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PressScaleButtonStyle())
                            .accessibilityIdentifier("readingMomentStartAgain")
                        }
                    }
                    .padding(.top, 10)
                    .fsRise(revealed: revealed, delay: 0.35)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 44)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .fsPageBehindStatusBar()
        .overlay(edgeOrnament.allowsHitTesting(false))
        .onAppear {
            if motionEnabled {
                withAnimation(.easeOut(duration: 0.9)) {
                    revealed = true
                }
            } else {
                revealed = true
            }
        }
        .accessibilityIdentifier("readingMoment")
    }

    /// Ornament at the edges, never behind the words.
    @ViewBuilder
    private var edgeOrnament: some View {
        if skin.isDark {
            FSPointedArch()
                .stroke(FSColor.accent.opacity(0.55), lineWidth: 1)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .accessibilityHidden(true)
        } else {
            VStack(spacing: 0) {
                FSTileStrip()
                Spacer(minLength: 0)
                FSTileStrip()
            }
            .accessibilityHidden(true)
        }
    }
}

/// Shows the waiting completion moment over the view it is put on, but only while that view
/// is on screen, so the card never opens over the reader in the middle of a page.
@MainActor
private struct ReadingMomentPresenter: ViewModifier {
    @ObservedObject private var reading: DailyReading
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    @State private var isOnScreen = false
    @State private var shown: ReadingMoment?

    /// False while the view has a sheet of its own open, which would block the card.
    private let isActive: Bool

    init(reading: DailyReading, isActive: Bool) {
        _reading = ObservedObject(wrappedValue: reading)
        self.isActive = isActive
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                isOnScreen = true
                showIfWaiting()
            }
            .onDisappear {
                isOnScreen = false
            }
            .onChange(of: reading.moment) { _, _ in
                showIfWaiting()
            }
            .onChange(of: isActive) { _, _ in
                showIfWaiting()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    showIfWaiting()
                }
            }
            .fullScreenCover(item: $shown, onDismiss: {
                reading.clearMoment()
            }, content: { moment in
                ReadingCompletionView(
                    moment: moment,
                    suraName: suraName(for: moment),
                    ayahCount: ayahCount(for: moment),
                    onStartAgain: {
                        reading.plans.startAgain(today: clock.now())
                        shown = nil
                    },
                    onDone: {
                        shown = nil
                    }
                )
            })
    }

    private func showIfWaiting() {
        guard isOnScreen, isActive, shown == nil else { return }
        guard let next = reading.freshMoment(now: clock.now()) else {
            if reading.moment != nil {
                reading.clearMoment()
            }
            return
        }
        shown = next
    }

    private func suraName(for moment: ReadingMoment) -> String? {
        guard case .surahFinished(let number) = moment else { return nil }
        return quran.sura(number)?.transliteratedName
    }

    private func ayahCount(for moment: ReadingMoment) -> Int? {
        guard case .surahFinished(let number) = moment else { return nil }
        return quran.sura(number)?.ayahCount
    }
}

extension View {
    /// Shows a finished plan or surah as a full screen card while this view is on screen.
    @MainActor
    func readingMoment(_ reading: DailyReading, isActive: Bool = true) -> some View {
        modifier(ReadingMomentPresenter(reading: reading, isActive: isActive))
    }
}
