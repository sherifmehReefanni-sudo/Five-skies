import SwiftUI

/// The bar on every tab while a surah is loaded in the player: play or pause, the next surah,
/// close, and a tap to open it. The credit line is always on it (D9).
struct NowPlayingBar: View {
    @EnvironmentObject private var player: ListenPlayer

    let item: NowPlayingItem
    let style: MiniPlayerStyle
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            NowPlayingPlayPauseButton(style: style)
                .padding(.trailing, 8)
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    if style == .accessory {
                        wave(bars: 6)
                            .frame(width: 26)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(verbatim: firstLine)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(style.text)
                                .lineLimit(1)
                            if player.isWaitingForListener {
                                ListenYourTurnBadge(identifier: "nowPlayingYourTurn")
                            }
                        }
                        // The reciter credit always stays in view (D9); the meaning line joins it while it is read.
                        Text(verbatim: item.credit)
                            .font(.caption)
                            .foregroundStyle(style.secondary)
                            .lineLimit(style == .accessory ? 1 : 2)
                            .minimumScaleFactor(0.7)
                        if style == .floating {
                            if let meaning = player.speakingMeaning {
                                Text(verbatim: ListenMeaningText.label(for: meaning))
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(style.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .accessibilityIdentifier("nowPlayingMeaning")
                            } else {
                                wave(bars: QuranLevelMeter.barCount)
                                    .frame(maxWidth: 150)
                                    .padding(.top, 2)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: accessibilityText))
            .accessibilityHint("Shows the playing ayah, or the player when you are already there")
            .accessibilityIdentifier("nowPlayingOpen")

            if player.hasNextSurah {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Next surah", identifier: "nowPlayingNext", ink: style.control) {
                    player.nextSurah()
                }
            }
            MiniPlayerIconButton(symbol: "xmark", label: "Stop and close", identifier: "nowPlayingClose", ink: style.control) {
                player.stop()
            }
        }
        .miniPlayerSurface(style)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nowPlayingBar")
    }

    /// Its bright bars show how far into the surah playback is.
    private func wave(bars: Int) -> some View {
        QuranLevelMeter(
            bars: bars,
            fraction: player.duration > 0 ? min(1, max(0, player.position / player.duration)) : 0,
            ink: style.control
        )
        .ambientMotionPaused(player.state != .playing)
        .ambientMotionWhileOnScreen()
    }

    /// The surah. The accessory has room for two lines, so there a prayer pause or the meaning
    /// being read takes this line, and the credit keeps the other one.
    private var firstLine: String {
        guard style == .accessory else { return title }
        if let prayer = player.pausedForPrayer {
            return ListenPlayModeText.prayerPause(prayer)
        }
        if let meaning = player.speakingMeaning {
            return ListenMeaningText.label(for: meaning)
        }
        return title
    }

    /// "Al-Kahf, ayah 28", or the surah alone while the ayah is not known.
    private var title: String {
        guard let ayah = player.currentAyah else { return item.chapterName }
        return "\(item.chapterName), ayah \(ayah)"
    }

    private var accessibilityText: String {
        var parts = ["Now playing", item.chapterName]
        if let prayer = player.pausedForPrayer {
            parts.append(ListenPlayModeText.prayerPause(prayer))
        }
        if player.isWaitingForListener {
            parts.append(ListenPlayModeText.yourTurn)
        }
        parts.append(item.credit)
        return parts.joined(separator: ", ")
    }
}

/// Play or pause in the bar. After a failure it becomes Try again and starts the same item over.
private struct NowPlayingPlayPauseButton: View {
    @EnvironmentObject private var player: ListenPlayer
    @State private var taps = 0

    let style: MiniPlayerStyle

    init(style: MiniPlayerStyle) {
        self.style = style
    }

    private var hasFailed: Bool {
        if case .failed = player.state { return true }
        return false
    }

    private var isOn: Bool { player.state == .playing || player.state == .loading }

    var body: some View {
        Button {
            taps += 1
            if hasFailed, let item = player.item {
                player.play(item)
            } else {
                player.togglePlayPause()
            }
        } label: {
            PlayerDisc(
                symbol: hasFailed ? "arrow.clockwise" : player.state == .playing ? "pause.fill" : "play.fill",
                isLoading: player.state == .loading,
                size: 44,
                fill: style.disc,
                ink: style.onDisc
            )
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
        .sensoryFeedback(.impact(weight: .medium), trigger: taps)
        .accessibilityLabel(Text(verbatim: hasFailed ? "Try again" : isOn ? "Pause" : "Play"))
        .accessibilityValue(Text(verbatim: player.state == .loading ? "Loading" : ""))
        .accessibilityIdentifier("nowPlayingPlayPause")
    }
}
