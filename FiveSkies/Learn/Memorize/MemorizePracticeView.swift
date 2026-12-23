import SwiftUI

/// Free practice: one ayah at a time over a range, with the text exactly as stored.
/// The picker covers whole words step by step (`HifzHideLevel`); the cover is drawing only.
/// Three self marks, and a flag for a word that keeps slipping.
struct MemorizePracticeView: View {
    let sura: Sura
    let range: ClosedRange<Int>
    @ObservedObject var progress: MemorizeProgressStore

    @EnvironmentObject private var quran: QuranStore
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.appClock) private var clock

    @AppStorage(SurahReaderView.textSizeKey) private var textSize: Double = SurahReaderView.defaultTextSize

    @State private var position = 0
    @State private var mode: HifzHideLevel = .showAll
    @State private var isRevealed = false
    @State private var isPeeking = false
    @State private var flagTarget: Ayah?

    private var ayahs: [Ayah] {
        quran.ayahs(inSura: sura.number).filter { range.contains($0.number) }
    }

    private var refs: [AyahRef] {
        ayahs.map(\.ref)
    }

    private var size: CGFloat {
        CGFloat(min(max(textSize, SurahReaderView.textSizeRange.lowerBound), SurahReaderView.textSizeRange.upperBound))
    }

    var body: some View {
        let list = ayahs
        let index = min(max(position, 0), max(list.count - 1, 0))
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(count: list.count, index: index)

                VStack(alignment: .leading, spacing: 4) {
                    MoreCaption(text: "Words shown")
                    Picker("Words shown", selection: $mode) {
                        ForEach(HifzHideLevel.allCases) { level in
                            Text(level.title)
                                .tag(level)
                                .accessibilityLabel(Text(level.detail))
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("memorizeMode")
                }

                if list.indices.contains(index) {
                    let ayah = list[index]
                    ayahCard(ayah)
                    controls(ayah: ayah, index: index, count: list.count)
                    AyahAidsNotice()
                    AyahAidsCredits()
                } else {
                    Text("These ayahs could not be found.")
                        .font(.headline)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .moreGlass(.dark, cornerRadius: FSRadius.large)
                }

                summary
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: position) { _, _ in
            resetReveal()
        }
        .onChange(of: mode) { _, _ in
            resetReveal()
        }
        .sheet(item: $flagTarget) { ayah in
            HifzFlagSheet(ref: ayah.ref, words: HifzWords(text: ayah.displayText), size: size, progress: progress)
        }
    }

    private func resetReveal() {
        isRevealed = false
        isPeeking = false
    }

    // MARK: - Header

    private func header(count: Int, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            MoreCaption(text: "Memorize")
            Text(verbatim: sura.transliteratedName)
                .font(.largeTitle.weight(.heavy))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("memorizePracticeTitle")
            if count > 0, ayahs.indices.contains(index) {
                Text(verbatim: "Ayah \(ayahs[index].number) · \(index + 1) of \(count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityIdentifier("memorizePosition")
            }
        }
    }

    // MARK: - Ayah card

    private var isShowingText: Bool {
        mode == .showAll || isRevealed || isPeeking
    }

    private func ayahCard(_ ayah: Ayah) -> some View {
        // Ayah 1 of most suras is practised without the basmala, as the reader shows it.
        let words = HifzWords(text: ayah.displayText)
        let showing = isShowingText
        let hidden: Set<Int> = showing ? [] : mode.hiddenWords(wordCount: words.count)
        // An ayah the splitter finds no words in is covered whole instead.
        let coversWhole = !showing && words.count == 0
        return VStack(alignment: .leading, spacing: 12) {
            HifzAyahText(words: words, size: size, hidden: hidden, flagged: progress.flagged(for: ayah.ref))
                .opacity(coversWhole ? 0 : 1)
                .accessibilityHidden(coversWhole)
                .overlay {
                    if coversWhole {
                        hiddenPanel
                    }
                }
                .animation(motionEnabled ? .easeInOut(duration: 0.2) : nil, value: showing)

            // FABLE R1: the aids under the ayah, hidden with it while the user recalls.
            AyahAidsView(sura: ayah.sura, ayah: ayah.number)
                .opacity(showing ? 1 : 0)
                .accessibilityHidden(!showing)

            if !showing {
                Text(verbatim: mode.detail)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityIdentifier("memorizeHidden")
            }

            HStack(spacing: 8) {
                if mode != .showAll {
                    Button {
                        isRevealed.toggle()
                    } label: {
                        Label(isRevealed ? "Hide" : "Reveal", systemImage: isRevealed ? "eye.slash" : "eye")
                            .font(.subheadline.weight(.heavy))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(FSColor.panel))
                            .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityHint(Text("Shows or hides the ayah text"))
                    .accessibilityIdentifier("memorizeReveal")
                }
                // The flag sheet draws the whole ayah, so it waits until the words are shown.
                if showing {
                    Button {
                        flagTarget = ayah
                    } label: {
                        Image(systemName: progress.flagged(for: ayah.ref).isEmpty ? "flag" : "flag.fill")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel(Text("Flag a word you keep missing"))
                    .accessibilityIdentifier("memorizeFlag")
                }
                statusChip(for: ayah.ref)
                Spacer(minLength: 4)
                AyahNumberMarker(number: ayah.number)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous))
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 40, perform: {}, onPressingChanged: { pressing in
            // Peeks while held; a very long minimum keeps it pressed until the finger lifts.
            guard mode != .showAll else { return }
            isPeeking = pressing
        })
        .accessibilityIdentifier("memorizeAyah")
    }

    private var hiddenPanel: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(FSColor.emphasisFill)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Ayah text hidden"))
    }

    @ViewBuilder
    private func statusChip(for ref: AyahRef) -> some View {
        switch progress.status(for: ref) {
        case .known:
            Text("Known")
                .font(.caption.weight(.heavy))
                .foregroundStyle(MorePalette.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(MorePalette.mint))
        case .learning:
            Text("Learning")
                .font(.caption.weight(.heavy))
                .foregroundStyle(MorePalette.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(MorePalette.goldLight))
        case .none:
            EmptyView()
        }
    }

    // MARK: - Controls

    private func controls(ayah: Ayah, index: Int, count: Int) -> some View {
        VStack(spacing: 10) {
            HifzGradeButtons(identifiers: ["memorizeLearning", "memorizeAlmost", "memorizeKnown"]) { grade in
                mark(ayah, grade: grade, index: index, count: count)
            }
            HStack(spacing: 10) {
                stepButton(title: "Previous", symbol: "chevron.left", identifier: "memorizePrevious", enabled: index > 0) {
                    position = index - 1
                }
                stepButton(title: "Next", symbol: "chevron.right", identifier: "memorizeNext", enabled: index < count - 1) {
                    position = index + 1
                }
            }
        }
    }

    /// "Knew it" marks the ayah known (first review tomorrow); the other two keep it as learning.
    /// "Not yet" stays on the ayah so it can be tried again.
    private func mark(_ ayah: Ayah, grade: HifzGrade, index: Int, count: Int) {
        progress.recordGrade(ayah.ref, grade: grade, at: clock.now())
        if grade != .notYet, index < count - 1 {
            position = index + 1
        } else {
            resetReveal()
        }
    }

    private func stepButton(
        title: String,
        symbol: String,
        identifier: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .moreGlass(.light, cornerRadius: FSRadius.medium)
                .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Summary

    private var summary: some View {
        let total = refs.count
        let known = progress.knownCount(in: refs)
        return VStack(alignment: .leading, spacing: 8) {
            MoreCaption(text: "Progress")
            Text(verbatim: "\(known) of \(total) marked known")
                .font(.headline.weight(.heavy))
                .accessibilityIdentifier("memorizeSummary")
            ProgressView(value: Double(known), total: Double(max(total, 1)))
                .tint(MorePalette.mint)
                .accessibilityHidden(true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .accessibilityElement(children: .combine)
    }
}
