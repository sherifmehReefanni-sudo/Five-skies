import SwiftUI

/// The Start here path: one card per surah, with how much of it is known.
/// "Learn" hands the surah to the lead, who opens the reader in the Memorize preset.
/// "Read" opens the reader at ayah 1. Pushed inside the Learn tab's NavigationStack.
@MainActor
struct StartHereView: View {
    let data: QuranData
    let onLearn: (Int) -> Void
    let onOpen: (QuranReaderTarget) -> Void

    @ObservedObject private var progress: MemorizeProgressStore
    /// Reads the two notes on this screen aloud in English (FiveSkies/Narration).
    @ObservedObject private var narration: NarrationPlayer

    static let intro = "Short surahs in a gentle order, starting with Al-Faatiha."

    init(data: QuranData, onLearn: @escaping (Int) -> Void, onOpen: @escaping (QuranReaderTarget) -> Void) {
        self.data = data
        self.onLearn = onLearn
        self.onOpen = onOpen
        _progress = ObservedObject(wrappedValue: MemorizeProgressStore.shared)
        _narration = ObservedObject(wrappedValue: NarrationPlayer.shared)
    }

    var body: some View {
        let steps = makeSteps()
        let nextSura = StartHerePath.nextStep(known: Set(steps.filter(\.isComplete).map(\.sura.number)), path: steps.map(\.sura.number))
        let spokenID = narration.currentSegmentID(for: ListenMoreText.startHereSource)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Start here", identifier: "startHereTitle")
                Text(Self.intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .narrationHighlight(spokenID == ListenMoreText.startHereIntroID)
                    .padding(.bottom, 4)

                // Reads the line above and the teacher note at the end. Never the surahs.
                ListenMoreButton(
                    title: "Listen",
                    identifier: "listen-startHere",
                    source: ListenMoreText.startHereSource,
                    segments: ListenMoreText.startHereSegments(intro: Self.intro)
                )

                if nextSura == nil, !steps.isEmpty {
                    Label("You know every surah on this path. Well done.", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.mint)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("pathAllKnown")
                }

                ForEach(steps) { step in
                    StartHereStepCard(
                        step: step,
                        isNext: step.sura.number == nextSura,
                        onLearn: { onLearn(step.sura.number) },
                        onRead: { onOpen(QuranReaderTarget(sura: step.sura.number, aya: 1)) }
                    )
                }

                Text(StartHerePath.teacherNote)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .narrationHighlight(spokenID == ListenMoreText.startHereTeacherNoteID)
                    .padding(.top, 4)
                    .accessibilityIdentifier("pathTeacherNote")
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("startHere")
    }

    private func makeSteps() -> [StartHereStep] {
        var steps: [StartHereStep] = []
        for (offset, number) in StartHerePath.surahs(in: data).enumerated() {
            guard let sura = data.sura(number) else { continue }
            let known = progress.knownCount(in: StartHerePath.refs(sura: number, ayahCount: sura.ayahCount))
            steps.append(StartHereStep(position: offset + 1, sura: sura, known: known))
        }
        return steps
    }
}

/// One step on the path, worked out from the store and the Quran data.
private struct StartHereStep: Identifiable {
    let position: Int
    let sura: Sura
    let known: Int

    var id: Int { sura.number }

    var isComplete: Bool {
        StartHerePath.isComplete(known: known, ayahCount: sura.ayahCount)
    }
}

private struct StartHereStepCard: View {
    let step: StartHereStep
    let isNext: Bool
    let onLearn: () -> Void
    let onRead: () -> Void

    var body: some View {
        let name = step.sura.transliteratedName
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Text(verbatim: String(step.position))
                    .font(.headline.weight(.black))
                    .monospacedDigit()
                    .foregroundStyle(isNext ? MorePalette.ink : FSColor.text)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle().fill(isNext ? AnyShapeStyle(MorePalette.goldGradient) : AnyShapeStyle(FSColor.panel))
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(verbatim: name)
                            .font(.headline.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if isNext {
                            Text("Next")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(MorePalette.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(MorePalette.goldGradient))
                                .accessibilityIdentifier("pathNext-\(step.sura.number)")
                        }
                        Spacer(minLength: 4)
                        if step.isComplete {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.title3)
                                .foregroundStyle(FSColor.accentSmallText)
                                .accessibilityLabel("All known")
                                .accessibilityIdentifier("pathSeal-\(step.sura.number)")
                        }
                    }
                    Text(verbatim: "\(step.sura.englishName) · \(step.sura.ayahCount) ayahs")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                    Text(verbatim: StartHerePath.progressText(known: step.known, ayahCount: step.sura.ayahCount))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(step.known > 0 ? MorePalette.mint : FSColor.secondary)
                        .accessibilityIdentifier("pathProgress-\(step.sura.number)")
                }
            }

            HStack(spacing: 8) {
                Button(action: onLearn) {
                    Label("Learn", systemImage: "graduationcap")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(StartHereButtonFill(filled: true))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Learn \(name)"))
                .accessibilityIdentifier("pathLearn-\(step.sura.number)")

                Button(action: onRead) {
                    Label("Read", systemImage: "book")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(StartHereButtonFill(filled: false))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Read \(name)"))
                .accessibilityIdentifier("pathRead-\(step.sura.number)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(isNext ? .dark : .light, cornerRadius: FSRadius.large)
        .overlay(
            RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
                .strokeBorder(isNext ? MorePalette.gold.opacity(0.8) : Color.clear, lineWidth: 1.5)
                .allowsHitTesting(false)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pathStep-\(step.sura.number)")
    }
}

private struct StartHereButtonFill: View {
    let filled: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if filled {
            shape.fill(MorePalette.goldGradient)
        } else {
            shape.fill(FSColor.panel)
                .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        }
    }
}
