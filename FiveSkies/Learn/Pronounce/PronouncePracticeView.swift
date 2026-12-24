import SwiftUI
import UIKit

/// "Practise this ayah": hear the reciter say the ayah, one word or a phrase, slowly if wanted and
/// as often as wanted, then record yourself and hear both back to back.
///
/// The Arabic is the stored ayah string, drawn whole; the word chips are slices of that same string
/// by its W2 ranges, shown only when the ayah lines up with the reciter's timings (rule W3).
/// Transliteration and meaning come only from `AyahAidsView`. No scoring and no speech recognition.
/// Works as a sheet or pushed on a navigation stack.
struct PronouncePracticeView: View {
    let ayah: Ayah
    /// "Surah name · Ayah n" (`AyahToolbarText.title`).
    let title: String

    @StateObject private var session: PronounceSession
    @StateObject private var recorder: PronounceRecorder
    @Environment(\.openURL) private var openURL

    init(ayah: Ayah, title: String) {
        self.ayah = ayah
        self.title = title
        _session = StateObject(wrappedValue: PronounceSession.live(ayah: ayah))
        _recorder = StateObject(wrappedValue: PronounceRecorder())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                PronounceAyahCard(session: session, player: session.player)
                stateContent
                AyahAidsCredits()
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
        .foregroundStyle(FSColor.text)
        .background(FSColor.ground.ignoresSafeArea())
        .accessibilityIdentifier("practiceScreen")
        .task {
            recorder.prepare()
            let recorderRef = recorder
            session.player.onFinished = { [weak recorderRef] in
                recorderRef?.reciterFinished()
            }
            session.player.onCutOff = { [weak recorderRef] in
                recorderRef?.reciterCutOff()
            }
            await session.load()
        }
        .onDisappear {
            session.close()
            recorder.tearDown()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PronounceText.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("practiceTitle")
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .accessibilityIdentifier("practiceSubtitle")
        }
    }

    // MARK: - States

    @ViewBuilder
    private var stateContent: some View {
        switch session.loadState {
        case .idle, .loading:
            HStack(spacing: 12) {
                ProgressView()
                    .tint(FSColor.accent)
                Text(PronounceText.loadingLine)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fsCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("practiceLoading")
        case .unavailable(let message):
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: message)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try again") {
                    Task { await session.load() }
                }
                .buttonStyle(FSAccentButtonStyle())
                .accessibilityIdentifier("practiceRetry")
                if !session.reciters.isEmpty {
                    PronounceReciterMenu(session: session)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fsCard()
            .accessibilityIdentifier("practiceUnavailable")
        case .ready:
            PronounceListenCard(session: session, player: session.player, recorder: recorder)
            if recorder.isAvailable {
                recordCard
            }
        }
    }

    // MARK: - Record and compare

    private var recordCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            FSGroupTitle(PronounceText.recordHeader)
            Button {
                if recorder.phase == .recording {
                    recorder.stopRecording()
                } else {
                    recorder.startRecording()
                }
            } label: {
                Label(
                    recorder.phase == .recording ? "Stop recording" : (recorder.hasRecording ? "Record again" : "Record yourself"),
                    systemImage: recorder.phase == .recording ? "stop.fill" : "mic.fill"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(FSAccentButtonStyle())
            .accessibilityIdentifier("practiceRecord")

            if recorder.phase == .recording {
                Text("Recording. Recite, then tap Stop recording.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("practiceRecordingNote")
            }

            if recorder.hasRecording, recorder.phase != .recording {
                PracticeRowButton(
                    title: recorder.compareStep == nil ? "Play the reciter, then me" : "Stop",
                    symbol: recorder.compareStep == nil ? "arrow.left.arrow.right" : "stop.fill",
                    identifier: "practiceCompare"
                ) {
                    if recorder.compareStep == nil {
                        recorder.beginCompare()
                        session.playOnce()
                    } else {
                        session.stop()
                        recorder.cancelCompare()
                    }
                }
                .disabled(!session.canPlay)
                PracticeRowButton(
                    title: recorder.phase == .playingMine && recorder.compareStep == nil ? "Stop" : "Play my recording",
                    symbol: recorder.phase == .playingMine && recorder.compareStep == nil ? "stop.fill" : "person.wave.2.fill",
                    identifier: "practicePlayMine"
                ) {
                    if recorder.phase == .playingMine {
                        recorder.cancelCompare()
                    } else {
                        recorder.cancelCompare()
                        recorder.playMine()
                    }
                }
                PracticeRowButton(title: "Delete my recording", symbol: "trash", identifier: "practiceDiscard") {
                    recorder.cancelCompare()
                    recorder.discard()
                }
            }

            if recorder.permissionDenied {
                VStack(alignment: .leading, spacing: 8) {
                    Text(PronounceText.micDeniedLine)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.error)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("practiceOpenSettings")
                }
                .accessibilityIdentifier("practiceMicDenied")
            }
            if recorder.failed {
                Text("The recording did not work. Try again.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.error)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(PronounceText.privacyLine)
                Text(PronounceText.noJudgeLine)
            }
            .font(.footnote)
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("practicePrivacy")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard()
        .accessibilityIdentifier("practiceRecordCard")
    }
}

// MARK: - The ayah and its words

/// The ayah, whole, with the word being recited coloured, then its aids, then one chip per word.
private struct PronounceAyahCard: View {
    @ObservedObject var session: PronounceSession
    @ObservedObject var player: PronouncePlayer

    // The font grows with the text size by itself.
    private let arabicSize: CGFloat = 30
    private let chipArabicSize: CGFloat = 24

    private var playingWord: Int? {
        session.playingWord(at: player.position, isPlaying: player.isPlaying)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(attributedText)
                .font(QuranPalette.arabicFont(size: arabicSize))
                .lineSpacing(arabicSize * 0.6)
                .foregroundStyle(FSColor.arabic)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, arabicSize * 0.2)
                .environment(\.layoutDirection, .rightToLeft)
                .quranSpeechLanguage("ar")
                .arabicSpeech(session.text.text)
                // No word of an ayah is broken in the middle.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .transaction { $0.animation = nil }
                .accessibilityIdentifier("practiceArabic")
            AyahAidsView(sura: session.ayah.sura, ayah: session.ayah.number, showsNotice: true)
            if session.hasWords {
                FSHairline()
                wordChips
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard()
    }

    /// The stored string as an AttributedString. The word being recited is coloured, the chosen
    /// words get a soft band. Ranges index this same string; nothing is rebuilt or joined.
    private var attributedText: AttributedString {
        let shown = session.text
        var attributed = AttributedString(shown.text)
        guard session.hasWords else { return attributed }
        let count = shown.wordCount
        let playing = playingWord
        for position in 1...max(count, 1) {
            let isPlaying = position == playing
            let isChosen = session.selection.includes(position, wordCount: count)
            guard isPlaying || isChosen, let range = shown.range(ofWord: position) else { continue }
            let offsets = shown.scalarOffsets(of: range)
            let scalars = attributed.unicodeScalars
            guard offsets.lowerBound >= 0, offsets.upperBound <= scalars.count, offsets.lowerBound < offsets.upperBound else {
                continue
            }
            let lower = scalars.index(scalars.startIndex, offsetBy: offsets.lowerBound)
            let upper = scalars.index(scalars.startIndex, offsetBy: offsets.upperBound)
            if isPlaying {
                attributed[lower..<upper].foregroundColor = FSColor.accent
            }
            attributed[lower..<upper].backgroundColor = FSColor.accent.opacity(isPlaying ? 0.2 : 0.1)
        }
        return attributed
    }

    private var wordChips: some View {
        let count = session.text.wordCount
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(1...max(count, 1)), id: \.self) { position in
                        chip(position, count: count)
                            .id(position)
                    }
                }
                .padding(.vertical, 2)
            }
            .environment(\.layoutDirection, .rightToLeft)
            .onChange(of: session.selection.word) { _, word in
                proxy.scrollTo(word, anchor: .center)
            }
        }
        .accessibilityIdentifier("practiceWords")
    }

    private func chip(_ position: Int, count: Int) -> some View {
        let isChosen = session.selection.includes(position, wordCount: count)
        let isPlaying = position == playingWord
        let shape = RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous)
        return Button {
            session.tapWord(position)
        } label: {
            VStack(spacing: 2) {
                Text(verbatim: slice(position))
                    .font(QuranPalette.arabicFont(size: chipArabicSize))
                    .foregroundStyle(isPlaying ? FSColor.accent : FSColor.arabic)
                    .fixedSize()
                    .environment(\.layoutDirection, .rightToLeft)
                Text(verbatim: String(position))
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minWidth: 48, minHeight: 56)
            .background(shape.fill(isChosen || isPlaying ? FSColor.emphasisFill : FSColor.ground))
            .overlay(shape.strokeBorder(isChosen || isPlaying ? FSColor.accent : FSColor.hairline, lineWidth: isChosen ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
        .accessibilityLabel("Word \(position) of \(count)")
        .accessibilityHint("Plays this word")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("practiceWord-\(position)")
    }

    /// The word's slice of the stored string by its W2 range, with nothing trimmed or added
    /// (the same rule as the Words sheet).
    private func slice(_ position: Int) -> String {
        guard let range = session.text.range(ofWord: position) else { return "" }
        return String(session.text.text.unicodeScalars[range])
    }
}

// MARK: - Listening controls

private struct PronounceListenCard: View {
    @ObservedObject var session: PronounceSession
    @ObservedObject var player: PronouncePlayer
    @ObservedObject var recorder: PronounceRecorder

    private var isBusy: Bool { player.isActive }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FSGroupTitle(PronounceText.listenHeader)

            if session.hasWords {
                PracticeChoiceRow(
                    choices: PracticeMode.allCases.map { PracticeChoice(id: $0.rawValue, title: $0.rawValue, spoken: $0.rawValue) },
                    selectedID: session.selection.mode.rawValue,
                    identifierPrefix: "practiceMode"
                ) { id in
                    if let mode = PracticeMode(rawValue: id) {
                        session.setMode(mode)
                    }
                }
            } else {
                Text(PronounceText.ayahOnlyLine)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("practiceAyahOnly")
            }

            Text(verbatim: session.selection.summary(wordCount: session.wordCount))
                .font(.headline.weight(.bold))
                .foregroundStyle(FSColor.text)
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("practiceSummary")

            HStack(spacing: 12) {
                if session.hasWords, session.selection.mode == .word {
                    stepButton(title: "Back", symbol: "backward.end.fill", amount: -1, identifier: "practiceBack")
                }
                Button {
                    recorder.cancelCompare()
                    session.toggle()
                } label: {
                    Label(isBusy ? "Stop" : "Play", systemImage: isBusy ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(FSAccentButtonStyle())
                .disabled(!session.canPlay || recorder.phase == .recording)
                .accessibilityIdentifier("practicePlay")
                if session.hasWords, session.selection.mode == .word {
                    stepButton(title: "Next", symbol: "forward.end.fill", amount: 1, identifier: "practiceNext")
                }
            }

            if player.phase == .failed {
                Text(PronounceText.audioFailedLine)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("practiceAudioFailed")
            }

            FSHairline()

            Text("Speed")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(FSColor.secondary)
            PracticeChoiceRow(
                choices: PracticeRate.choices.map {
                    PracticeChoice(id: PracticeRate.label($0), title: PracticeRate.label($0), spoken: PracticeRate.spokenLabel($0))
                },
                selectedID: PracticeRate.label(session.rate),
                identifierPrefix: "practiceRate"
            ) { id in
                if let rate = PracticeRate.choices.first(where: { PracticeRate.label($0) == id }) {
                    session.setRate(rate)
                }
            }

            Toggle(isOn: Binding(get: { session.loops }, set: { session.setLoops($0) })) {
                Text("Repeat until I stop")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
            }
            .tint(FSColor.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("practiceRepeat")

            FSHairline()
            PronounceReciterMenu(session: session)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard()
        .sensoryFeedback(.selection, trigger: session.selection)
        .accessibilityIdentifier("practiceListenCard")
    }

    private func stepButton(title: String, symbol: String, amount: Int, identifier: String) -> some View {
        Button {
            recorder.cancelCompare()
            session.step(by: amount)
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.heavy))
                .foregroundStyle(FSColor.accent)
                .frame(width: 48, height: 44)
                .background(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
        .disabled(recorder.phase == .recording)
        .accessibilityLabel(amount > 0 ? "Next word" : "Previous word")
        .accessibilityIdentifier(identifier)
    }
}

/// The reciter's credit (D9) and a menu to try another reciter on this screen.
private struct PronounceReciterMenu: View {
    @ObservedObject var session: PronounceSession

    var body: some View {
        Menu {
            ForEach(session.reciters) { reciter in
                Button {
                    session.choose(reciter)
                } label: {
                    Text(verbatim: Self.menuLine(reciter))
                }
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reciter")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FSColor.secondary)
                    Text(verbatim: session.credit ?? "Choose a reciter")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("practiceReciter")
    }

    /// The name as the API gives it, the style when there is one, and the follow along label
    /// for reciters measured as word by word.
    static func menuLine(_ reciter: Reciter) -> String {
        var line = reciter.name
        if let style = reciter.style, !style.isEmpty {
            line += " (\(style))"
        }
        if ReciterHighlight.isWordByWord(reciter.id) {
            line += " \u{00B7} " + ReciterHighlight.wordByWordLabel
        }
        return line
    }
}

// MARK: - Small parts

struct PracticeChoice: Identifiable, Equatable {
    let id: String
    let title: String
    /// What VoiceOver reads.
    let spoken: String
}

/// A row of equal choices, one chosen. Stacks when the text is too large to sit side by side.
private struct PracticeChoiceRow: View {
    let choices: [PracticeChoice]
    let selectedID: String
    let identifierPrefix: String
    let onSelect: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(spacing: 8) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        ForEach(choices) { choice in
            let isSelected = choice.id == selectedID
            let shape = RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous)
            Button {
                onSelect(choice.id)
            } label: {
                Text(verbatim: choice.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isSelected ? FSColor.onAccent : FSColor.text)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(shape.fill(isSelected ? FSColor.accent : FSColor.ground))
                    .overlay(shape.strokeBorder(isSelected ? FSColor.accent : FSColor.hairline, lineWidth: 1))
                    .contentShape(shape)
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
            .accessibilityLabel(choice.spoken)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("\(identifierPrefix)-\(choice.id)")
        }
    }
}

/// A full width secondary button with an icon.
private struct PracticeRowButton: View {
    let title: String
    let symbol: String
    let identifier: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous)
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.body.weight(.bold))
                    .foregroundStyle(FSColor.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(shape.fill(FSColor.ground))
            .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityIdentifier(identifier)
    }
}
