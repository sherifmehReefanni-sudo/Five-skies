import SwiftUI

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

extension View {
    /// The mini player above the tab bar, for the content of one tab: whatever is playing, with
    /// play or pause, next in a list, close, and a tap to open it. The Quran tab does not need
    /// this: its own `QuranPlayBar` shows the same bars.
    func miniPlayer() -> some View {
        modifier(MiniPlayerModifier())
    }
}

private struct MiniPlayerModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            MiniPlayer()
        }
    }
}

private struct MiniPlayer: View {
    @EnvironmentObject private var recitation: ListenPlayer
    @EnvironmentObject private var navigator: QuranNavigator
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var narrator = NarrationPlayer.shared
    @ObservedObject private var controls = AudioScreenControls.shared

    init() {}

    var body: some View {
        let shown = MiniPlayerContent.current(
            recitation: recitation,
            queue: queue,
            narrator: narrator,
            controls: controls
        )
        if shown != .nothing {
            MiniPlayerBar(shown: shown) { item in
                navigator.open(QuranReaderTarget(sura: item.chapter, aya: recitation.currentAyah))
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }
}

/// The one bar for `shown`: used by `miniPlayer()` and by the Quran tab's `QuranPlayBar`.
struct MiniPlayerBar: View {
    @EnvironmentObject private var recitation: ListenPlayer

    let shown: MiniPlayerContent
    let onOpenRecitation: (NowPlayingItem) -> Void

    init(shown: MiniPlayerContent, onOpenRecitation: @escaping (NowPlayingItem) -> Void) {
        self.shown = shown
        self.onOpenRecitation = onOpenRecitation
    }

    var body: some View {
        switch shown {
        case .nothing:
            EmptyView()
        case .narration:
            NarrationMiniBar()
        case .recitation:
            if let item = recitation.item {
                VStack(spacing: 8) {
                    if let prayer = recitation.pausedForPrayer {
                        ListenPrayerPauseBanner(prayer: prayer, identifier: "prayerPauseBanner")
                    }
                    NowPlayingBar(item: item, onOpen: { onOpenRecitation(item) })
                }
            }
        }
    }
}

/// The narrator's bar: what is read and what comes next, play or pause, next in a list, close.
/// A tap on the text opens `NarrationPlayerSheet`.
struct NarrationMiniBar: View {
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var player = NarrationPlayer.shared
    @State private var showsSheet = false

    init() {}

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
            Button {
                showsSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .lineLimit(1)
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(FSColor.secondary)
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

            NarrationPlayPauseButton(size: 44, identifier: "narrationQueuePause")
            if queue.isRunning {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Next one", identifier: "narrationNextItem") {
                    queue.next()
                }
                .disabled(!queue.hasNext)
                .opacity(queue.hasNext ? 1 : 0.4)
            }
            MiniPlayerIconButton(symbol: "xmark", label: "Stop and close", identifier: "narrationQueueStop") {
                queue.stop()
                player.stop()
            }
        }
        .quranFloatingBar()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("narrationQueueBar")
        .sheet(isPresented: $showsSheet) {
            NarrationPlayerSheet()
        }
    }
}

/// Play or pause for the narrator, in the accent disc the recitation's button has.
struct NarrationPlayPauseButton: View {
    @ObservedObject private var player = NarrationPlayer.shared
    @ObservedObject private var queue = NarrationQueue.shared

    let size: CGFloat
    let identifier: String

    init(size: CGFloat, identifier: String) {
        self.size = size
        self.identifier = identifier
    }

    private var isLoading: Bool { queue.phase == .loading }

    var body: some View {
        Button {
            player.togglePlayPause()
        } label: {
            ZStack {
                Circle()
                    .fill(FSColor.accent)
                if isLoading {
                    ProgressView()
                        .tint(FSColor.onAccent)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: size * 0.38, weight: .heavy))
                        .foregroundStyle(FSColor.onAccent)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
        .disabled(isLoading)
        .accessibilityLabel(Text(verbatim: player.isPlaying ? "Pause" : "Play"))
        .accessibilityValue(Text(verbatim: isLoading ? "Loading" : ""))
        .accessibilityIdentifier(identifier)
    }
}

/// A plain icon button of the players, never smaller than 44 points.
struct MiniPlayerIconButton: View {
    let symbol: String
    let label: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.accent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(identifier)
    }
}
