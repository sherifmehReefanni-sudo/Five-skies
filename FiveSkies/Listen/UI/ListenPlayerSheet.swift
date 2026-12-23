import SwiftUI

/// The full player. The first page has only what you need while listening: title, reciter
/// credit, the scrubber, play and pause with 15 second skips, and one Play options row.
/// Play options is a second page with speed, the sleep timer, start over and the play modes.
/// The credit line sits under the title so it is always in view (D9).
struct ListenPlayerSheet: View {
    @EnvironmentObject private var player: ListenPlayer
    @Environment(\.dismiss) private var dismiss

    @Binding var sleepChoice: ListenSleepChoice
    /// Whether a translation is chosen, for "Read the meaning after each ayah".
    var hasTranslation = true
    /// Understand turns on the meaning and transliteration in the reader. Passed by the play bar.
    var onReadingAids: (() -> Void)? = nil

    @State private var scrubValue: Double? = nil
    @State private var isScrubbing = false
    @State private var skips = 0
    @State private var picks = 0
    /// False shows the player page, true the Play options page.
    @State private var showsOptions = false

    var body: some View {
        ZStack {
            Color.clear.moreSkyBackground(.tasbih)
            if let item = player.item {
                ScrollView {
                    Group {
                        if showsOptions {
                            optionsPage(item)
                        } else {
                            content(item)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollBounceBehavior(.basedOnSize)
                // A new identity per page, so each page opens at its top.
                .id(showsOptions)
            } else {
                VStack(spacing: 14) {
                    Text("Nothing is playing")
                        .font(.title3.weight(.heavy))
                    Button("Close") { dismiss() }
                        .font(.headline)
                        .accessibilityIdentifier("playerDone")
                }
            }
        }
        .foregroundStyle(FSColor.text)
        .sensoryFeedback(.impact(weight: .light), trigger: skips)
        .sensoryFeedback(.selection, trigger: picks)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func content(_ item: NowPlayingItem) -> some View {
        VStack(spacing: 22) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Text("Done")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(MorePalette.gold)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .accessibilityHint("Closes the player")
                    .accessibilityIdentifier("playerDone")
            }

            ListenArtwork(isPlaying: player.state == .playing, size: 170)
                .padding(.top, 4)

            VStack(spacing: 6) {
                Text(verbatim: item.chapterName)
                    .font(.title.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("playerTitle")
                Text(verbatim: placeLine(item))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(MorePalette.secondaryText)
                    .accessibilityIdentifier("playerPlace")
                Text(verbatim: item.credit)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.goldLight)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Text(verbatim: "Recited by \(item.credit)"))
                    .accessibilityIdentifier("playerCredit")
                if player.isWaitingForListener {
                    ListenYourTurnBadge(identifier: "playerYourTurn")
                        .padding(.top, 4)
                }
            }

            if let prayer = player.pausedForPrayer {
                ListenPrayerPauseBanner(prayer: prayer, identifier: "playerPrayerPause")
            }

            scrubber

            transport

            if case .failed = player.state {
                Text("This surah could not play. Check your connection and tap Try again.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("playerFailed")
            }

            playOptionsRow
        }
    }

    // MARK: - Play options

    /// The one row on the player page that opens the Play options page.
    private var playOptionsRow: some View {
        let summary = ListenModesDisclosure.summary(preset: ListenPreset.matching(player.modes))
        return Button {
            picks += 1
            showsOptions = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(MorePalette.gold)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text("Play options")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Spacer(minLength: 8)
                Text(verbatim: summary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, MoreMetrics.cardPadding)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
            .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play options")
        .accessibilityValue(Text(verbatim: summary))
        .accessibilityHint("Speed, sleep timer and play modes")
        .accessibilityIdentifier("playerPlayOptions")
    }

    private func optionsPage(_ item: NowPlayingItem) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Button {
                    showsOptions = false
                } label: {
                    Label("Player", systemImage: "chevron.left")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(MorePalette.gold)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to the player")
                .accessibilityIdentifier("playerOptionsBack")
                Spacer()
                Button { dismiss() } label: {
                    Text("Done")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(MorePalette.gold)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .accessibilityHint("Closes the player")
                    .accessibilityIdentifier("playerDone")
            }

            Text("Play options")
                .font(.title.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("playerOptionsTitle")

            options(item)

            ListenPlayModesSection(item: item, hasTranslation: hasTranslation, onReadingAids: onReadingAids)
        }
    }

    /// "Surah 2", or "Surah 2 · Ayah 5" when timings say which ayah is playing.
    private func placeLine(_ item: NowPlayingItem) -> String {
        if let ayah = player.currentAyah {
            return "Surah \(item.chapter) \u{00B7} Ayah \(ayah)"
        }
        return "Surah \(item.chapter)"
    }

    // MARK: - Scrubber

    private var scrubber: some View {
        let duration = max(0, player.duration.isFinite ? player.duration : 0)
        let shown = min(max(0, scrubValue ?? player.position), duration)
        return VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { shown },
                    set: { value in
                        if isScrubbing {
                            scrubValue = value
                        } else {
                            // VoiceOver adjusts without a drag, so seek straight away.
                            player.seek(to: value)
                        }
                    }
                ),
                in: 0...max(duration, 1),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing, let value = scrubValue {
                        player.seek(to: value)
                        scrubValue = nil
                    }
                }
            )
            .tint(MorePalette.gold)
            .disabled(duration <= 0)
            .accessibilityLabel("Position in surah")
            .accessibilityValue(Text(verbatim: "\(ListenTimeFormat.spoken(shown)) of \(ListenTimeFormat.spoken(duration))"))
            .accessibilityIdentifier("playerScrubber")

            HStack {
                Text(verbatim: ListenTimeFormat.clock(shown))
                    .accessibilityLabel(Text(verbatim: "Elapsed \(ListenTimeFormat.spoken(shown))"))
                    .accessibilityIdentifier("playerElapsed")
                Spacer()
                Text(verbatim: ListenTimeFormat.remaining(position: shown, duration: duration))
                    .accessibilityLabel(Text(verbatim: "Remaining \(ListenTimeFormat.spoken(max(0, duration - shown)))"))
                    .accessibilityIdentifier("playerRemaining")
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(MorePalette.secondaryText)
        }
    }

    // MARK: - Transport

    private var transport: some View {
        HStack(spacing: 34) {
            skipButton(seconds: -15, symbol: "gobackward.15", label: "Back 15 seconds", identifier: "playerBack15")
            ListenPlayPauseButton(size: 78, identifier: "playerPlayPause")
            skipButton(seconds: 15, symbol: "goforward.15", label: "Forward 15 seconds", identifier: "playerForward15")
        }
    }

    private func skipButton(seconds: Double, symbol: String, label: String, identifier: String) -> some View {
        Button {
            skips += 1
            player.skip(by: seconds)
        } label: {
            Image(systemName: symbol)
                .moreScaledFont(size: 28, weight: .bold, relativeTo: .title)
                .foregroundStyle(FSColor.text)
                .frame(width: 56, height: 56)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .disabled(player.duration <= 0)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Speed, sleep

    private func options(_ item: NowPlayingItem) -> some View {
        VStack(spacing: 0) {
            speedMenu
            divider
            sleepMenu(item)
            divider
            ListenStartOverRow()
        }
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
    }

    private var divider: some View {
        Divider()
            .overlay(FSColor.hairline)
            .padding(.leading, 52)
    }

    private var speedMenu: some View {
        Menu {
            ForEach(ListenSpeed.rates, id: \.self) { rate in
                Button {
                    picks += 1
                    player.setRate(rate)
                } label: {
                    if ListenSpeed.matches(rate, player.rate) {
                        Label(ListenSpeed.label(rate), systemImage: "checkmark")
                    } else {
                        Text(verbatim: ListenSpeed.label(rate))
                    }
                }
                .accessibilityLabel(Text(ListenSpeed.spoken(rate)))
            }
        } label: {
            optionLabel(symbol: "speedometer", title: "Speed", value: Text(verbatim: ListenSpeed.label(player.rate)))
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Speed")
        .accessibilityValue(Text(ListenSpeed.spoken(player.rate)))
        .accessibilityIdentifier("playerSpeed")
    }

    private func sleepMenu(_ item: NowPlayingItem) -> some View {
        let current = ListenSleepOption.current(
            chosen: sleepChoice.option,
            chosenChapter: sleepChoice.chapter,
            playingChapter: item.chapter,
            timerEnd: player.sleepTimerEnd
        )
        return Menu {
            ForEach(ListenSleepOption.all) { option in
                Button {
                    choose(option, chapter: item.chapter)
                } label: {
                    if option == current {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(verbatim: option.title)
                    }
                }
                .accessibilityIdentifier(option.identifier)
            }
        } label: {
            optionLabel(symbol: "moon.zzz.fill", title: "Sleep timer", value: sleepValue(current))
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(Text(sleepSpoken(current)))
        .accessibilityIdentifier("playerSleepTimer")
    }

    private func sleepValue(_ current: ListenSleepOption) -> Text {
        switch current {
        case .off:
            return Text("Off")
        case .endOfSurah:
            return Text("End of surah")
        case .minutes:
            if let end = player.sleepTimerEnd {
                return Text(end, style: .timer)
            }
            return Text("Off")
        }
    }

    private func sleepSpoken(_ current: ListenSleepOption) -> String {
        switch current {
        case .off:
            return "Off"
        case .endOfSurah:
            return "Stops at the end of this surah"
        case .minutes(let minutes):
            return "Stops after \(minutes) minutes"
        }
    }

    private func choose(_ option: ListenSleepOption, chapter: Int) {
        picks += 1
        switch option {
        case .off:
            player.setSleepTimer(minutes: nil)
        case .minutes(let minutes):
            player.setSleepTimer(minutes: minutes)
        case .endOfSurah:
            player.setSleepTimer(minutes: nil)
            player.sleepAtEndOfSurah()
        }
        sleepChoice = ListenSleepChoice(option: option, chapter: option == .endOfSurah ? chapter : nil)
    }

    private func optionLabel(symbol: String, title: String, value: Text?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(MorePalette.gold)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(FSColor.text)
            Spacer(minLength: 8)
            if let value {
                value
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(MorePalette.secondaryText)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .accessibilityHidden(true)
            }
        }
    }
}
