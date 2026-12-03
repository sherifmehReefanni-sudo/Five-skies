import Foundation

/// Which reciter the practice screen starts with. Pure.
enum PronounceReciterChoice {
    /// The listener's saved reciter when the list still has it; otherwise the first reciter measured
    /// as word by word; otherwise the first in the list.
    static func pick(savedID: Int?, in reciters: [Reciter]) -> Reciter? {
        if let savedID, let saved = reciters.first(where: { $0.id == savedID }) {
            return saved
        }
        if let measured = reciters.first(where: { ReciterHighlight.isWordByWord($0.id) }) {
            return measured
        }
        return reciters.first
    }

    /// The saved reciter when it is measured as word by word, else the first measured one. Used
    /// where only a word clip is wanted (the Words sheet), so the answer is nil when none is measured.
    static func pickWordByWord(savedID: Int?, in reciters: [Reciter]) -> Reciter? {
        if let savedID, ReciterHighlight.isWordByWord(savedID),
           let saved = reciters.first(where: { $0.id == savedID }) {
            return saved
        }
        return reciters.first(where: { ReciterHighlight.isWordByWord($0.id) })
    }
}

/// One ayah's practice: finds the reciter's recording and timings, builds the `PracticePlan`,
/// and drives `PronouncePlayer`. The recording and timings are held in memory only while the
/// screen is open.
@MainActor
final class PronounceSession: ObservableObject {
    enum LoadState: Equatable {
        case idle
        case loading
        case ready
        /// Nothing can be played; the line says why in plain words.
        case unavailable(String)
    }

    let ayah: Ayah
    /// The text the screen draws, with its word ranges (rule W2). The stored string, unchanged.
    let text: FollowAlongText
    let player: PronouncePlayer

    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var reciters: [Reciter] = []
    @Published private(set) var reciter: Reciter?
    @Published private(set) var plan: PracticePlan?
    @Published var selection = PracticeSelection()
    @Published private(set) var rate: Float = PracticeRate.normal
    @Published private(set) var loops = false

    private let catalog: any ListenCatalog
    private let timingProvider: (any SurahTimingProviding)?
    private let defaults: UserDefaults
    private let pauseRecitation: (() -> Void)?
    /// When true only reciters measured as word by word are picked (the Words sheet's word clips).
    private let wantsWordClipsOnly: Bool
    private var audio: ChapterAudio?
    private var loadCount = 0

    init(
        ayah: Ayah,
        catalog: any ListenCatalog,
        timingProvider: (any SurahTimingProviding)?,
        defaults: UserDefaults = .standard,
        player: PronouncePlayer? = nil,
        wantsWordClipsOnly: Bool = false,
        pauseRecitation: (() -> Void)? = nil
    ) {
        self.ayah = ayah
        text = FollowAlongText(ayah: ayah)
        self.catalog = catalog
        self.timingProvider = timingProvider
        self.defaults = defaults
        self.player = player ?? PronouncePlayer()
        self.wantsWordClipsOnly = wantsWordClipsOnly
        self.pauseRecitation = pauseRecitation
    }

    /// The session the app uses: the relay catalog and timings, or their stand-ins in test runs.
    static func live(
        ayah: Ayah,
        wantsWordClipsOnly: Bool = false,
        pauseRecitation: (() -> Void)? = nil
    ) -> PronounceSession {
        let fakes = ListenLaunch.usesFakes()
        return PronounceSession(
            ayah: ayah,
            catalog: ListenCatalogFactory.live(),
            timingProvider: SurahTimingFactory.live(),
            player: PronouncePlayer(isSilent: fakes),
            wantsWordClipsOnly: wantsWordClipsOnly,
            pauseRecitation: pauseRecitation
        )
    }

    var wordCount: Int { plan?.wordCount ?? 0 }
    var hasWords: Bool { plan?.hasWords ?? false }

    /// The reciter's credit line (D9), or nil before a reciter is known.
    var credit: String? {
        reciter.map { PronounceText.credit(reciterName: $0.name) }
    }

    var savedReciterID: Int? {
        defaults.object(forKey: QuranListenModel.reciterKey) as? Int
    }

    /// The word being recited now, or nil when nothing plays or the ayah has no word spans.
    func playingWord(at position: Double, isPlaying: Bool) -> Int? {
        guard isPlaying else { return nil }
        return plan?.word(at: position)
    }

    // MARK: - Loading

    /// Loads the reciter list, then the chosen reciter's recording and timings. Safe to call again.
    func load() async {
        guard loadState != .loading else { return }
        guard timingProvider != nil else {
            loadState = .unavailable(PronounceText.needsConnectionLine)
            return
        }
        loadState = .loading
        loadCount += 1
        let token = loadCount
        do {
            let list = try await catalog.reciters()
            guard token == loadCount, !Task.isCancelled else { return }
            reciters = list
            let picked: Reciter?
            if let current = reciter, list.contains(current) {
                picked = current
            } else if wantsWordClipsOnly {
                picked = PronounceReciterChoice.pickWordByWord(savedID: savedReciterID, in: list)
            } else {
                picked = PronounceReciterChoice.pick(savedID: savedReciterID, in: list)
            }
            guard let picked else {
                loadState = .unavailable(ListenCatalogError.notAvailable.userMessage)
                return
            }
            await open(picked, token: token)
        } catch {
            guard token == loadCount, !Task.isCancelled, !(error is CancellationError) else { return }
            loadState = .unavailable(ListenCatalogError.from(error).userMessage)
        }
    }

    /// Switches reciter for this screen only. The listener's saved reciter is not changed.
    func choose(_ next: Reciter) {
        guard next != reciter else { return }
        stop()
        loadState = .loading
        loadCount += 1
        let token = loadCount
        Task { @MainActor [weak self] in
            await self?.open(next, token: token)
        }
    }

    private func open(_ picked: Reciter, token: Int) async {
        reciter = picked
        plan = nil
        audio = nil
        player.unload()
        do {
            let found = try await catalog.chapterAudio(reciterID: picked.id, chapter: ayah.sura)
            guard token == loadCount, !Task.isCancelled else { return }
            let timings = await timingProvider?.timings(reciterID: picked.id, chapter: ayah.sura)
            guard token == loadCount, !Task.isCancelled else { return }
            let timing = timings?.ayahs.first { $0.ayah == ayah.number }
            guard let built = PracticePlan(text: text, timing: timing, reciterID: picked.id) else {
                loadState = .unavailable(PronounceText.noTimingLine)
                return
            }
            audio = found
            plan = built
            if !built.hasWords {
                selection = PracticeSelection()
            }
            player.load(url: found.url)
            loadState = .ready
        } catch {
            guard token == loadCount, !Task.isCancelled, !(error is CancellationError) else { return }
            loadState = .unavailable(ListenCatalogError.from(error).userMessage)
        }
    }

    // MARK: - Choices

    func setMode(_ mode: PracticeMode) {
        guard mode == .ayah || hasWords else { return }
        guard selection.mode != mode else { return }
        stop()
        selection.mode = mode
    }

    /// A tap on a word chip: chooses it, and in "One word" says it straight away.
    func tapWord(_ position: Int) {
        guard hasWords else { return }
        stop()
        selection.tap(position, wordCount: wordCount)
        if selection.mode == .word {
            play()
        } else if selection.phraseRange(wordCount: wordCount) != nil {
            play()
        }
    }

    /// "Next" and "Back": moves one word and says it.
    func step(by amount: Int) {
        guard hasWords else { return }
        stop()
        selection.step(by: amount, wordCount: wordCount)
        play()
    }

    func setRate(_ requested: Float) {
        rate = PracticeRate.nearest(requested)
        player.setRate(rate)
    }

    func setLoops(_ value: Bool) {
        loops = value
        player.setLoops(value)
    }

    // MARK: - Playing

    /// The stretch the current choice names, or nil when the choice is not complete.
    var selectedSpan: PracticeSpan? {
        guard let plan, let scope = selection.scope(wordCount: plan.wordCount) else { return nil }
        return plan.span(for: scope)
    }

    var canPlay: Bool {
        loadState == .ready && selectedSpan != nil
    }

    /// Plays the current choice from its start.
    func play() {
        play(loops: loops)
    }

    /// Plays the current choice once, whatever the repeat switch says (for "reciter, then me").
    func playOnce() {
        play(loops: false)
    }

    /// Says one word once, without changing the listener's choice (the Words sheet).
    func playWordOnce(_ position: Int) {
        guard loadState == .ready, let span = plan?.span(for: .word(position)) else { return }
        start(span, loops: false)
    }

    func toggle() {
        if player.isActive {
            stop()
        } else {
            play()
        }
    }

    func stop() {
        player.stop()
    }

    /// Stops and lets go of the recording. Called when the screen closes.
    func close() {
        loadCount += 1
        player.onFinished = nil
        player.unload()
    }

    private func play(loops: Bool) {
        guard loadState == .ready, let span = selectedSpan else { return }
        start(span, loops: loops)
    }

    private func start(_ span: PracticeSpan, loops: Bool) {
        guard let audio else { return }
        pauseRecitation?()
        if player.phase == .failed || player.phase == .idle {
            player.load(url: audio.url)
        }
        player.play(span: span, rate: rate, loops: loops)
    }
}
