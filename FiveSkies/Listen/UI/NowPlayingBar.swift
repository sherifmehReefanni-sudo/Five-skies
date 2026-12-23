import SwiftUI

/// The bar at the bottom of every tab and the reader while a surah is loaded in the player:
/// play or pause, the next surah, close, and a tap to open it. The credit line is always on it (D9).
struct NowPlayingBar: View {
    @EnvironmentObject private var player: ListenPlayer

    let item: NowPlayingItem
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    NowPlayingMark(isPlaying: player.state == .playing)
                        .ambientMotionWhileOnScreen()
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(verbatim: item.chapterName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FSColor.text)
                                .lineLimit(1)
                            if player.isWaitingForListener {
                                ListenYourTurnBadge(identifier: "nowPlayingYourTurn")
                            }
                        }
                        // The reciter credit always stays in view (D9); the meaning line joins it while it is read.
                        Text(verbatim: item.credit)
                            .font(.caption)
                            .foregroundStyle(FSColor.secondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        if let meaning = player.speakingMeaning {
                            Text(verbatim: ListenMeaningText.label(for: meaning))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(FSColor.accentSmallText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .accessibilityIdentifier("nowPlayingMeaning")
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

            ListenPlayPauseButton(size: 44, identifier: "nowPlayingPlayPause")
            if player.hasNextSurah {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Next surah", identifier: "nowPlayingNext") {
                    player.nextSurah()
                }
            }
            MiniPlayerIconButton(symbol: "xmark", label: "Stop and close", identifier: "nowPlayingClose") {
                player.stop()
            }
        }
        // The solid panel colour, so rows scrolling underneath never show through the text.
        .quranFloatingBar()
        .overlay(alignment: .bottom) {
            progressLine
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nowPlayingBar")
    }

    private var accessibilityText: String {
        var parts = ["Now playing", item.chapterName]
        if player.isWaitingForListener {
            parts.append(ListenPlayModeText.yourTurn)
        }
        parts.append(item.credit)
        return parts.joined(separator: ", ")
    }

    /// A thin gold line along the bottom edge showing how far into the surah playback is.
    private var progressLine: some View {
        GeometryReader { proxy in
            let fraction = player.duration > 0 ? min(1, max(0, player.position / player.duration)) : 0
            Capsule()
                .fill(FSColor.accent)
                .frame(width: proxy.size.width * CGFloat(fraction), height: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: 2)
        .padding(.horizontal, MoreMetrics.panelRadius)
        .padding(.bottom, 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The small level meter while audio plays and motion is allowed; a still headphones glyph
/// in the same space otherwise, so the text never jumps.
private struct NowPlayingMark: View {
    let isPlaying: Bool

    @Environment(\.ambientMotionEnabled) private var ambientMotion

    // Written out because the private @Environment above would make the memberwise init private.
    init(isPlaying: Bool) {
        self.isPlaying = isPlaying
    }

    var body: some View {
        ZStack {
            if isPlaying && ambientMotion {
                QuranLevelMeter()
            } else {
                Image(systemName: "headphones")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.accent)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}
