import SwiftUI

/// The play modes on the player's Play options page (docs/LEARN_LISTEN_PLAN.md section 3).
/// The three presets come first. One Custom row opens the detailed modes: when this surah ends,
/// repeat each ayah, recite after me, read the meaning and pause for prayer.
/// The options that follow single ayahs need timings, so they are greyed with a short note when
/// there are none. Reading the meaning also needs a translation chosen in Aa.
struct ListenPlayModesSection: View {
    static let meaningTitle = "Read the meaning after each ayah"
    static let meaningNote = "English voice reads your chosen translation"
    static let meaningNeedsTranslation = "Choose a translation in Aa first"

    @EnvironmentObject private var player: ListenPlayer
    @EnvironmentObject private var quran: QuranStore

    let item: NowPlayingItem
    /// False when no translation is chosen, so there is no meaning to read. Passed by the lead.
    var hasTranslation = true
    /// Called after the Understand preset is applied, so the reader can turn on meaning and
    /// transliteration. Wired by the lead; nil does nothing.
    var onReadingAids: (() -> Void)? = nil

    @State private var picks = 0
    /// Whether the detailed modes are showing under the Custom row.
    @State private var showsCustom = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            presetsSection

            customRow

            if showsCustom {
                customDetail
            }
        }
        .sensoryFeedback(.selection, trigger: picks)
        .onAppear {
            if ListenModesDisclosure.startsOpen(preset: ListenPreset.matching(player.modes)) {
                showsCustom = true
            }
        }
    }

    // MARK: - Custom

    /// The one row that opens and closes the detailed modes. It shows as chosen when the saved
    /// modes match no preset.
    private var customRow: some View {
        let isCustom = ListenPreset.matching(player.modes) == nil
        return Button {
            picks += 1
            showsCustom.toggle()
        } label: {
            HStack(spacing: 14) {
                optionIcon("slider.horizontal.3")
                Text("Custom")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Spacer(minLength: 8)
                if isCustom {
                    Text("On")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MorePalette.goldLight)
                }
                Image(systemName: showsCustom ? "chevron.up" : "chevron.down")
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
        .accessibilityLabel("Custom")
        .accessibilityValue(Text(verbatim: ListenModesDisclosure.spokenValue(isCustom: isCustom, isOpen: showsCustom)))
        .accessibilityHint("Shows or hides the detailed play modes")
        .accessibilityAddTraits(isCustom ? .isSelected : [])
        .accessibilityIdentifier("presetCustom")
    }

    /// The detailed modes. The `playModes` identifier stays on the card that holds them.
    private var customDetail: some View {
        VStack(spacing: 0) {
            surahEndMenu
            if case .playSet(let first, let last) = player.modes.surahEnd {
                divider
                setPicker(title: "From", symbol: "arrow.right.to.line", selection: first, identifier: "playerSetFirst") { chosen in
                    player.modes.surahEnd = ListenSetRange.changingFirst(chosen, last: last)
                }
                divider
                setPicker(title: "To", symbol: "arrow.left.to.line", selection: last, identifier: "playerSetLast") { chosen in
                    player.modes.surahEnd = ListenSetRange.changingLast(chosen, first: first)
                }
            }
            divider
            timedOptions
            divider
            toggleRow(
                symbol: "moon.stars.fill",
                title: "Pause for prayer",
                isOn: Binding(
                    get: { player.modes.pausesForPrayer },
                    set: { player.modes.pausesForPrayer = $0 }
                ),
                identifier: "playerPauseForPrayer"
            )
            .accessibilityHint("Pauses when a prayer time comes and offers to resume")
        }
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("playModes")
    }

    // MARK: - Quick start presets

    private var presetsSection: some View {
        let selected = ListenPreset.matching(player.modes)
        return VStack(alignment: .leading, spacing: 10) {
            MoreCaption(text: "Quick start")
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("presetsHeader")

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ForEach(ListenPreset.allCases, id: \.self) { preset in
                        presetButton(preset, selected: selected == preset, stacked: true)
                    }
                }
                VStack(spacing: 8) {
                    ForEach(ListenPreset.allCases, id: \.self) { preset in
                        presetButton(preset, selected: selected == preset, stacked: false)
                    }
                }
            }

            Text(verbatim: selected?.subtitle ?? ListenModesDisclosure.customSubtitle)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("presetSubtitle")

            if let note = presetNote {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                    Text(verbatim: note)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(MorePalette.secondaryText)
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("presetNote")
            }
        }
    }

    private func presetEnabled(_ preset: ListenPreset) -> Bool {
        if preset.needsTimings && !player.timingsAvailable { return false }
        if preset.needsTranslation && !hasTranslation { return false }
        return true
    }

    /// Why a preset is greyed: no timings first, since that covers both timed presets.
    private var presetNote: String? {
        if !player.timingsAvailable { return ListenPlayModeText.timingsNote }
        if !hasTranslation { return Self.meaningNeedsTranslation }
        return nil
    }

    private func presetHint(_ preset: ListenPreset) -> String {
        if preset.needsTimings && !player.timingsAvailable { return ListenPlayModeText.timingsNote }
        if preset.needsTranslation && !hasTranslation { return Self.meaningNeedsTranslation }
        return preset.subtitle
    }

    private func applyPreset(_ preset: ListenPreset) {
        picks += 1
        player.modes = preset.applied(to: player.modes)
        if preset.showsReadingAids {
            onReadingAids?()
        }
    }

    private func presetButton(_ preset: ListenPreset, selected: Bool, stacked: Bool) -> some View {
        let enabled = presetEnabled(preset)
        return Button {
            applyPreset(preset)
        } label: {
            presetLabel(preset, selected: selected, stacked: stacked)
                .foregroundStyle(selected ? FSColor.onAccent : FSColor.text)
                .padding(.horizontal, 8)
                .padding(.vertical, stacked ? 12 : 10)
                .frame(maxWidth: .infinity, minHeight: stacked ? 64 : 48)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
                            .fill(MorePalette.goldGradient)
                    }
                }
                .moreGlass(.dark, cornerRadius: MoreMetrics.controlRadius)
                .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(Text(verbatim: preset.title))
        .accessibilityHint(Text(verbatim: presetHint(preset)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(preset.identifier)
    }

    @ViewBuilder
    private func presetLabel(_ preset: ListenPreset, selected: Bool, stacked: Bool) -> some View {
        let iconColor = selected ? MorePalette.ink : MorePalette.gold
        if stacked {
            VStack(spacing: 6) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
                Text(verbatim: preset.title)
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        } else {
            HStack(spacing: 12) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(iconColor)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text(verbatim: preset.title)
                    .font(.headline.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - When this surah ends

    private var surahEndMenu: some View {
        let current = player.modes.surahEnd
        return Menu {
            endChoice(.stop, title: ListenPlayModeText.surahEnd(.stop), current: current)
            endChoice(.playNext, title: ListenPlayModeText.surahEnd(.playNext), current: current)
            Menu {
                ForEach(PlayModes.surahRepeatChoices, id: \.self) { times in
                    endChoice(.repeatSurah(times: times), title: ListenPlayModeText.repeatSurah(times), current: current)
                }
            } label: {
                if case .repeatSurah = current {
                    Label("Repeat this surah", systemImage: "checkmark")
                } else {
                    Text("Repeat this surah")
                }
            }
            Button {
                picks += 1
                if case .playSet = current {
                    return
                }
                player.modes.surahEnd = ListenSetRange.starting(at: item.chapter)
            } label: {
                if case .playSet = current {
                    Label("Play surahs from A to B", systemImage: "checkmark")
                } else {
                    Text("Play surahs from A to B")
                }
            }
        } label: {
            HStack(spacing: 14) {
                optionIcon("forward.end.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text("When this surah ends")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(FSColor.text)
                    Text(verbatim: ListenPlayModeText.surahEnd(current))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MorePalette.goldLight)
                }
                Spacer(minLength: 8)
                chevrons
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("When this surah ends")
        .accessibilityValue(Text(verbatim: ListenPlayModeText.surahEnd(current)))
        .accessibilityIdentifier("playerSurahEnd")
    }

    private func endChoice(_ action: SurahEndAction, title: String, current: SurahEndAction) -> some View {
        Button {
            picks += 1
            player.modes.surahEnd = action
        } label: {
            if action == current {
                Label(title, systemImage: "checkmark")
            } else {
                Text(verbatim: title)
            }
        }
    }

    private func setPicker(
        title: String,
        symbol: String,
        selection: Int,
        identifier: String,
        choose: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 14) {
            optionIcon(symbol)
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(FSColor.text)
            Spacer(minLength: 8)
            Picker(title, selection: Binding(
                get: { selection },
                set: { value in
                    picks += 1
                    choose(value)
                }
            )) {
                ForEach(surahChoices) { choice in
                    Text(verbatim: choice.title).tag(choice.number)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(MorePalette.goldLight)
            .accessibilityLabel(Text(title == "From" ? "First surah" : "Last surah"))
            .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// "1. Al-Fatihah" from the bundled metadata, or "Surah 1" if it has not loaded.
    private var surahChoices: [ListenSurahChoice] {
        let suras = quran.suras
        if suras.isEmpty {
            return ListenSetRange.chapters.map { ListenSurahChoice(number: $0, title: "Surah \($0)") }
        }
        return suras.map { ListenSurahChoice(number: $0.number, title: "\($0.number). \($0.transliteratedName)") }
    }

    // MARK: - Options that need timings

    private var timedOptions: some View {
        let available = player.timingsAvailable
        return VStack(spacing: 0) {
            ayahRepeatMenu
            divider
            toggleRow(
                symbol: "mic.fill",
                title: "Recite after me",
                isOn: Binding(
                    get: { player.modes.reciteAfterMe },
                    set: { player.modes.reciteAfterMe = $0 }
                ),
                needsTimings: true,
                identifier: "playerReciteAfterMe"
            )
            .accessibilityHint("After each ayah, waits as long as the ayah lasted so you can recite it")
            divider
            toggleRow(
                symbol: "text.bubble.fill",
                title: Self.meaningTitle,
                note: hasTranslation ? Self.meaningNote : Self.meaningNeedsTranslation,
                isOn: Binding(
                    get: { player.modes.readsMeaning },
                    set: { player.modes.readsMeaning = $0 }
                ),
                needsTimings: true,
                allowed: hasTranslation,
                identifier: "playerReadMeaning"
            )
            .accessibilityHint(Text(meaningHint(timingsAvailable: available)))
            ListenMeaningVoiceRow(readsMeaning: player.modes.readsMeaning)
            if !available {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                    Text(ListenPlayModeText.timingsNote)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(MorePalette.secondaryText)
                .padding(.leading, 52)
                .padding(.trailing, 16)
                .padding(.bottom, 12)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("playerTimingsNote")
            }
        }
    }

    private var ayahRepeatMenu: some View {
        let available = player.timingsAvailable
        let current = player.modes.ayahRepeat
        return Menu {
            ForEach(PlayModes.ayahRepeatChoices, id: \.self) { count in
                Button {
                    picks += 1
                    player.modes.ayahRepeat = count
                } label: {
                    if count == current {
                        Label(ListenPlayModeText.ayahRepeat(count), systemImage: "checkmark")
                    } else {
                        Text(verbatim: ListenPlayModeText.ayahRepeat(count))
                    }
                }
            }
        } label: {
            HStack(spacing: 14) {
                optionIcon("repeat.1")
                Text("Repeat each ayah")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Spacer(minLength: 8)
                Text(verbatim: ListenPlayModeText.ayahRepeat(current))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                chevrons
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .disabled(!available)
        .opacity(available ? 1 : 0.45)
        .accessibilityLabel("Repeat each ayah")
        .accessibilityValue(Text(verbatim: ListenPlayModeText.ayahRepeat(current)))
        .accessibilityHint(Text(available ? "" : ListenPlayModeText.timingsNote))
        .accessibilityIdentifier("playerAyahRepeat")
    }

    private func meaningHint(timingsAvailable: Bool) -> String {
        if !hasTranslation { return Self.meaningNeedsTranslation }
        if !timingsAvailable { return ListenPlayModeText.timingsNote }
        return "After each ayah, an English voice reads its meaning, then the recitation goes on"
    }

    // MARK: - Rows

    private func toggleRow(
        symbol: String,
        title: String,
        note: String? = nil,
        isOn: Binding<Bool>,
        needsTimings: Bool = false,
        allowed: Bool = true,
        identifier: String
    ) -> some View {
        let enabled = allowed && (!needsTimings || player.timingsAvailable)
        return Toggle(isOn: Binding(
            get: { isOn.wrappedValue },
            set: { value in
                picks += 1
                isOn.wrappedValue = value
            }
        )) {
            HStack(spacing: 14) {
                optionIcon(symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note {
                        Text(verbatim: note)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(MorePalette.gold)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
    }

    private func optionIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(MorePalette.gold)
            .frame(width: 22)
            .accessibilityHidden(true)
    }

    private var chevrons: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption.weight(.bold))
            .foregroundStyle(MorePalette.secondaryText)
            .accessibilityHidden(true)
    }

    private var divider: some View {
        Divider()
            .overlay(FSColor.hairline)
            .padding(.leading, 52)
    }
}

/// One line under "Read the meaning after each ayah": "Voice: Five Skies voice" with its state,
/// and a button that opens the app's one Voice screen (`NarrationVoiceSheet`), where the voice
/// can be downloaded, tried or deleted. The first time the meaning is turned on while the voice
/// is not downloaded, the one-time download offer is shown.
private struct ListenMeaningVoiceRow: View {
    /// The switch above this row.
    let readsMeaning: Bool

    @ObservedObject private var narration = NarrationPlayer.shared
    /// Watched so the line changes while the voice downloads, and when it is ready or deleted.
    @ObservedObject private var studio = StudioVoiceStore.shared
    @State private var showsVoice = false
    @State private var showsVoiceOffer = false

    init(readsMeaning: Bool) {
        self.readsMeaning = readsMeaning
    }

    private var status: String {
        StudioVoice.playerRow(isBuiltIn: StudioVoiceSupport.isBuiltIn, state: studio.state)
    }

    var body: some View {
        Button {
            narration.refreshVoices()
            showsVoice = true
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: status)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(MorePalette.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(verbatim: "Open")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(MorePalette.gold)
            }
            .padding(.leading, 52)
            .padding(.trailing, 16)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: status))
        .accessibilityHint(Text(verbatim: "Opens the Voice screen"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("playerMeaningVoice")
        .sheet(isPresented: $showsVoice) {
            NarrationVoiceSheet()
        }
        .sheet(isPresented: $showsVoiceOffer) {
            NarrationVoiceOfferSheet()
        }
        .onChange(of: readsMeaning) { _, isOn in
            guard isOn else { return }
            if NarrationVoiceOffer.take(isOffered: StudioVoiceSupport.isOffered, state: studio.state) {
                showsVoiceOffer = true
            }
        }
    }
}

/// One surah in the "from" and "to" pickers.
struct ListenSurahChoice: Identifiable {
    let number: Int
    let title: String

    var id: Int { number }
}

/// How the Custom row behaves and what the player's Play options row says. Pure, for tests.
enum ListenModesDisclosure {
    static let customTitle = "Custom"
    static let customSubtitle = "Custom uses the play modes you set below"

    /// The detailed modes start open only when the saved modes match no preset.
    static func startsOpen(preset: ListenPreset?) -> Bool {
        preset == nil
    }

    /// What the Play options row shows: the preset's name, or Custom.
    static func summary(preset: ListenPreset?) -> String {
        preset?.title ?? customTitle
    }

    /// What VoiceOver reads after "Custom".
    static func spokenValue(isCustom: Bool, isOpen: Bool) -> String {
        let state = isOpen ? "Showing the play modes" : "Play modes hidden"
        return isCustom ? "On. \(state)" : state
    }
}

/// "Start over": plays this surah again from the beginning. Shows where playback resumed from.
struct ListenStartOverRow: View {
    @EnvironmentObject private var player: ListenPlayer

    @State private var restarts = 0

    var body: some View {
        Button {
            restarts += 1
            player.startOver()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(MorePalette.gold)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text("Start over")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                Spacer(minLength: 8)
                if let resumed = player.resumedFrom {
                    Text(verbatim: "Resumed at \(ListenTimeFormat.clock(resumed))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(MorePalette.secondaryText)
                        .accessibilityIdentifier("playerResumedFrom")
                }
            }
            .padding(.horizontal, MoreMetrics.cardPadding)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: restarts)
        .accessibilityHint("Plays this surah again from the beginning")
        .accessibilityIdentifier("playerStartOver")
    }
}
