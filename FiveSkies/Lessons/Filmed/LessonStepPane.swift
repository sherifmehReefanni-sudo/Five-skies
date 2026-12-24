import SwiftUI

/// What to do and what to say at one step, under the film.
struct LessonStepPane: View {
    let step: LessonStep
    let content: LessonContent
    let person: LessonPerson
    /// How often each line was said.
    let said: [Int]
    let say: (Int) -> Void

    static let transliterationKey = "lessons.showsTransliteration"
    static let translationKey = "lessons.showsTranslation"

    @AppStorage(LessonStepPane.transliterationKey) private var showsTransliteration = true
    @AppStorage(LessonStepPane.translationKey) private var showsTranslation = true

    var body: some View {
        let lines = content.lines(of: step)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if StoriesGate.showsDraftBanner(reviewed: content.reviewed) {
                    Text(StoriesGate.draftBanner)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(LessonInk.warm)
                        .padding(.bottom, 8)
                        .accessibilityIdentifier("lessonDraft")
                }
                Text(verbatim: step.title)
                    .fsDisplayFont(size: 27, relativeTo: .title)
                    .foregroundStyle(LessonInk.cream)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("lessonStepTitle")
                Text(verbatim: step.subtitle)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(LessonInk.warm)
                points(step.points)
                    .padding(.top, 10)
                if !lines.isEmpty {
                    whatToSay(lines)
                        .padding(.top, 18)
                }
                if let known = step.goodToKnow, !known.isEmpty {
                    heading("Good to know", size: 17)
                        .padding(.top, 18)
                    points(known)
                        .padding(.top, 8)
                }
                if person == .female, let women = step.women {
                    note(women)
                }
                if let scholars = step.scholars {
                    note(scholars)
                }
                sources(lines)
                    .padding(.top, 16)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
        .accessibilityIdentifier("lessonPane")
    }

    private func heading(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .fsDisplayFont(size: size, relativeTo: .title3)
            .foregroundStyle(LessonInk.cream)
            .accessibilityAddTraits(.isHeader)
    }

    private func points(_ texts: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\u{2022}")
                        .foregroundStyle(LessonInk.warm)
                        .accessibilityHidden(true)
                    Text(verbatim: text)
                        .foregroundStyle(LessonInk.body)
                }
                .font(.body)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: content.teacherNote.map { "\(text) \($0)" } ?? text)
            .font(.subheadline)
            .foregroundStyle(LessonInk.note)
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                LessonInk.noteLine.frame(width: 3)
            }
            .padding(.top, 14)
    }

    // MARK: - What to say

    private func whatToSay(_ lines: [LessonLine]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("What to say", size: 20)
            StoriesFlowLayout(spacing: 8) {
                LessonToggle(title: "Transliteration", identifier: "lessonShowsTransliteration", isOn: $showsTransliteration)
                LessonToggle(title: "Translation", identifier: "lessonShowsTranslation", isOn: $showsTranslation)
            }
            .padding(.top, 8)
            Text("Tap the words each time you say them.")
                .font(.subheadline)
                .foregroundStyle(LessonInk.quiet)
                .padding(.top, 8)
                .padding(.bottom, 12)
            VStack(spacing: 10) {
                if let first = step.passage?.start {
                    LessonAidsNote(ref: first, showsTransliteration: showsTransliteration, showsTranslation: showsTranslation)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    card(index, line)
                        .accessibilityIdentifier("lessonLine-\(index)")
                }
            }
        }
    }

    @ViewBuilder
    private func card(_ index: Int, _ line: LessonLine) -> some View {
        switch line {
        case .ayah(let ref):
            LessonAyahCard(
                ref: ref, isSaid: count(index) > 0,
                showsTransliteration: showsTransliteration, showsTranslation: showsTranslation
            ) {
                say(index)
            }
        case .word(let word):
            LessonWordCard(
                word: word, said: count(index),
                showsTransliteration: showsTransliteration, showsTranslation: showsTranslation
            ) {
                say(index)
            }
        }
    }

    private func count(_ index: Int) -> Int {
        said.indices.contains(index) ? said[index] : 0
    }

    // MARK: - Sources

    private func sources(_ lines: [LessonLine]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "Sources: \(step.sources)")
            let words = wordSources(lines)
            if !words.isEmpty {
                Text(verbatim: "Words: \(words.joined(separator: "; "))")
            }
            if step.passage != nil {
                LessonQuranCredit(showsTransliteration: showsTransliteration, showsTranslation: showsTranslation)
            }
        }
        .font(.footnote)
        .foregroundStyle(LessonInk.source)
    }

    /// Each source once, in the order the words come.
    private func wordSources(_ lines: [LessonLine]) -> [String] {
        var seen: [String] = []
        for case .word(let word) in lines where !seen.contains(word.source) {
            seen.append(word.source)
        }
        return seen
    }
}

/// A pill that turns one line of the words on or off.
private struct LessonToggle: View {
    let title: String
    let identifier: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? LessonInk.onGold : LessonInk.body)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(isOn ? LessonInk.gold : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(LessonInk.gold.opacity(isOn ? 0 : 0.4), lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// One thing to say, with a bead for each time. A tap counts one.
private struct LessonWordCard: View {
    let word: LessonWord
    let said: Int
    let showsTransliteration: Bool
    let showsTranslation: Bool
    let say: () -> Void

    private let arabicSize: CGFloat = 29

    var body: some View {
        Button(action: say) {
            VStack(alignment: .leading, spacing: 4) {
                LessonArabic(text: word.arabic, size: arabicSize)
                if showsTransliteration {
                    LessonTransliteration(text: word.transliteration)
                }
                if showsTranslation {
                    LessonTranslation(text: word.translation)
                }
                if word.count > 1 {
                    HStack(spacing: 9) {
                        ForEach(0..<word.count, id: \.self) { index in
                            Circle()
                                .fill(index < said ? LessonInk.gold : LessonInk.cream.opacity(0.3))
                                .frame(width: 13, height: 13)
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .buttonStyle(LessonCardStyle(isSaid: said >= word.count))
        .accessibilityLabel(ArabicSpeech.text(spoken))
        .accessibilityValue(Text(verbatim: word.count > 1 ? "Said \(said) of \(word.count) times" : said > 0 ? "Said" : "Not said yet"))
        .accessibilityHint("Double tap each time you say it")
    }

    private var spoken: [ArabicSpeech.Part] {
        var parts: [ArabicSpeech.Part] = [.arabic(word.arabic)]
        if showsTransliteration { parts.append(.plain(word.transliteration)) }
        if showsTranslation { parts.append(.plain(word.translation)) }
        return parts
    }
}

/// One ayah to say: the app's own text, whole, with the meaning and transliteration that are on this
/// phone. The opening line of a surah stands on its own above its first ayah, as in the reader.
private struct LessonAyahCard: View {
    let ref: AyahRef
    let isSaid: Bool
    let showsTransliteration: Bool
    let showsTranslation: Bool
    let say: () -> Void

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var translations: TranslationStore
    private let arabicSize: CGFloat = 29

    private static let opening = AyahRef(sura: 1, aya: 1)

    var body: some View {
        if let ayah = quran.data?.ayah(ref) {
            Button(action: say) {
                VStack(alignment: .leading, spacing: 4) {
                    if let basmala = ayah.basmala {
                        LessonArabic(text: basmala, size: arabicSize)
                        aids(Self.opening)
                    }
                    LessonArabic(text: ayah.displayText, size: arabicSize)
                    aids(ref)
                }
            }
            .buttonStyle(LessonCardStyle(isSaid: isSaid))
            .accessibilityLabel(ArabicSpeech.text(spoken(ayah)))
            .accessibilityValue(Text(verbatim: isSaid ? "Said" : "Not said yet"))
            .accessibilityHint("Double tap when you say it")
        }
    }

    @ViewBuilder
    private func aids(_ ref: AyahRef) -> some View {
        if let line = transliteration(ref) {
            LessonTransliteration(text: line)
        }
        if let line = translation(ref) {
            LessonTranslation(text: line)
        }
    }

    private func transliteration(_ ref: AyahRef) -> String? {
        showsTransliteration ? translations.transliteration(for: ref.sura, aya: ref.aya) : nil
    }

    private func translation(_ ref: AyahRef) -> String? {
        showsTranslation ? translations.text(for: ref.sura, aya: ref.aya) : nil
    }

    private func spoken(_ ayah: Ayah) -> [ArabicSpeech.Part] {
        var parts: [ArabicSpeech.Part] = []
        func add(_ arabic: String, _ ref: AyahRef) {
            parts.append(.arabic(arabic))
            for line in [transliteration(ref), translation(ref)] {
                if let line { parts.append(.plain(line)) }
            }
        }
        if let basmala = ayah.basmala { add(basmala, Self.opening) }
        add(ayah.displayText, ref)
        return parts
    }
}

/// Says why an ayah has no meaning or transliteration under it, once above the passage.
private struct LessonAidsNote: View {
    let ref: AyahRef
    let showsTransliteration: Bool
    let showsTranslation: Bool

    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var readerShowsTranslation: Bool = ReadingPreferences.defaultShowsTranslation

    var body: some View {
        let lacksTransliteration = showsTransliteration && translations.transliteration(for: ref.sura, aya: ref.aya) == nil
        let lacksTranslation = showsTranslation && translations.text(for: ref.sura, aya: ref.aya) == nil
        if lacksTransliteration || lacksTranslation {
            if !translations.isConnected {
                line("The meaning and transliteration show here once they are on this phone.")
            } else if (lacksTransliteration && !translations.showsTransliteration) || (lacksTranslation && !readerShowsTranslation) {
                line("To see the meaning and transliteration here, turn them on in the reader, under Aa.")
            } else {
                AyahAidsNotice()
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.footnote)
            .foregroundStyle(LessonInk.quiet)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("lessonAidsNote")
    }
}

/// The credit for the meaning and transliteration under the ayahs, as everywhere in the app.
struct LessonQuranCredit: View {
    let showsTransliteration: Bool
    let showsTranslation: Bool

    @EnvironmentObject private var translations: TranslationStore

    var body: some View {
        if showsTransliteration, let line = translations.transliterationAttribution {
            Text(verbatim: line)
        }
        if showsTranslation, let summary = translations.loaded?.summary {
            Text(verbatim: TranslationText.attribution(name: summary.name, authorName: summary.authorName))
        }
    }
}

/// Arabic from the content or from the Quran store, drawn exactly as it is stored. The font grows with
/// the text size by itself, so `size` is the size at the standard setting.
struct LessonArabic: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: text)
            .font(QuranPalette.arabicFont(size: size))
            .lineSpacing(size * 0.5)
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, size * 0.15)
            .environment(\.layoutDirection, .rightToLeft)
            .quranSpeechLanguage("ar")
            // The longest word of the prayer still fits on the smallest phone, so none is ever broken.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}

struct LessonTransliteration: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.body.weight(.semibold))
            .foregroundStyle(LessonInk.warm)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct LessonTranslation: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.callout)
            .foregroundStyle(LessonInk.body)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The dark card the words stand on. It warms up when they were said.
struct LessonCardStyle: ButtonStyle {
    let isSaid: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        PressScaleLabel(
            label: configuration.label
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    ZStack {
                        shape.fill(LessonInk.card)
                        shape.fill(LessonInk.said).opacity(isSaid ? 1 : 0)
                    }
                    .animation(.easeOut(duration: 0.4), value: isSaid)
                }
                .contentShape(shape),
            isPressed: configuration.isPressed,
            pressedScale: 0.98
        )
    }
}
