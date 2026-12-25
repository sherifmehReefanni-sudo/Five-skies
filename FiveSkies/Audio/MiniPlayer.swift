import Combine
import SwiftUI
import UIKit

/// What the mini player shows. Pure.
enum MiniPlayerContent: Equatable, Sendable {
    case nothing
    case recitation
    case narration

    /// The narrator comes first: while it reads, a recitation can only be paused. One bar at most,
    /// and none when the screen has its own controls for that sound.
    static func choose(
        narrationIsActive: Bool,
        narrationHasOwnControls: Bool,
        recitationIsLoaded: Bool,
        recitationHasOwnControls: Bool
    ) -> MiniPlayerContent {
        if narrationIsActive {
            return narrationHasOwnControls ? .nothing : .narration
        }
        if recitationIsLoaded {
            return recitationHasOwnControls ? .nothing : .recitation
        }
        return .nothing
    }

    @MainActor
    static func current(
        recitation: ListenPlayer,
        queue: NarrationQueue,
        narrator: NarrationPlayer,
        controls: AudioScreenControls
    ) -> MiniPlayerContent {
        choose(
            narrationIsActive: queue.isRunning || narrator.state != .idle,
            narrationHasOwnControls: narrator.sourceID.map {
                controls.isOnScreen(.narration(source: $0))
            } ?? false,
            recitationIsLoaded: recitation.item != nil,
            recitationHasOwnControls: controls.isOnScreen(.recitation)
        )
    }
}

/// Where the mini player lives.
enum MiniPlayerPlace {
    /// True where the system holds it: the bottom accessory of the tab bar, over every tab and every
    /// pushed screen, with the lists below making room for it. `isEnabled:` came with iOS 26.1;
    /// on 26.0 an accessory could not be hidden cleanly, so that version uses the inset too.
    static var isSystem: Bool {
        if #available(iOS 26.1, *) { return true }
        return false
    }
}

/// How the one bar is dressed.
enum MiniPlayerStyle {
    /// A warm capsule of its own, inside a screen.
    case floating
    /// Inside the system's glass above the tab bar, which draws the shape and sets the height.
    case accessory

    /// The first line, the second line and the plain buttons.
    var text: Color { self == .floating ? FSColor.onSky : FSColor.text }
    var secondary: Color { self == .floating ? FSColor.onSkySecondary : FSColor.secondary }
    var control: Color { self == .floating ? FSColor.onSky : FSColor.accent }
    /// The play button: white on the warm capsule, warm on the glass.
    var disc: Color { self == .floating ? FSColor.onSky : Color(hex: PlayingBarColors.end) }
    var onDisc: Color { self == .floating ? Color(hex: PlayingBarColors.ink) : FSColor.onSky }
}

/// The colours of the playing bar: the sunset of Maghrib, dark enough for white words. Values only,
/// so tests can check them.
enum PlayingBarColors {
    private static let sunset = WorldSky.of(.maghrib)

    static let start = FSContrast.blend(sunset.gradient.top, over: sunset.gradient.middle, opacity: 0.35)
    static let end = FSContrast.blend(sunset.gradient.top, over: sunset.gradient.middle, opacity: 0.15)
    /// The symbol on the white play button.
    static let ink = sunset.onButton
}

/// What a tap on the bar opens. The bar sits outside the screens, so they tell this what is open.
@MainActor
final class MiniPlayerDesk {
    static let shared = MiniPlayerDesk()

    /// The full recitation player was asked for. The Quran tab shows it.
    let playerRequested = PassthroughSubject<Void, Never>()
    /// The narrator's player was asked for. `miniPlayerBar` shows it.
    let narrationRequested = PassthroughSubject<Void, Never>()

    private var readers: [UUID: Int] = [:]

    init() {}

    func readerAppeared(_ id: UUID, sura: Int) {
        readers[id] = sura
    }

    func readerDisappeared(_ id: UUID) {
        readers[id] = nil
    }

    func isReading(_ sura: Int) -> Bool {
        readers.values.contains(sura)
    }

    /// From anywhere else the bar goes to the playing ayah (U4); in that surah's reader it opens
    /// the full player.
    func open(_ item: NowPlayingItem, ayah: Int?, navigator: QuranNavigator) {
        if isReading(item.chapter) {
            playerRequested.send()
        } else {
            navigator.open(QuranReaderTarget(sura: item.chapter, aya: ayah))
        }
    }
}

extension View {
    /// Once, on the app's TabView: the mini player as the tab bar's accessory where the system has
    /// one, and the narrator's player sheet everywhere.
    func miniPlayerBar(recitation: ListenPlayer, navigator: QuranNavigator) -> some View {
        modifier(MiniPlayerHost(recitation: recitation, navigator: navigator))
    }

    /// The mini player at the bottom of one screen, for versions without the accessory; nothing
    /// otherwise. It goes INSIDE a NavigationStack, on the root and on each destination: outside
    /// it, lists do not make room and their last rows stay under the bar.
    func miniPlayer() -> some View {
        modifier(MiniPlayerInset())
    }

    /// Marks the reader of one surah, for `MiniPlayerDesk`.
    func miniPlayerReader(sura: Int) -> some View {
        modifier(MiniPlayerReader(sura: sura))
    }
}

extension EnvironmentValues {
    /// True inside a sheet: the bar's own sheet and the tabs behind it could not come forward there.
    @Entry var miniPlayerIsHidden: Bool = false
}

/// What to show, published only when it changes. The recitation publishes its position four times a
/// second; if that redrew the TabView, iOS 26 could rebuild the accessory under the finger.
@MainActor
final class MiniPlayerModel: ObservableObject {
    @Published private(set) var shown: MiniPlayerContent = .nothing

    private let recitation: ListenPlayer
    private let queue: NarrationQueue
    private let narrator: NarrationPlayer
    private let controls: AudioScreenControls
    private var watches: Set<AnyCancellable> = []
    private var updateIsPending = false

    init(
        recitation: ListenPlayer,
        queue: NarrationQueue? = nil,
        narrator: NarrationPlayer? = nil,
        controls: AudioScreenControls? = nil
    ) {
        self.recitation = recitation
        self.queue = queue ?? .shared
        self.narrator = narrator ?? .shared
        self.controls = controls ?? .shared
        recitation.$item.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &watches)
        self.queue.$phase.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &watches)
        self.narrator.$state.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &watches)
        self.narrator.$sourceID.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &watches)
        self.controls.objectWillChange.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &watches)
    }

    /// Changes are looked at together, a moment after the first: a screen that starts the voice and
    /// brings its own controls then never makes the bar flash up.
    static let settleTime: TimeInterval = 0.1

    private func scheduleUpdate() {
        guard !updateIsPending else { return }
        updateIsPending = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.settleTime * 1_000_000_000))
            self?.update()
        }
    }

    private func update() {
        updateIsPending = false
        let next = MiniPlayerContent.current(
            recitation: recitation,
            queue: queue,
            narrator: narrator,
            controls: controls
        )
        if next != shown { shown = next }
    }
}

private struct MiniPlayerHost: ViewModifier {
    private let recitation: ListenPlayer
    private let navigator: QuranNavigator
    @StateObject private var model: MiniPlayerModel
    /// Here and not in the bar: iOS 26 forgets the state of views inside an accessory when the tab
    /// changes.
    @State private var showsNarration = false
    @Environment(WorldCamera.self) private var camera
    @Environment(\.colorScheme) private var scheme

    init(recitation: ListenPlayer, navigator: QuranNavigator) {
        self.recitation = recitation
        self.navigator = navigator
        _model = StateObject(wrappedValue: MiniPlayerModel(recitation: recitation))
    }

    func body(content: Content) -> some View {
        withAccessory(content)
            .onReceive(MiniPlayerDesk.shared.narrationRequested) { _ in
                showsNarration = true
            }
            .onChange(of: model.shown) { _, shown in
                if shown != .narration {
                    showsNarration = false
                }
            }
            .sheet(isPresented: $showsNarration) {
                NarrationPlayerSheet()
            }
    }

    private var hasLightWords: Bool { camera.isNightBehindBar || scheme == .dark }

    @ViewBuilder
    private func withAccessory(_ content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: model.shown != .nothing) {
                // Handed over by name: nothing in the bar depends on what an accessory inherits.
                MiniPlayerBar(shown: model.shown, style: .accessory)
                    .environmentObject(recitation)
                    .environmentObject(navigator)
                    // Light words while a night sky is behind the glass, also by day. The glass itself can be
                    // light then (or bright, over a day sky in the night skin), so light words always get a
                    // night ground of their own.
                    .environment(\.colorScheme, hasLightWords ? .dark : .light)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if hasLightWords {
                            Capsule().fill(Color(hex: WorldSky.nightGround.middle, opacity: 0.86))
                        }
                    }
            }
        } else {
            content
        }
    }
}

private struct MiniPlayerInset: ViewModifier {
    @Environment(\.miniPlayerIsHidden) private var isHidden

    func body(content: Content) -> some View {
        if MiniPlayerPlace.isSystem || isHidden {
            content
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                MiniPlayer()
            }
        }
    }
}

private struct MiniPlayerReader: ViewModifier {
    let sura: Int
    @State private var id = UUID()

    init(sura: Int) {
        self.sura = sura
    }

    func body(content: Content) -> some View {
        content
            .onAppear { MiniPlayerDesk.shared.readerAppeared(id, sura: sura) }
            // The same reader can be handed another surah without leaving the screen.
            .onChange(of: sura) { _, new in MiniPlayerDesk.shared.readerAppeared(id, sura: new) }
            .onDisappear { MiniPlayerDesk.shared.readerDisappeared(id) }
    }
}

/// The bar inside one screen. It goes away while the keyboard is up, so it never covers results.
private struct MiniPlayer: View {
    @EnvironmentObject private var recitation: ListenPlayer
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var narrator = NarrationPlayer.shared
    @ObservedObject private var controls = AudioScreenControls.shared
    @State private var keyboardIsUp = false

    init() {}

    var body: some View {
        let shown = MiniPlayerContent.current(
            recitation: recitation,
            queue: queue,
            narrator: narrator,
            controls: controls
        )
        VStack(spacing: 0) {
            if shown != .nothing, !keyboardIsUp {
                MiniPlayerBar(shown: shown, style: .floating)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsUp = false
        }
    }
}

/// The one bar for `shown`: in the tab bar's accessory, in `miniPlayer()` and in the Quran tab's
/// `QuranPlayBar`.
struct MiniPlayerBar: View {
    @EnvironmentObject private var recitation: ListenPlayer
    @EnvironmentObject private var navigator: QuranNavigator

    let shown: MiniPlayerContent
    let style: MiniPlayerStyle

    init(shown: MiniPlayerContent, style: MiniPlayerStyle) {
        self.shown = shown
        self.style = style
    }

    var body: some View {
        switch shown {
        case .nothing:
            EmptyView()
        case .narration:
            NarrationMiniBar(style: style)
        case .recitation:
            if let item = recitation.item {
                VStack(spacing: 8) {
                    // The accessory has one row: there the bar's own first line says it.
                    if style == .floating, let prayer = recitation.pausedForPrayer {
                        ListenPrayerPauseBanner(prayer: prayer, identifier: "prayerPauseBanner")
                    }
                    NowPlayingBar(item: item, style: style) {
                        MiniPlayerDesk.shared.open(item, ayah: recitation.currentAyah, navigator: navigator)
                    }
                }
            }
        }
    }
}

extension View {
    /// The warm capsule under the bar, or only the spacing where the system draws the glass. The accessory
    /// has a set height, so very large text stops growing there; VoiceOver reads every line whole.
    @ViewBuilder
    func miniPlayerSurface(_ style: MiniPlayerStyle) -> some View {
        switch style {
        case .floating:
            quranFloatingBar()
        case .accessory:
            self
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .frame(maxWidth: .infinity)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
}

/// The narrator's bar: what is read and what comes next, play or pause, next in a list, close.
/// A tap on the text asks `miniPlayerBar` for `NarrationPlayerSheet`.
struct NarrationMiniBar: View {
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var player = NarrationPlayer.shared
    private let style: MiniPlayerStyle

    init(style: MiniPlayerStyle) {
        self.style = style
    }

    private var title: String {
        NarrationNowReading.title(queue: queue, player: player)
    }

    /// What comes next in a list; the part being read otherwise.
    private var detail: String {
        guard queue.isRunning else { return player.progressText }
        return NarrationQueueCopy.upNext(
            title: queue.upNextTitle,
            stopsAfterCurrent: queue.stopsAfterCurrent,
            hasMore: queue.hasNext
        )
    }

    var body: some View {
        HStack(spacing: 4) {
            NarrationPlayPauseButton(size: 44, identifier: "narrationQueuePause", fill: style.disc, ink: style.onDisc)
                .padding(.trailing, 6)
            Button {
                MiniPlayerDesk.shared.narrationRequested.send()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(style.text)
                        .lineLimit(1)
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(style.secondary)
                        .lineLimit(1)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Now reading, \(title), \(detail)"))
            .accessibilityHint("Opens the player")
            .accessibilityIdentifier("narrationQueueOpen")

            if queue.isRunning {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Next one", identifier: "narrationNextItem", ink: style.control) {
                    queue.next()
                }
                .disabled(!queue.hasNext)
                .opacity(queue.hasNext ? 1 : 0.4)
            }
            MiniPlayerIconButton(symbol: "xmark", label: "Stop and close", identifier: "narrationQueueStop", ink: style.control) {
                queue.stop()
                player.stop()
            }
        }
        .miniPlayerSurface(style)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("narrationQueueBar")
    }
}

/// Play or pause for the narrator, in the disc the recitation's button has.
struct NarrationPlayPauseButton: View {
    @ObservedObject private var player = NarrationPlayer.shared
    @ObservedObject private var queue = NarrationQueue.shared

    let size: CGFloat
    let identifier: String
    let fill: Color
    let ink: Color

    init(size: CGFloat, identifier: String, fill: Color = FSColor.accent, ink: Color = FSColor.onAccent) {
        self.size = size
        self.identifier = identifier
        self.fill = fill
        self.ink = ink
    }

    private var isLoading: Bool { queue.phase == .loading }

    var body: some View {
        Button {
            player.togglePlayPause()
        } label: {
            PlayerDisc(symbol: player.isPlaying ? "pause.fill" : "play.fill", isLoading: isLoading, size: size, fill: fill, ink: ink)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
        .disabled(isLoading)
        .accessibilityLabel(Text(verbatim: player.isPlaying ? "Pause" : "Play"))
        .accessibilityValue(Text(verbatim: isLoading ? "Loading" : ""))
        .accessibilityIdentifier(identifier)
    }
}

/// The round face of a play button: a symbol, or a spinner while the sound is on its way.
struct PlayerDisc: View {
    let symbol: String
    let isLoading: Bool
    let size: CGFloat
    let fill: Color
    let ink: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(fill)
            if isLoading {
                ProgressView()
                    .tint(ink)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.38, weight: .heavy))
                    .foregroundStyle(ink)
                    .offset(x: symbol == "play.fill" ? size * 0.03 : 0)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

/// A plain icon button of the players, never smaller than 44 points.
struct MiniPlayerIconButton: View {
    let symbol: String
    let label: String
    let identifier: String
    var ink: Color = FSColor.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(identifier)
    }
}
