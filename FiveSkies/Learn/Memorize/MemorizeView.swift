import SwiftUI

/// Memorize: today's two jobs at the top (new ayahs, then review), then every surah with its
/// own progress ring. A surah opens its setup: make it the daily surah, or practise any range.
struct MemorizeView: View {
    @EnvironmentObject private var quran: QuranStore
    @Environment(\.appClock) private var clock
    @ObservedObject private var progress = MemorizeProgressStore.shared
    @AppStorage(MemorizeProgressStore.currentSuraKey) private var currentSura: Int = 0
    @AppStorage(HifzSessionLength.storageKey) private var lengthRaw: String = HifzSessionLength.fallback.rawValue
    @State private var query = ""
    @State private var selected: Sura?
    @State private var sessionSura: Sura?
    @State private var reviewStart: AyahRef?
    @State private var showsProgress = false

    init() {}

    var body: some View {
        content
            .background(FSColor.ground.ignoresSafeArea())
            .foregroundStyle(FSColor.text)
            .navigationTitle("Memorize")
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var content: some View {
        switch quran.state {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                    .tint(FSColor.text)
                Text("Loading the Quran")
                    .font(.headline)
                    .foregroundStyle(FSColor.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("memorizeLoading")
        case .failed(let message):
            VStack(spacing: 8) {
                Text("The Quran could not be opened")
                    .font(.headline.weight(.heavy))
                Text(verbatim: message)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("memorizeFailed")
        case .loaded(let data):
            list(data)
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search surahs"
                )
        }
    }

    /// The surah the daily session works through: the one chosen, or the first surah until one is.
    private func dailySura(in data: QuranData) -> Sura? {
        data.sura(currentSura) ?? data.sura(1)
    }

    private func list(_ data: QuranData) -> some View {
        let suras = QuranSearch.filter(data.suras, query: query)
        let now = clock.now()
        let due = progress.dueForReview(now: now)
        let daily = dailySura(in: data)
        let length = HifzSessionLength.stored(lengthRaw)
        let newAyahs: [Int] = daily.map { sura in
            HifzSessionPlan.newAyahs(
                ayahCount: sura.ayahCount,
                known: progress.knownAyahs(inSura: sura.number),
                limit: length.mostNewAyahs
            )
        } ?? []
        let knownBySura = HifzProgressMath.knownBySura(progress.knownRefs)
        return List {
            MoreScreenTitle(text: "Memorize", identifier: "memorizeTitle")
                .quranListRow()

            if query.isEmpty {
                HifzTodayCard(
                    suraName: daily?.transliteratedName,
                    newAyahs: newAyahs,
                    dueCount: due.count,
                    lengthRaw: $lengthRaw,
                    onStartNew: {
                        sessionSura = daily
                    },
                    onStartReview: {
                        reviewStart = due.first
                    },
                    onOpenProgress: {
                        showsProgress = true
                    }
                )
                .quranListRow()

                FSGroupTitle("All surahs")
                    .padding(.top, 8)
                    .quranListRow()
            }

            if suras.isEmpty {
                Text("No surahs match your search.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
                    .quranListRow()
            }

            ForEach(suras) { sura in
                Button {
                    selected = sura
                } label: {
                    MemorizeSuraRow(
                        sura: sura,
                        known: knownBySura[sura.number] ?? 0,
                        isDaily: sura.number == daily?.number
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "\(sura.number), \(sura.transliteratedName), \(sura.englishName), \(knownBySura[sura.number] ?? 0) of \(sura.ayahCount) ayahs known"))
                .accessibilityIdentifier("memorizeSura-\(sura.number)")
                .quranListRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .navigationDestination(item: $selected) { sura in
            MemorizeSetupView(sura: sura, progress: progress)
                .miniPlayer()
        }
        .navigationDestination(item: $sessionSura) { sura in
            HifzSessionView(sura: sura, length: length, progress: progress)
                .miniPlayer()
        }
        .navigationDestination(item: $reviewStart) { ref in
            LearnReviewCard(start: ref, length: length)
                .miniPlayer()
        }
        .navigationDestination(isPresented: $showsProgress) {
            HifzProgressView(data: data, progress: progress)
                .miniPlayer()
        }
    }
}

private struct MemorizeSuraRow: View {
    let sura: Sura
    let known: Int
    var isDaily = false

    var body: some View {
        HStack(spacing: 12) {
            SuraNumberBadge(number: sura.number)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: sura.transliteratedName)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Text(verbatim: "\(sura.englishName) · \(sura.ayahCount) ayahs")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                if isDaily {
                    Text("Daily surah")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if known > 0 {
                Text(verbatim: "\(known) known")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(MorePalette.mint)
                HifzRing(fraction: HifzProgressMath.fraction(known: known, total: sura.ayahCount), size: 28, lineWidth: 3.5)
            } else {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .moreGlass(.light, cornerRadius: FSRadius.medium)
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
    }
}

/// One surah: start its daily session, or pick any ayah range to practise freely.
struct MemorizeSetupView: View {
    let sura: Sura
    @ObservedObject var progress: MemorizeProgressStore

    @AppStorage(MemorizeProgressStore.currentSuraKey) private var currentSura: Int = 0
    @AppStorage(HifzSessionLength.storageKey) private var lengthRaw: String = HifzSessionLength.fallback.rawValue
    @State private var from: Int = 1
    @State private var to: Int = 1
    @State private var didSetDefaults = false
    @State private var showsSession = false

    /// Today's session for this surah: a ring, the count, and the one main button.
    private var dailyCard: some View {
        let known = progress.knownAyahs(inSura: sura.number).count
        let isComplete = known >= sura.ayahCount
        return VStack(alignment: .leading, spacing: 12) {
            MoreCaption(text: "Daily session")
            HStack(spacing: 12) {
                HifzRing(fraction: HifzProgressMath.fraction(known: known, total: sura.ayahCount), size: 44, lineWidth: 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(known) of \(sura.ayahCount) ayahs known")
                        .font(.headline.weight(.bold))
                    Text(isComplete ? "This surah is complete." : "New ayahs a few at a time, joined as you go.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if !isComplete {
                HifzPrimaryButton(title: "Start today's session", symbol: "play.fill", identifier: "memorizeStartDaily") {
                    currentSura = sura.number
                    showsSession = true
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
    }

    var body: some View {
        let count = max(1, sura.ayahCount)
        let refs = MemorizeText.refs(sura: sura.number, range: from...max(from, to))
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    MoreCaption(text: "Surah \(sura.number)")
                    Text(verbatim: sura.transliteratedName)
                        .font(.largeTitle.weight(.heavy))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("memorizeSetupTitle")
                    Text(verbatim: "\(sura.englishName) · \(sura.ayahCount) ayahs")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                }

                dailyCard

                VStack(alignment: .leading, spacing: 12) {
                    MoreCaption(text: "Free practice")
                    Stepper(value: $from, in: 1...count) {
                        Text("From ayah \(from)")
                            .font(.headline)
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("memorizeFrom")
                    Stepper(value: $to, in: 1...count) {
                        Text("To ayah \(to)")
                            .font(.headline)
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("memorizeTo")
                    Text(verbatim: "\(progress.knownCount(in: refs)) of \(refs.count) marked known")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                }
                .padding(18)
                .moreGlass(.dark, cornerRadius: FSRadius.large)

                NavigationLink {
                    MemorizePracticeView(sura: sura, range: from...max(from, to), progress: progress)
                        .miniPlayer()
                } label: {
                    Text("Practise these ayahs")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(FSColor.panel))
                        .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("memorizeStart")
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsSession) {
            HifzSessionView(sura: sura, length: HifzSessionLength.stored(lengthRaw), progress: progress)
                .miniPlayer()
        }
        .onAppear {
            guard !didSetDefaults else { return }
            didSetDefaults = true
            from = 1
            to = min(count, 10)
        }
        .onChange(of: from) { _, value in
            if to < value {
                to = value
            }
        }
        .onChange(of: to) { _, value in
            if from > value {
                from = value
            }
        }
    }
}
