import SwiftUI

/// The bottom of the Quran tab and of the reader: a problem with a surah, and in the reader
/// "Play this surah" when nothing of it is playing. On versions without the tab bar's accessory it
/// also holds the one player bar, in place of `miniPlayer()`, so there are never two.
/// The credit line is on every recitation bar (D9).
struct QuranPlayBar: View {
    @EnvironmentObject private var player: ListenPlayer
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var narrator = NarrationPlayer.shared
    @ObservedObject private var controls = AudioScreenControls.shared
    @ObservedObject var model: QuranListenModel

    /// The surah open in the reader, or nil on the surah list.
    let readerSura: Int?
    let readerSuraName: String?

    @State private var taps = 0

    init(
        model: QuranListenModel,
        readerSura: Int?,
        readerSuraName: String?
    ) {
        self.model = model
        self.readerSura = readerSura
        self.readerSuraName = readerSuraName
    }

    var body: some View {
        let offer = readerOffer
        let shown: MiniPlayerContent = MiniPlayerPlace.isSystem ? .nothing : MiniPlayerContent.current(
            recitation: player,
            queue: queue,
            narrator: narrator,
            controls: controls
        )
        if model.problem != nil || shown != .nothing || offer != nil {
            VStack(spacing: 8) {
                if let problem = model.problem {
                    problemBanner(problem)
                }
                if let offer {
                    playSurahCard(reciter: offer.reciter, chapter: offer.chapter, name: offer.name)
                }
                MiniPlayerBar(shown: shown, style: .floating)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
        }
    }

    /// In the reader, when a reciter is chosen and this surah is not in the player.
    private var readerOffer: (reciter: Reciter, chapter: Int, name: String)? {
        guard let readerSura, let reciter = model.selectedReciter else { return nil }
        if player.item?.chapter == readerSura {
            return nil
        }
        return (reciter, readerSura, readerSuraName ?? "Surah \(readerSura)")
    }

    private func playSurahCard(reciter: Reciter, chapter: Int, name: String) -> some View {
        let isFetching = model.fetchingChapter == chapter
        let credit = ListenCreditLine.text(for: reciter)
        return Button {
            taps += 1
            model.play(chapter: chapter, name: name, on: player)
        } label: {
            HStack(spacing: 12) {
                PlayerDisc(
                    symbol: "play.fill",
                    isLoading: isFetching,
                    size: 44,
                    fill: MiniPlayerStyle.floating.disc,
                    ink: MiniPlayerStyle.floating.onDisc
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Play this surah")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MiniPlayerStyle.floating.text)
                    Text(verbatim: credit)
                        .font(.caption)
                        .foregroundStyle(MiniPlayerStyle.floating.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .quranFloatingBar()
            .contentShape(PlayingBarShape.shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isFetching)
        .accessibilityLabel(Text(verbatim: "Play this surah, \(name), \(credit)"))
        .accessibilityValue(Text(isFetching ? "Loading" : ""))
        .accessibilityIdentifier("readerPlaySurah")
    }

    private func problemBanner(_ problem: ListenPlayProblem) -> some View {
        HStack(spacing: 12) {
            Text(problem.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                taps += 1
                model.retry(on: player)
            } label: {
                Text("Retry")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityHint("Tries this surah again")
            .accessibilityIdentifier("listenProblemRetry")
            Button {
                model.dismissProblem()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss")
            .accessibilityIdentifier("listenProblemDismiss")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .fsFloatingPanel(in: RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("listenProblem")
    }
}

/// The compact reciter row at the top of the Quran tab: the chosen reciter and Change.
/// Names come from the API at run time and are shown exactly as given (D4).
struct QuranReciterRow: View {
    @ObservedObject var model: QuranListenModel
    let onChange: () -> Void

    var body: some View {
        switch model.recitersState {
        case .loading:
            HStack(spacing: 12) {
                ProgressView()
                    .tint(FSColor.accent)
                Text("Loading reciters")
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("listenRecitersLoading")
        case .failed:
            retryRow(
                message: model.failureMessage ?? "Reciters could not load. Check your connection and try again.",
                identifier: "listenRecitersFailed"
            )
        case .loaded:
            if let reciter = model.selectedReciter {
                reciterButton(reciter)
            } else {
                retryRow(
                    message: "No reciters are available right now.",
                    identifier: "listenRecitersEmpty"
                )
            }
        }
    }

    private func reciterButton(_ reciter: Reciter) -> some View {
        Button(action: onChange) {
            HStack(spacing: 12) {
                Image(systemName: "headphones")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(width: ReaderOrnament.markerSize)
                    .accessibilityHidden(true)
                Text(verbatim: reciter.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .fsOneLine(minimumScale: 0.8)
                Spacer(minLength: 8)
                Text("Change")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.accentSmallText)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: "Reciter, \(ListenReciterPicker.accessibilityName(reciter))"))
        .accessibilityHint("Opens the list of reciters")
        .accessibilityIdentifier("listenReciterButton")
    }

    private func retryRow(message: String, identifier: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "headphones")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .frame(width: ReaderOrnament.markerSize)
                .accessibilityHidden(true)
            Text(verbatim: message)
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                model.reload()
            } label: {
                Text("Retry")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityHint("Loads the reciters again")
            .accessibilityIdentifier("\(identifier)Retry")
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// The round play button on a surah row. Plays the surah with the chosen reciter, or
/// pauses and resumes it when it is the one in the player.
struct QuranSurahPlayButton: View {
    /// The part that can be tapped. The disc drawn inside it is smaller.
    static let size: CGFloat = 44
    static let discSize: CGFloat = 38

    @EnvironmentObject private var player: ListenPlayer
    @ObservedObject var model: QuranListenModel
    let sura: Sura

    @State private var taps = 0

    var body: some View {
        let isCurrent = model.isCurrent(sura.number, in: player)
        let isPlaying = isCurrent && (player.state == .playing || player.state == .loading)
        let isFetching = model.fetchingChapter == sura.number
        Button {
            taps += 1
            model.playOrToggle(chapter: sura.number, name: sura.transliteratedName, on: player)
        } label: {
            ZStack {
                Circle()
                    .fill(isCurrent ? FSColor.accent : FSColor.emphasisFill)
                if isFetching {
                    ProgressView()
                        .tint(isCurrent ? FSColor.onAccent : FSColor.accent)
                } else {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(isCurrent ? FSColor.onAccent : FSColor.accent)
                        .offset(x: isPlaying ? 0 : 1)
                }
            }
            .frame(width: Self.discSize, height: Self.discSize)
            .frame(width: Self.size, height: Self.size)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityLabel(Text(verbatim: "\(isPlaying ? "Pause" : "Play") \(sura.transliteratedName)"))
        .accessibilityValue(Text(isFetching ? "Loading" : (isCurrent && player.state == .paused ? "Paused" : "")))
        .accessibilityIdentifier("quranPlay-\(sura.number)")
    }
}

/// The wave of the playing bar. The bright bars show how far into the surah playback is; that part is
/// real. The rise and fall is a picture of playing, not a measurement: the app never sees the sound
/// itself. It moves only while audio plays and ambient motion is on, and rests otherwise.
struct QuranLevelMeter: View {
    static let barCount = 22
    static let height: CGFloat = 14

    var bars = QuranLevelMeter.barCount
    /// How far into the surah, 0 to 1.
    var fraction: Double = 1
    var ink: Color = FSColor.accent

    /// The height of one bar as a share of the full height, from 0.35 to 1.
    /// Each bar runs the same one second wave, a little later than the bar before it.
    static func level(bar: Int, time: Double) -> Double {
        0.35 + 0.65 * MotionWave.breath(time, period: 1, offset: -0.15 * Double(bar))
    }

    /// The first bars that are bright. Never none, so the wave does not look switched off.
    static func litBars(of bars: Int, fraction: Double) -> Int {
        min(bars, max(1, Int((fraction * Double(bars)).rounded(.up))))
    }

    var body: some View {
        let lit = Self.litBars(of: bars, fraction: fraction)
        AmbientTimeline(every: AmbientPace.drift) { moment in
            let time = moment ?? 0
            HStack(spacing: 0) {
                ForEach(0..<bars, id: \.self) { bar in
                    Capsule()
                        .fill(ink.opacity(bar < lit ? 1 : 0.42))
                        .frame(width: 3, height: Self.height * CGFloat(Self.level(bar: bar, time: time)))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: Self.height)
        }
        .accessibilityHidden(true)
    }
}

enum PlayingBarShape {
    /// A capsule at the usual height, and still a calm shape when large text makes the bar taller.
    static let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
}

extension View {
    /// The floating bar of the Quran tab, the reader and the mini player: the colours of sunset with
    /// a soft shadow. What stands on it uses `MiniPlayerStyle.floating`.
    func quranFloatingBar() -> some View {
        self
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .background {
                PlayingBarShape.shape.fsFill(
                    LinearGradient(
                        colors: [Color(hex: PlayingBarColors.start), Color(hex: PlayingBarColors.end)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    shadow: FSColor.floatingShadow,
                    radius: 12,
                    y: 4
                )
            }
    }
}

/// Loads the reciters, hands the player its queue resolver once, and presents the
/// reciter list and the player sheet for the Quran tab.
struct QuranListenHost: ViewModifier {
    @EnvironmentObject private var player: ListenPlayer
    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var translations: TranslationStore
    @ObservedObject var model: QuranListenModel
    @Binding var showsReciters: Bool
    @Binding var showsPlayer: Bool

    @State private var sleepChoice = ListenSleepChoice()

    func body(content: Content) -> some View {
        content
            .onAppear {
                model.loadIfNeeded()
                model.connect(player, suras: quran.suras)
            }
            .onChange(of: quran.suras.count) { _, _ in
                model.connect(player, suras: quran.suras)
            }
            .onChange(of: player.item == nil) { _, isEmpty in
                if isEmpty {
                    showsPlayer = false
                }
            }
            .sheet(isPresented: $showsReciters) {
                ListenReciterPicker(model: model)
            }
            .sheet(isPresented: $showsPlayer) {
                ListenPlayerSheet(
                    sleepChoice: $sleepChoice,
                    hasTranslation: translations.selectedID != nil,
                    onReadingAids: {
                        UserDefaults.standard.set(true, forKey: ReadingPreferences.showsTranslationKey)
                        translations.showsTransliteration = true
                    }
                )
                    .environmentObject(player)
                    .environmentObject(quran)
            }
    }
}
