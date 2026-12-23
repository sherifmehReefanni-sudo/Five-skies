import SwiftUI

/// Builds the progress numbers from the bundled Quran data and the one memorize store.
enum HifzProgressBuilder {
    @MainActor
    static func summary(
        data: QuranData,
        progress: MemorizeProgressStore,
        now: Date,
        calendar: Calendar = .current
    ) -> HifzProgressSummary {
        let known = progress.knownRefs
        var ayahCounts: [Int: Int] = [:]
        for sura in data.suras {
            ayahCounts[sura.number] = sura.ayahCount
        }
        return HifzProgressMath.summary(
            known: known,
            ayahCounts: ayahCounts,
            knownIndexes: known.compactMap { data.globalIndex(of: $0) },
            juzStartIndexes: data.juzStarts.compactMap { data.globalIndex(of: $0) },
            streak: progress.streak(now: now, calendar: calendar)
        )
    }
}

/// The summary card: ayahs known in a ring, then surahs, juz and days in a row.
/// Plain counts only. Nothing here compares, ranks or warns.
struct HifzSummaryCard: View {
    let summary: HifzProgressSummary

    @Environment(\.fsSkin) private var skin

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                HifzRing(fraction: summary.fraction, size: 84, lineWidth: 7)
                Text(verbatim: String(summary.ayahsKnown))
                    .font(FSFont.display(skin, size: 26, relativeTo: .title2))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(FSColor.text)
                    .padding(.horizontal, 12)
            }
            .frame(width: 84, height: 84)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Your memorizing")
                    .fsEyebrow()
                    .accessibilityAddTraits(.isHeader)
                line(summary.ayahsKnown == 1 ? "1 ayah known" : "\(summary.ayahsKnown) ayahs known")
                line(summary.surahsCompleted == 1 ? "1 surah complete" : "\(summary.surahsCompleted) surahs complete")
                line("\(summary.juzStarted) of \(max(summary.juzSizes.count, 30)) juz begun")
                if summary.streak > 0 {
                    line("Days in a row: \(summary.streak)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(FSCardPadding.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: 0, cornerRadius: FSRadius.large)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hifzSummaryCard")
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Progress: the summary card, each juz as a small ring, the surahs under way and the review
/// schedule in one plain line.
struct HifzProgressView: View {
    let data: QuranData
    @ObservedObject var progress: MemorizeProgressStore

    @Environment(\.appClock) private var clock

    private let columns = [GridItem(.adaptive(minimum: 52), spacing: 10)]

    var body: some View {
        let summary = HifzProgressBuilder.summary(data: data, progress: progress, now: clock.now())
        let bySura = HifzProgressMath.knownBySura(progress.knownRefs)
        let started = data.suras.filter { (bySura[$0.number] ?? 0) > 0 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MoreScreenTitle(text: "Progress", identifier: "hifzProgressTitle")

                HifzSummaryCard(summary: summary)

                FSGroupTitle("Juz")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                    ForEach(Array(summary.juzSizes.enumerated()), id: \.offset) { position, size in
                        let known = summary.juzKnown.indices.contains(position) ? summary.juzKnown[position] : 0
                        VStack(spacing: 4) {
                            HifzRing(fraction: HifzProgressMath.fraction(known: known, total: size), size: 34, lineWidth: 4)
                            Text(verbatim: String(position + 1))
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(FSColor.secondary)
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "Juz \(position + 1), \(known) of \(size) ayahs known"))
                    }
                }
                .accessibilityIdentifier("hifzJuzGrid")

                FSGroupTitle("Surahs")
                if started.isEmpty {
                    Text("Surahs you start will show here.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(started) { sura in
                            let known = bySura[sura.number] ?? 0
                            HStack(spacing: 12) {
                                HifzRing(fraction: HifzProgressMath.fraction(known: known, total: sura.ayahCount), size: 30, lineWidth: 4)
                                Text(verbatim: sura.transliteratedName)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(FSColor.text)
                                Spacer(minLength: 8)
                                Text(verbatim: "\(known) of \(sura.ayahCount)")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(FSColor.secondary)
                            }
                            .padding(.horizontal, FSCardPadding.regular)
                            .padding(.vertical, FSCardPadding.compact)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .fsCard(padding: 0, cornerRadius: FSRadius.medium)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: "\(sura.transliteratedName), \(known) of \(sura.ayahCount) ayahs known"))
                        }
                    }
                }

                Text(verbatim: HifzSchedule.explanation)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hifzScheduleLine")
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The top of Memorize: today's two jobs, each with one button, then the session length and
/// the way into Progress. No timers; it follows the store and the clock it is given.
struct HifzTodayCard: View {
    let suraName: String?
    /// The next new ayahs of the daily surah. Empty when it is complete or none is chosen.
    let newAyahs: [Int]
    let dueCount: Int
    @Binding var lengthRaw: String
    let onStartNew: () -> Void
    let onStartReview: () -> Void
    let onOpenProgress: () -> Void

    var body: some View {
        let length = HifzSessionLength.stored(lengthRaw)
        return VStack(alignment: .leading, spacing: 12) {
            row(
                title: HifzText.todayNew,
                detail: HifzText.newLine(suraName: suraName, ayahs: newAyahs),
                button: "Start",
                enabled: !newAyahs.isEmpty,
                identifier: "hifzStartNew",
                action: onStartNew
            )
            FSHairline()
            row(
                title: HifzText.todayReview,
                detail: LearnReviewText.summary(count: dueCount),
                button: "Review",
                enabled: dueCount > 0,
                identifier: "hifzStartReview",
                action: onStartReview
            )
            FSHairline()
            HStack(spacing: 4) {
                Menu {
                    ForEach(HifzSessionLength.allCases) { choice in
                        Button {
                            lengthRaw = choice.rawValue
                        } label: {
                            if choice == length {
                                Label(choice.title, systemImage: "checkmark")
                            } else {
                                Text(choice.title)
                            }
                        }
                    }
                } label: {
                    Label("Session: \(length.title)", systemImage: "timer")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FSColor.accentSmallText)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("hifzLengthMenu")
                Spacer(minLength: 4)
                Button(action: onOpenProgress) {
                    HStack(spacing: 4) {
                        Text("Progress")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("hifzOpenProgress")
            }
        }
        .padding(FSCardPadding.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: 0, cornerRadius: FSRadius.large)
        .accessibilityIdentifier("hifzTodayCard")
    }

    private func row(
        title: String,
        detail: String,
        button: String,
        enabled: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Text(verbatim: detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Button(action: action) {
                Text(verbatim: button)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(enabled ? FSColor.onAccent : FSColor.secondary)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 84, minHeight: 44)
                    .background(Capsule().fill(enabled ? FSColor.accent : FSColor.emphasisFill))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(!enabled)
            .accessibilityLabel(Text(verbatim: "\(button), \(title)"))
            .accessibilityIdentifier(identifier)
        }
    }
}
