import SwiftUI

/// One review: recite the ayah from memory, peek at the stored text if needed, then mark
/// yourself: knew it, almost, or not yet (`HifzSchedule`). After an answer it moves to the next
/// ayah due today, or back when none is left. With a session length (from "Today: review") it
/// offers a stopping point once the length is reached; nothing is cut off and nothing ticks.
/// The Arabic is only ever the stored `ayah.displayText`; flagged words get a soft underline.
struct LearnReviewCard: View {
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.appClock) private var clock
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var progress = MemorizeProgressStore.shared

    @AppStorage(SurahReaderView.textSizeKey) private var textSize: Double = SurahReaderView.defaultTextSize

    @State private var current: AyahRef
    @State private var isPeeking = false
    @State private var answers = 0
    @State private var startedAt: Date?
    @State private var isAtStoppingPoint = false
    @State private var didOfferStop = false
    @State private var flagTarget: Ayah?

    /// The session length when the review was started from "Today: review". Nil reviews until done.
    private let length: HifzSessionLength?

    init(start: AyahRef, length: HifzSessionLength? = nil) {
        _current = State(initialValue: start)
        self.length = length
    }

    private var size: CGFloat {
        CGFloat(min(max(textSize, SurahReaderView.textSizeRange.lowerBound), SurahReaderView.textSizeRange.upperBound))
    }

    private var ayah: Ayah? {
        quran.ayahs(inSura: current.sura).first { $0.number == current.aya }
    }

    var body: some View {
        let reference = LearnReviewText.reference(current, suraName: quran.sura(current.sura)?.transliteratedName)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    MoreCaption(text: LearnReviewText.title)
                    Text(verbatim: reference)
                        .font(.largeTitle.weight(.heavy))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("reviewCardTitle")
                    Text("Recite it from memory")
                        .font(.headline)
                        .foregroundStyle(FSColor.secondary)
                }

                if isAtStoppingPoint {
                    stoppingPoint
                } else {
                    ayahPanel

                    answerButtons

                    Text(verbatim: HifzSchedule.explanation)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: answers)
        .onAppear {
            if startedAt == nil {
                startedAt = clock.now()
            }
        }
        .sheet(item: $flagTarget) { ayah in
            HifzFlagSheet(ref: ayah.ref, words: HifzWords(text: ayah.displayText), size: size, progress: progress)
        }
    }

    /// Shown once, when the chosen session length is reached and ayahs are still due.
    private var stoppingPoint: some View {
        let left = progress.dueForReview(now: clock.now()).count
        return VStack(alignment: .leading, spacing: 12) {
            Text("A good place to stop")
                .font(.title3.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("reviewStoppingPoint")
            Text(verbatim: left == 1 ? "1 ayah is still due. It will wait for you." : "\(left) ayahs are still due. They will wait for you.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HifzPrimaryButton(title: "Done for now", identifier: "reviewStop") {
                dismiss()
            }
            HifzQuietButton(title: "Keep going", symbol: "arrow.right", identifier: "reviewKeepGoing") {
                isAtStoppingPoint = false
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
    }

    // MARK: - Ayah

    private var ayahPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isPeeking, let ayah {
                HifzAyahText(
                    words: HifzWords(text: ayah.displayText),
                    size: size,
                    flagged: progress.flagged(for: ayah.ref)
                )
                .accessibilityIdentifier("reviewAyahText")
                .transition(.opacity)
                AyahAidsView(sura: ayah.sura, ayah: ayah.number, showsNotice: true)
                    .transition(.opacity)
                AyahAidsCredits()
            } else if isPeeking {
                Text("This ayah could not be found.")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "eye.slash")
                        .font(.title3.weight(.semibold))
                    Text("Ayah text hidden")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(FSColor.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(FSColor.emphasisFill)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Ayah text hidden"))
                .accessibilityIdentifier("reviewHidden")
            }

            HStack {
                Button {
                    isPeeking.toggle()
                } label: {
                    Label(isPeeking ? "Hide" : "Peek", systemImage: isPeeking ? "eye.slash" : "eye")
                        .font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(FSColor.panel))
                        .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityHint(Text("Shows or hides the ayah text"))
                .accessibilityIdentifier("reviewPeek")
                if isPeeking, let ayah {
                    HifzQuietButton(title: "Flag a word", symbol: "flag", identifier: "reviewFlag") {
                        flagTarget = ayah
                    }
                }
                Spacer(minLength: 4)
                AyahNumberMarker(number: current.aya)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .animation(motionEnabled ? .easeInOut(duration: 0.2) : nil, value: isPeeking)
    }

    // MARK: - Answers

    private var answerButtons: some View {
        HifzGradeButtons(identifiers: ["reviewPractice", "reviewAlmost", "reviewRemembered"]) { grade in
            answer(grade)
        }
    }

    private func answer(_ grade: HifzGrade) {
        let now = clock.now()
        let answered = current
        progress.recordGrade(answered, grade: grade, at: now)
        answers += 1
        guard let next = progress.dueForReview(now: now).first(where: { $0 != answered }) else {
            dismiss()
            return
        }
        // Covered before the ayah changes, so the next one is never drawn open.
        isPeeking = false
        current = next
        if let length, !didOfferStop,
           !length.allowsAnother(done: answers, startedAt: startedAt ?? now, now: now) {
            didOfferStop = true
            isAtStoppingPoint = true
        }
    }
}
