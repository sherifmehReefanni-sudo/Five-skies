import SwiftUI

/// A stored ayah with its word ranges (plan rule W2, `AyahWordSplitter`) as Unicode scalar
/// offsets. `text` is `Ayah.displayText`, exactly as the loaders give it; nothing here builds,
/// edits or re-joins it.
struct HifzWords: Equatable {
    let text: String
    /// Word 1 first. Offsets count Unicode scalars from the start of `text`.
    let offsets: [Range<Int>]

    init(text: String) {
        self.text = text
        let scalars = text.unicodeScalars
        var result: [Range<Int>] = []
        var cursor = scalars.startIndex
        var cursorOffset = 0
        for range in AyahWordSplitter.wordRanges(in: text) {
            cursorOffset += scalars.distance(from: cursor, to: range.lowerBound)
            let lower = cursorOffset
            cursorOffset += scalars.distance(from: range.lowerBound, to: range.upperBound)
            cursor = range.upperBound
            result.append(lower..<cursorOffset)
        }
        offsets = result
    }

    var count: Int { offsets.count }
}

/// Draws a stored ayah for Memorize. The string drawn is always the whole stored text. A hidden
/// word is covered in the drawing only: its ink is made clear and a soft block is painted over
/// its place, by attributes over the word's range (the same way the reader's follow along
/// colours the playing word). A flagged word gets a soft dotted underline. The text is never
/// cut, re-joined or changed, and no letter is ever hidden apart from its whole word.
struct HifzAyahText: View {
    let words: HifzWords
    let size: CGFloat
    /// Word indexes (0 based) to cover.
    var hidden: Set<Int> = []
    /// Word indexes (0 based) with a mistake note.
    var flagged: Set<Int> = []
    /// One word picked out, in the mistake notes sheet.
    var selected: Int? = nil

    var body: some View {
        Text(Self.attributed(words, hidden: hidden, flagged: flagged, selected: selected))
            .font(QuranPalette.arabicFont(size: size))
            .lineSpacing(size * 0.6)
            .foregroundStyle(FSColor.arabic)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, size * 0.2)
            .environment(\.layoutDirection, .rightToLeft)
            .quranSpeechLanguage("ar")
            .transaction { $0.animation = nil }
            .accessibilityLabel(spokenLabel)
    }

    /// VoiceOver must not read words the screen covers, so any covered word replaces the whole
    /// text with a count. Otherwise the stored text, in an Arabic voice.
    private var spokenLabel: Text {
        if hidden.isEmpty {
            return ArabicSpeech.text([.arabic(words.text)])
        }
        return Text(verbatim: HifzText.hiddenLabel(hidden: hidden.count, of: words.count))
    }

    /// The stored string as an AttributedString with drawing attributes on whole word ranges.
    static func attributed(_ words: HifzWords, hidden: Set<Int>, flagged: Set<Int>, selected: Int?) -> AttributedString {
        var attributed = AttributedString(words.text)
        if hidden.isEmpty, flagged.isEmpty, selected == nil {
            return attributed
        }
        let underline = Text.LineStyle(pattern: .dot, color: FSColor.accent)
        for (index, offsets) in words.offsets.enumerated() {
            let isHidden = hidden.contains(index)
            let isFlagged = flagged.contains(index)
            let isSelected = selected == index
            guard isHidden || isFlagged || isSelected else { continue }
            // A fresh view each time, so no index is ever used after a change.
            let scalars = attributed.unicodeScalars
            guard offsets.lowerBound >= 0, offsets.lowerBound < offsets.upperBound,
                  offsets.upperBound <= scalars.count
            else { continue }
            let lower = scalars.index(scalars.startIndex, offsetBy: offsets.lowerBound)
            let upper = scalars.index(scalars.startIndex, offsetBy: offsets.upperBound)
            if isHidden {
                attributed[lower..<upper].foregroundColor = Color.clear
                attributed[lower..<upper].backgroundColor = FSColor.emphasisFill
            } else if isSelected {
                attributed[lower..<upper].foregroundColor = FSColor.accent
                attributed[lower..<upper].backgroundColor = FSColor.accent.opacity(0.18)
            }
            if isFlagged {
                attributed[lower..<upper].underlineStyle = underline
            }
        }
        return attributed
    }
}

/// A thin progress ring, used per surah and on the progress card.
struct HifzRing: View {
    let fraction: Double
    var size: CGFloat = 30
    var lineWidth: CGFloat = 4

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        let clamped = min(1, max(0, fraction))
        return ZStack {
            Circle()
                .stroke(FSColor.hairline, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(clamped))
                .stroke(clamped >= 1 ? FSColor.done : FSColor.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(motionEnabled ? .easeOut(duration: 0.6) : nil, value: clamped)
            if clamped >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.36, weight: .heavy))
                    .foregroundStyle(FSColor.done)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The three self marks, side by side. "Knew it" is the filled one.
struct HifzGradeButtons: View {
    /// Identifiers for not yet, almost and knew it, in that order.
    let identifiers: [String]
    let onGrade: (HifzGrade) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(HifzGrade.allCases.enumerated()), id: \.element) { index, grade in
                let filled = grade == .knewIt
                Button {
                    onGrade(grade)
                } label: {
                    Text(grade.title)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(filled ? FSColor.onAccent : FSColor.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(filled ? FSColor.accent : FSColor.panel))
                        .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier(identifiers.indices.contains(index) ? identifiers[index] : "hifzGrade-\(grade.rawValue)")
            }
        }
    }
}

/// The one primary button of a Memorize step.
struct HifzPrimaryButton: View {
    let title: String
    var symbol: String? = nil
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .multilineTextAlignment(.center)
            }
            .font(.headline.weight(.heavy))
            .foregroundStyle(FSColor.onAccent)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(FSColor.accent))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// A quiet second choice under the primary button.
struct HifzQuietButton: View {
    let title: String
    var symbol: String? = nil
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(FSColor.accentSmallText)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// Mistake notes for one ayah: move to a word, flag it. Only the word's index is stored.
/// The ayah is drawn whole the whole time; the chosen word is only coloured.
struct HifzFlagSheet: View {
    let ref: AyahRef
    let words: HifzWords
    let size: CGFloat
    @ObservedObject var progress: MemorizeProgressStore

    @Environment(\.dismiss) private var dismiss
    @State private var selected = 0

    var body: some View {
        let flags = progress.flagged(for: ref)
        let count = words.count
        let index = min(max(selected, 0), max(count - 1, 0))
        let isFlagged = flags.contains(index)
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Move to a word you keep missing, then flag it. Flagged words get a soft underline next time.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if count > 0 {
                        HifzAyahText(words: words, size: size, flagged: flags, selected: index)
                            .padding(14)
                            .fsCard(padding: 0, cornerRadius: FSRadius.large)
                            .accessibilityIdentifier("hifzFlagText")

                        Text(verbatim: "Word \(index + 1) of \(count)")
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(FSColor.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .accessibilityIdentifier("hifzFlagPosition")

                        HStack(spacing: 10) {
                            moveButton(title: "Previous word", symbol: "arrow.right", enabled: index > 0, identifier: "hifzFlagPrevious") {
                                selected = index - 1
                            }
                            moveButton(title: "Next word", symbol: "arrow.left", enabled: index < count - 1, identifier: "hifzFlagNext") {
                                selected = index + 1
                            }
                        }

                        HifzPrimaryButton(
                            title: isFlagged ? "Remove the flag" : "Flag this word",
                            symbol: isFlagged ? "flag.slash" : "flag",
                            identifier: "hifzFlagToggle"
                        ) {
                            progress.toggleFlag(ref, word: index)
                        }

                        Text(verbatim: flags.count == 1 ? "1 word flagged in this ayah" : "\(flags.count) words flagged in this ayah")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        Text("Words cannot be picked in this ayah.")
                            .font(.headline)
                            .foregroundStyle(FSColor.text)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .navigationTitle("Mistake notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("hifzFlagDone")
                }
            }
        }
    }

    private func moveButton(
        title: String,
        symbol: String,
        enabled: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.text)
                .frame(maxWidth: .infinity, minHeight: 44)
                .fsCard(padding: 0, cornerRadius: FSRadius.medium)
                .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
    }
}
