import SwiftUI
import UIKit

/// The hands-on ayah lesson: Al-Faatiha ayah by ayah, each with its last word waiting. Fills the space
/// it is given, inside the dark opening of a lantern. The text comes from `QuranStore` and is never changed.
struct FinishAyahLessonView: View {
    private let progress: (Double) -> Void
    private let finish: () -> Void

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation
    @Environment(\.motionEnabled) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var isPrepared = false
    @State private var surahName = ""
    @State private var surah: [HifzWords] = []
    @State private var rounds: [FinishAyahRound] = []
    @State private var index = 0
    @State private var isPlaced = false
    @State private var flight: FlyingWord.Flight?
    /// In the lesson's own space: the waiting place, and the middle of each choice.
    @State private var gap: CGRect?
    @State private var choicePlaces: [Int: CGPoint] = [:]
    @State private var shakes: [Int: CGFloat] = [:]
    @State private var misses = 0
    @State private var wasWrong = false
    @AccessibilityFocusState private var titleFocused: Bool

    private static let space = "finishAyahLesson"
    private static let choiceSize: CGFloat = 27

    init(progress: @escaping (Double) -> Void, finish: @escaping () -> Void) {
        self.progress = progress
        self.finish = finish
    }

    var body: some View {
        ZStack {
            switch quran.state {
            case .loading:
                ProgressView()
                    .tint(HandsOnInk.gold)
                    .accessibilityLabel(Text("Opening the Quran"))
            case .failed:
                HandsOnWords(title: FinishAyahText.loadFailed, detail: FinishAyahText.loadFailedDetail, focus: $titleFocused)
            case .loaded(let data):
                page
                    .onAppear { prepare(data) }
            }
            if let flight {
                FlyingWord(flight: flight, arrived: place)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(.named(Self.space))
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.success, trigger: isPlaced) { _, isNow in isNow }
        .sensoryFeedback(.impact(weight: .light), trigger: misses)
    }

    private func prepare(_ data: QuranData) {
        guard !isPrepared else { return }
        isPrepared = true
        let ayahs = data.ayahs(inSura: FinishAyahLesson.sura)
        var generator = SystemRandomNumberGenerator()
        surahName = data.sura(FinishAyahLesson.sura)?.transliteratedName ?? ""
        surah = ayahs.map { HifzWords(text: $0.displayText) }
        rounds = FinishAyahLesson.rounds(ayahs: ayahs, using: &generator)
    }

    /// Everything on one page that scrolls only when it does not fit.
    private var page: some View {
        GeometryReader { proxy in
            ScrollView {
                Group {
                    if rounds.isEmpty {
                        if isPrepared {
                            HandsOnWords(title: FinishAyahText.loadFailed, detail: FinishAyahText.loadFailedDetail, focus: $titleFocused)
                        }
                    } else if index < rounds.count {
                        ayahPage(rounds[index])
                    } else {
                        wholeSurah
                    }
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // The next ayah starts at the top of the page.
            .id(index)
        }
    }

    // MARK: - One ayah

    private func ayahPage(_ round: FinishAyahRound) -> some View {
        VStack(spacing: 0) {
            AyahNiche(isLit: isPlaced) {
                FinishAyahTextView(
                    words: round.words,
                    size: Self.size(for: round.words),
                    mark: isPlaced ? .placed(round.hidden) : .hidden(round.hidden),
                    isLit: isPlaced,
                    space: Self.space,
                    onGap: { gap = $0 }
                )
                .accessibilityIdentifier("finishAyahText")
            }
            .frame(maxHeight: typeSize.isAccessibilitySize ? .infinity : 440)
            .padding(.horizontal, 8)
            .padding(.top, 20)
            .frame(maxHeight: .infinity)
            HandsOnWords(title: title, detail: detail(round), focus: $titleFocused)
                .padding(.top, 16)
            answers(round)
                .frame(maxWidth: .infinity, minHeight: 68)
                .padding(.horizontal, 10)
                .padding(.top, 14)
                .padding(.bottom, 24)
        }
    }

    private var title: String {
        if isPlaced { return FinishAyahText.right }
        return wasWrong ? FinishAyahText.wrong : FinishAyahText.question
    }

    private func detail(_ round: FinishAyahRound) -> String {
        if isPlaced { return FinishAyahText.rightDetail }
        if wasWrong { return FinishAyahText.wrongDetail }
        return FinishAyahText.place(surah: surahName, ayah: round.ayah, of: surah.count)
    }

    /// A long ayah is drawn smaller so it stays on a few lines. Points at the standard text size.
    private static func size(for words: HifzWords) -> CGFloat {
        words.count > 6 ? 26 : 30
    }

    @ViewBuilder
    private func answers(_ round: FinishAyahRound) -> some View {
        if isPlaced {
            HandsOnButton(
                title: FinishAyahText.next(isLast: index == rounds.count - 1),
                identifier: "finishAyahNext",
                action: goOn
            )
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { choices(round) }
                VStack(spacing: 10) { choices(round) }
            }
        }
    }

    private func choices(_ round: FinishAyahRound) -> some View {
        let space = Self.space
        return ForEach(round.choices) { choice in
            Button {
                choose(choice, in: round)
            } label: {
                Text(verbatim: choice.word)
                    .font(QuranPalette.arabicFont(size: Self.choiceSize))
                    .foregroundStyle(HandsOnInk.onLight)
                    .fixedSize()
                    .quranSpeechLanguage("ar")
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 66, minHeight: 66)
                    .background(HandsOnInk.cream, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.93))
            .onGeometryChange(for: CGPoint.self) { [space] proxy in
                let frame = proxy.frame(in: .named(space))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { middle in
                choicePlaces[choice.id] = middle
            }
            .modifier(GentleShake(turns: shakes[choice.id] ?? 0))
            // The word left its button; the copy on its way is the one to look at.
            .opacity(flight != nil && choice.isRight ? 0 : 1)
            .accessibilityLabel(ArabicSpeech.text([.arabic(choice.word)]))
            .accessibilityIdentifier("finishAyahChoice-\(choice.id)")
        }
    }

    private func choose(_ choice: FinishAyahRound.Choice, in round: FinishAyahRound) {
        guard !isPlaced, flight == nil else { return }
        guard choice.isRight else {
            wasWrong = true
            misses += 1
            withAnimation(motion ? .linear(duration: 0.34) : nil) {
                shakes[choice.id, default: 0] += 1
            }
            UIAccessibility.post(notification: .announcement, argument: FinishAyahText.wrong)
            return
        }
        guard motion, let gap, let start = choicePlaces[choice.id] else {
            place()
            return
        }
        let size = Self.size(for: round.words)
        flight = FlyingWord.Flight(
            word: choice.word, from: start, to: CGPoint(x: gap.midX, y: gap.midY),
            size: size, startScale: Self.choiceSize / size)
    }

    /// The copy goes and the stored word gets its ink, in one change.
    private func place() {
        guard !isPlaced, index < rounds.count else { return }
        flight = nil
        isPlaced = true
        titleFocused = true
        progress(FinishAyahLesson.progress(finished: index + 1, of: rounds.count))
    }

    private func goOn() {
        guard isPlaced else { return }
        gap = nil
        choicePlaces = [:]
        shakes = [:]
        isPlaced = false
        wasWrong = false
        index += 1
        titleFocused = true
        if index == rounds.count {
            progress(1)
        }
    }

    // MARK: - The whole surah

    private var wholeSurah: some View {
        VStack(spacing: 18) {
            HandsOnWords(
                title: FinishAyahText.whole(surah: surahName),
                detail: FinishAyahText.wholeDetail,
                focus: $titleFocused
            )
            .padding(.horizontal, 16)
            AyahNiche(isLit: true) {
                VStack(spacing: 4) {
                    ForEach(surah.indices, id: \.self) { place in
                        FinishAyahTextView(words: surah[place], size: 25, isLit: true)
                        aids(place + 1)
                        number(place + 1)
                    }
                }
            }
            .padding(.horizontal, 8)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("finishAyahWhole")
            VStack(spacing: 6) {
                AyahAidsNotice()
                LessonQuranCredit(showsTransliteration: translations.showsTransliteration, showsTranslation: showsTranslation)
                    .font(.caption)
                    .foregroundStyle(LessonInk.quiet)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            HandsOnButton(title: "Finish", identifier: "finishAyahDone", action: finish)
        }
        .padding(.top, 36)
        .padding(.bottom, 28)
    }

    /// The transliteration and meaning on this phone, under the whole ayah, as everywhere else.
    @ViewBuilder
    private func aids(_ ayah: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let line = translations.transliteration(for: FinishAyahLesson.sura, aya: ayah) {
                LessonTransliteration(text: line)
            }
            if showsTranslation, let line = translations.text(for: FinishAyahLesson.sura, aya: ayah) {
                LessonTranslation(text: line)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The niche is narrow.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// The ayah's number, on its own line under the text and apart from it.
    private func number(_ value: Int) -> some View {
        Text(verbatim: String(value))
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(HandsOnInk.gold)
            .padding(.bottom, 6)
            .accessibilityHidden(true)
    }
}
