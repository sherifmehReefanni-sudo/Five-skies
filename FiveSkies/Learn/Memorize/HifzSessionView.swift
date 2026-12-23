import SwiftUI

/// "Today: new ayahs". One step at a time, one main button per step:
/// listen (the reciter plays the ayah a set number of times), recite (the words are covered a
/// little more each round), check (see the ayah, then mark yourself). Once two ayahs are in
/// hand they are recited joined before the next one.
///
/// Sound comes only from the app's one `ListenPlayer`, through its own ayah repeat and
/// "recite after me" modes: the player stops by itself after each play, and this screen either
/// lets it go on or keeps it paused once the count is reached. The reader's own play modes are
/// put back when the screen closes (`HifzBorrowedModes`). The Arabic is always `Ayah.displayText` from the store.
struct HifzSessionView: View {
    let sura: Sura
    let length: HifzSessionLength
    @ObservedObject var progress: MemorizeProgressStore

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var player: ListenPlayer
    @Environment(\.appClock) private var clock
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fsSkin) private var skin

    @AppStorage(SurahReaderView.textSizeKey) private var textSize: Double = SurahReaderView.defaultTextSize
    @AppStorage(HifzRepeat.storageKey) private var repeatCount: Int = HifzRepeat.fallback

    @StateObject private var listen = QuranListenModel(catalog: ListenCatalogFactory.live())

    private enum Phase {
        case listen
        case recite
        case check
    }

    private enum AudioKind {
        /// One ayah, played `repeatCount` times.
        case repeatAyah
        /// A run of ayahs, played once, ending after `last`.
        case range(last: Int)
    }

    @State private var steps: [HifzSessionStep] = []
    @State private var didPlan = false
    @State private var index = 0
    @State private var phase: Phase = .listen
    @State private var level: HifzHideLevel = .everySecond
    @State private var isPeeking = false
    @State private var startedAt: Date?
    @State private var isFinished = false
    /// Learn steps passed, and how many of them ended with "Knew it".
    @State private var worked = 0
    @State private var learned = 0
    @State private var marks = 0

    @State private var isListening = false
    @State private var audioKind: AudioKind = .repeatAyah
    @State private var playsDone = 0
    @State private var audioNote: String?
    /// True once this screen has set its own play modes.
    @State private var hasBorrowed = false
    /// The word ranges of this step's ayahs, by ayah number. Worked out once a step, because the
    /// player redraws this screen many times a second.
    @State private var stepWords: [Int: HifzWords] = [:]

    @State private var flagTarget: Ayah?

    private var size: CGFloat {
        CGFloat(min(max(textSize, SurahReaderView.textSizeRange.lowerBound), SurahReaderView.textSizeRange.upperBound))
    }

    private var repeats: Int {
        HifzRepeat.stored(repeatCount)
    }

    private var step: HifzSessionStep? {
        steps.indices.contains(index) ? steps[index] : nil
    }

    private func ayahs(_ numbers: [Int]) -> [Ayah] {
        let all = quran.ayahs(inSura: sura.number)
        return numbers.compactMap { number in
            all.indices.contains(number - 1) ? all[number - 1] : nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if isFinished || (didPlan && steps.isEmpty) {
                    finishedCard
                } else if let step {
                    stepBody(step)
                    AyahAidsCredits()
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: marks)
        .sheet(item: $flagTarget) { ayah in
            HifzFlagSheet(ref: ayah.ref, words: HifzWords(text: ayah.displayText), size: size, progress: progress)
        }
        .onAppear {
            plan()
        }
        .onDisappear {
            releasePlayer()
        }
        // It plays and stops the recitation itself, so the mini player stays away. A recitation
        // this session did not start (from the lock screen, say) keeps its bar.
        .ownAudioControls(.recitation, isOn: isListening || !recitationIsHeard)
        .onChange(of: player.isWaitingForListener) { _, waiting in
            playerStoppedAfterAyah(waiting)
        }
        .onChange(of: player.currentAyah) { _, ayah in
            playerMoved(to: ayah)
        }
        .onChange(of: player.state) { _, state in
            playerStateChanged(state)
        }
    }

    // MARK: - Plan and movement

    private func plan() {
        guard !didPlan else { return }
        didPlan = true
        let known = progress.knownAyahs(inSura: sura.number)
        let new = HifzSessionPlan.newAyahs(ayahCount: sura.ayahCount, known: known, limit: length.mostNewAyahs)
        steps = HifzSessionPlan.steps(newAyahs: new, anchor: HifzSessionPlan.anchor(firstNew: new.first, known: known))
        index = 0
        startedAt = clock.now()
        resetStep()
        listen.loadIfNeeded()
        // A surah still playing from the Quran tab would talk over the session.
        if recitationIsHeard {
            player.pause()
        }
    }

    private var recitationIsHeard: Bool {
        player.state == .playing || player.state == .loading
    }

    private func resetStep() {
        isPeeking = false
        audioNote = nil
        playsDone = 0
        level = .everySecond
        stepWords = Dictionary(uniqueKeysWithValues: ayahs(step?.ayahs ?? []).map { ayah in
            (ayah.number, HifzWords(text: ayah.displayText))
        })
        if let step, step.isChain {
            phase = .recite
        } else {
            phase = .listen
        }
    }

    private func advance(now: Date) {
        let next = index + 1
        guard steps.indices.contains(next) else {
            isFinished = true
            return
        }
        if !steps[next].isChain,
           !length.allowsAnother(done: worked, startedAt: startedAt ?? now, now: now) {
            isFinished = true
            return
        }
        index = next
        resetStep()
    }

    private func grade(_ grade: HifzGrade) {
        guard let step else { return }
        let now = clock.now()
        marks += 1
        stopAudio()
        switch step {
        case .learn(let ayah):
            progress.recordGrade(AyahRef(sura: sura.number, aya: ayah), grade: grade, at: now)
            if grade == .notYet {
                resetStep()
                return
            }
            worked += 1
            if grade == .knewIt {
                learned += 1
            }
        case .chain:
            progress.recordActivity(at: now)
            if grade == .notYet {
                resetStep()
                return
            }
        }
        advance(now: now)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            MoreCaption(text: HifzText.todayNew)
            Text(verbatim: sura.transliteratedName)
                .font(FSFont.display(skin, size: 34, relativeTo: .largeTitle))
                .foregroundStyle(FSColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("hifzSessionTitle")
            if !isFinished, let step {
                Text(verbatim: stepLine(step))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityIdentifier("hifzSessionStep")
            }
        }
    }

    private func stepLine(_ step: HifzSessionStep) -> String {
        let place = "Step \(index + 1) of \(steps.count)"
        switch step {
        case .learn(let ayah):
            return "Ayah \(ayah) · \(place)"
        case .chain(let list):
            return "\(HifzText.chainTitle(list)) · \(place)"
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private func stepBody(_ step: HifzSessionStep) -> some View {
        let list = ayahs(step.ayahs)
        if list.isEmpty {
            Text("These ayahs could not be found.")
                .font(.headline)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fsCard(padding: 0, cornerRadius: FSRadius.large)
        } else {
            phaseTitle(step)
            ForEach(list) { ayah in
                ayahCard(ayah, step: step)
            }
            controls(step, ayahs: list)
        }
    }

    private func phaseTitle(_ step: HifzSessionStep) -> some View {
        let text: String
        switch phase {
        case .listen:
            text = "Listen and follow the words"
        case .recite:
            text = step.isChain ? "Recite them joined, from memory" : "Now recite it yourself"
        case .check:
            text = "Check, then mark how it went"
        }
        return Text(text)
            .font(.headline.weight(.bold))
            .foregroundStyle(FSColor.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("hifzPhase")
    }

    private func hiddenWords(for words: HifzWords, step: HifzSessionStep) -> Set<Int> {
        guard phase == .recite, !isPeeking else { return [] }
        let shown: HifzHideLevel = step.isChain ? .hideAll : level
        return shown.hiddenWords(wordCount: words.count)
    }

    private func ayahCard(_ ayah: Ayah, step: HifzSessionStep) -> some View {
        let words = stepWords[ayah.number] ?? HifzWords(text: ayah.displayText)
        let hidden = hiddenWords(for: words, step: step)
        return VStack(alignment: .leading, spacing: 12) {
            HifzAyahText(words: words, size: size, hidden: hidden, flagged: progress.flagged(for: ayah.ref))
                .accessibilityIdentifier("hifzAyahText-\(ayah.number)")

            // The aids go with the words: shown while every word is shown.
            if hidden.isEmpty {
                AyahAidsView(sura: ayah.sura, ayah: ayah.number)
            }

            HStack(spacing: 8) {
                if phase == .check {
                    HifzQuietButton(title: "Flag a word", symbol: "flag", identifier: "hifzFlag-\(ayah.number)") {
                        flagTarget = ayah
                    }
                }
                Spacer(minLength: 4)
                AyahNumberMarker(number: ayah.number)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: 0, cornerRadius: FSRadius.large)
        .accessibilityIdentifier("hifzAyah-\(ayah.number)")
    }

    @ViewBuilder
    private func controls(_ step: HifzSessionStep, ayahs list: [Ayah]) -> some View {
        switch phase {
        case .listen:
            listenControls(step)
        case .recite:
            reciteControls(step, ayahs: list)
        case .check:
            VStack(spacing: 10) {
                HifzGradeButtons(identifiers: ["hifzNotYet", "hifzAlmost", "hifzKnewIt"]) { value in
                    grade(value)
                }
                Text("\"Not yet\" keeps you on this step. There is no rush.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Listen

    @ViewBuilder
    private func listenControls(_ step: HifzSessionStep) -> some View {
        let ayah = step.ayahs.first ?? 1
        VStack(spacing: 10) {
            if isListening {
                listeningStatus
                HifzPrimaryButton(title: "Stop", symbol: "stop.fill", identifier: "hifzStop") {
                    stopAudio()
                }
            } else {
                HifzPrimaryButton(
                    title: repeats == 1 ? "Listen once" : "Listen \(repeats) times",
                    symbol: "play.fill",
                    identifier: "hifzListen"
                ) {
                    startRepeat(ayah: ayah)
                }
            }
            audioMessages

            HStack(spacing: 4) {
                Menu {
                    ForEach(HifzRepeat.choices, id: \.self) { choice in
                        Button {
                            repeatCount = choice
                        } label: {
                            if choice == repeats {
                                Label("\(choice) times", systemImage: "checkmark")
                            } else {
                                Text("\(choice) times")
                            }
                        }
                    }
                } label: {
                    Label("Repeats: \(repeats)", systemImage: "repeat")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FSColor.accentSmallText)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .disabled(isListening)
                .accessibilityIdentifier("hifzRepeatMenu")
                Spacer(minLength: 4)
                HifzQuietButton(title: "Skip to reciting", symbol: "chevron.right", identifier: "hifzSkipListen") {
                    stopAudio()
                    phase = .recite
                }
            }
        }
    }

    private var listeningStatus: some View {
        let line: String
        if listen.fetchingChapter != nil || player.state == .loading {
            line = "Loading the recitation"
        } else {
            line = "Playing \(min(playsDone + 1, repeats)) of \(repeats)"
        }
        return HStack(spacing: 8) {
            Image(systemName: "waveform")
                .foregroundStyle(FSColor.accent)
                .accessibilityHidden(true)
            Text(verbatim: line)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(FSColor.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hifzListening")
    }

    @ViewBuilder
    private var audioMessages: some View {
        if let problem = listen.problem {
            audioMessage(problem.message)
        } else if let audioNote {
            audioMessage(audioNote)
        }
    }

    private func audioMessage(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityIdentifier("hifzAudioNote")
    }

    // MARK: - Recite

    @ViewBuilder
    private func reciteControls(_ step: HifzSessionStep, ayahs list: [Ayah]) -> some View {
        VStack(spacing: 10) {
            if !step.isChain {
                Picker("Words shown", selection: $level) {
                    ForEach(HifzHideLevel.allCases) { choice in
                        Text(choice.title)
                            .tag(choice)
                            .accessibilityLabel(Text(choice.detail))
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
                .accessibilityIdentifier("hifzLevel")
                Text(verbatim: level.detail)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if !step.isChain, let harder = level.harder {
                HifzPrimaryButton(title: "Hide more words", symbol: "eye.slash", identifier: "hifzHideMore") {
                    isPeeking = false
                    level = harder
                }
            } else {
                HifzPrimaryButton(
                    title: step.isChain ? "Show the ayahs" : "Show the ayah",
                    symbol: "eye",
                    identifier: "hifzReveal"
                ) {
                    stopAudio()
                    isPeeking = false
                    phase = .check
                }
            }

            if step.isChain, isListening {
                listeningStatusForRange
            }
            audioMessages

            HStack(spacing: 4) {
                HifzQuietButton(
                    title: isPeeking ? "Cover again" : "Peek",
                    symbol: isPeeking ? "eye.slash" : "eye",
                    identifier: "hifzPeek"
                ) {
                    isPeeking.toggle()
                }
                Spacer(minLength: 4)
                if step.isChain, let first = list.first, let last = list.last {
                    HifzQuietButton(
                        title: isListening ? "Stop" : "Hear them joined",
                        symbol: isListening ? "stop.fill" : "play.fill",
                        identifier: "hifzHearJoined"
                    ) {
                        if isListening {
                            stopAudio()
                        } else {
                            startRange(first: first.number, last: last.number)
                        }
                    }
                } else if !step.isChain {
                    HifzQuietButton(title: "Listen again", symbol: "arrow.counterclockwise", identifier: "hifzListenAgain") {
                        isPeeking = false
                        phase = .listen
                    }
                }
            }
        }
    }

    private var listeningStatusForRange: some View {
        Text(listen.fetchingChapter != nil || player.state == .loading ? "Loading the recitation" : "Playing")
            .font(.footnote.weight(.bold))
            .foregroundStyle(FSColor.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Finished

    private var finishedCard: some View {
        let due = progress.dueForReview(now: clock.now()).count
        let streak = progress.streak(now: clock.now())
        let line: String
        if steps.isEmpty {
            line = "Every ayah of this surah is marked known. Choose the next surah when you are ready."
        } else if learned == 1 {
            line = "1 new ayah marked known today."
        } else if learned > 1 {
            line = "\(learned) new ayahs marked known today."
        } else {
            line = "You practised today. The ayahs will be here tomorrow."
        }
        return VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.seal")
                .font(.title.weight(.semibold))
                .foregroundStyle(FSColor.accent)
                .accessibilityHidden(true)
            Text(steps.isEmpty ? "Surah complete" : "That is today's session")
                .font(FSFont.display(skin, size: 28, relativeTo: .title))
                .foregroundStyle(FSColor.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("hifzSessionDone")
            Text(verbatim: line)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if streak > 0 {
                Text(verbatim: "Days in a row: \(streak)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
            }
            if due > 0 {
                Text(verbatim: LearnReviewText.summary(count: due))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
            }
            HifzPrimaryButton(title: "Done", identifier: "hifzDone") {
                dismiss()
            }
            .padding(.top, 4)
        }
        .padding(FSCardPadding.roomy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: 0, cornerRadius: FSRadius.large)
    }

    // MARK: - Audio, through the one ListenPlayer

    /// Borrows the player: keeps the reader's own modes once, then sets the ones this step needs.
    private func borrowPlayer(ayahRepeat: Int, stopsAfterEachPlay: Bool) {
        HifzBorrowedModes.keep(player.modes)
        hasBorrowed = true
        var modes = player.modes
        modes.ayahRepeat = max(1, ayahRepeat)
        modes.reciteAfterMe = stopsAfterEachPlay
        modes.readsMeaning = false
        modes.hidesAyahWhileWaiting = false
        modes.surahEnd = .stop
        if modes != player.modes {
            player.modes = modes
        }
    }

    private static let noTimingsNote = "This reciter cannot play single ayahs. Choose another reciter in the Quran tab, or go on without the sound."

    private func startRepeat(ayah: Int) {
        audioNote = nil
        playsDone = 0
        // Known up front for a surah already in the player: no timings, so no single ayahs.
        if listen.playFromAyahStartsAtBeginning(chapter: sura.number, in: player) {
            audioNote = Self.noTimingsNote
            return
        }
        audioKind = .repeatAyah
        isListening = true
        borrowPlayer(ayahRepeat: repeats, stopsAfterEachPlay: true)
        listen.play(chapter: sura.number, name: sura.transliteratedName, fromAyah: ayah, on: player)
    }

    private func startRange(first: Int, last: Int) {
        audioNote = nil
        playsDone = 0
        audioKind = .range(last: last)
        isListening = true
        borrowPlayer(ayahRepeat: 1, stopsAfterEachPlay: false)
        listen.play(chapter: sura.number, name: sura.transliteratedName, fromAyah: first, on: player)
    }

    private func stopAudio() {
        guard isListening else { return }
        isListening = false
        // Still looking the surah up: it must not start after the stop.
        listen.cancelPlay()
        if player.item?.chapter == sura.number {
            player.pause()
        }
    }

    /// Pauses first, so giving the modes back can never start the sound again.
    private func releasePlayer() {
        stopAudio()
        if hasBorrowed, player.item?.chapter == sura.number, player.isWaitingForListener {
            player.pause()
        }
        hasBorrowed = false
        HifzBorrowedModes.giveBack(to: player)
    }

    /// "Recite after me" stops the player after every play of the ayah. Count the play; go on
    /// until the count is reached, then stay paused and hand over to the reader.
    private func playerStoppedAfterAyah(_ waiting: Bool) {
        guard waiting, isListening, player.item?.chapter == sura.number else { return }
        guard case .repeatAyah = audioKind else { return }
        playsDone += 1
        if playsDone >= repeats {
            isListening = false
            player.pause()
            if phase == .listen {
                phase = .recite
            }
        } else {
            player.continueAfterListener()
        }
    }

    /// Hearing a run of ayahs once: pause as soon as the player moves past the last one.
    private func playerMoved(to ayah: Int?) {
        guard isListening, player.item?.chapter == sura.number else { return }
        guard case .range(let last) = audioKind, let ayah, ayah > last else { return }
        isListening = false
        player.pause()
    }

    private func playerStateChanged(_ state: PlaybackState) {
        guard isListening else { return }
        switch state {
        case .failed(let message):
            isListening = false
            audioNote = message
        case .playing:
            // Repeating one ayah needs the reciter's ayah timings.
            if player.item?.chapter == sura.number, !player.timingsAvailable {
                isListening = false
                player.pause()
                audioNote = Self.noTimingsNote
            }
        case .paused, .idle:
            // The surah ended, or the sound was paused from outside this screen.
            isListening = false
        case .loading:
            break
        }
    }
}
