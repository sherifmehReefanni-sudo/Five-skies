import AVFoundation
import Foundation

/// Plays one stretch of the reciter's own surah recording for pronunciation practice: a word, a
/// phrase or an ayah, at normal or slower speed with the pitch kept, once or over and over.
///
/// Streams straight from the URL the API gave (D3). Nothing is cached, copied or changed: the
/// same recording plays, only a part of it and at the chosen speed. Separate from `ListenPlayer`,
/// so practice never disturbs the listener's place, play modes or lock screen. It asks
/// `AudioCoordinator` for the sound, which pauses the recitation or the narrator first.
@MainActor
final class PronouncePlayer: ObservableObject, AudioClient {
    enum Phase: Equatable {
        case idle
        case loading
        case ready
        case playing
        case failed
    }

    /// The quiet moment between two repeats.
    static let loopGap: Double = 0.45
    static let tick: Double = 0.03

    let audioSource: AudioSource = .practice

    @Published private(set) var phase: Phase = .idle
    /// Seconds from the start of the file. Drives the word highlight.
    @Published private(set) var position: Double = 0

    /// Called when a stretch that does not repeat reaches its end.
    var onFinished: (@MainActor () -> Void)?
    /// Called when a stretch ends any other way: stopped, taken over by another sound, or failed.
    var onCutOff: (@MainActor () -> Void)?

    private let player = AVPlayer()
    private let coordinator: AudioCoordinator
    /// True in tests and fake runs: no file is opened and no sound is made. Playing then only
    /// moves the state, and never ends by itself.
    private let isSilent: Bool
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var loadedURL: URL?
    private var span: PracticeSpan?
    private var rate: Float = PracticeRate.normal
    private var loops = false
    /// True from `play` until the stretch ends or `stop` is called.
    @Published private var wantsPlayback = false
    private var isReady = false
    private var generation = 0
    /// Counts opened files, so a late report from an earlier file is ignored.
    private var loadCount = 0
    /// True during the quiet moment between two repeats.
    private var inGap = false
    private var gapTask: Task<Void, Never>?

    init(isSilent: Bool = false, coordinator: AudioCoordinator? = nil) {
        self.isSilent = isSilent
        self.coordinator = coordinator ?? .shared
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        let interval = CMTime(seconds: Self.tick, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = time.seconds
            MainActor.assumeIsolated {
                self?.progressed(seconds)
            }
        }
    }

    var isPlaying: Bool { phase == .playing }

    /// True from a play tap until the stretch ends or is stopped, also while the file is still
    /// opening and during the quiet moment between repeats.
    var isActive: Bool { wantsPlayback }

    /// Opens the reciter's file. Does nothing when this file is already open.
    func load(url: URL) {
        if loadedURL == url, phase != .failed, player.currentItem != nil {
            return
        }
        unload()
        loadedURL = url
        if isSilent {
            isReady = true
            phase = .ready
            return
        }
        phase = .loading
        loadCount += 1
        let token = loadCount
        let item = AVPlayerItem(url: url)
        // Keeps the reciter's pitch at slower speeds. Time domain suits a single voice.
        item.audioTimePitchAlgorithm = .timeDomain
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let owner = self
            Task { @MainActor in
                owner?.itemStatusChanged(status, loadToken: token)
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reachedEnd()
            }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.failed()
            }
        }
        player.replaceCurrentItem(with: item)
    }

    /// Plays `span` from its start. With `loops` it repeats until `stop()`.
    func play(span: PracticeSpan, rate: Float, loops: Bool) {
        guard span.isUsable, isSilent || player.currentItem != nil, phase != .failed else { return }
        cancelGap()
        generation += 1
        guard coordinator.begin(self) else {
            stop()
            onCutOff?()
            return
        }
        self.span = span
        self.rate = PracticeRate.nearest(rate)
        self.loops = loops
        wantsPlayback = true
        position = span.start
        if isReady {
            startFromSpanStart()
        } else {
            phase = .loading
        }
    }

    /// Changes the speed, also in the middle of a stretch.
    func setRate(_ requested: Float) {
        rate = PracticeRate.nearest(requested)
        player.defaultRate = rate
        if player.rate != 0 {
            player.rate = rate
        }
    }

    func setLoops(_ value: Bool) {
        loops = value
    }

    /// Stops playing and keeps the file open for the next tap.
    func stop() {
        cancelGap()
        generation += 1
        let wasActive = wantsPlayback
        wantsPlayback = false
        player.pause()
        if phase == .playing || phase == .loading {
            phase = isReady ? .ready : (player.currentItem == nil ? .idle : .loading)
        }
        coordinator.end(self)
        if wasActive { onCutOff?() }
    }

    func audioStop() {
        stop()
    }

    /// Stops and lets go of the file. Called when the screen closes.
    func unload() {
        cancelGap()
        generation += 1
        wantsPlayback = false
        player.pause()
        statusObservation?.invalidate()
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
        }
        endObserver = nil
        failObserver = nil
        player.replaceCurrentItem(with: nil)
        loadCount += 1
        loadedURL = nil
        span = nil
        isReady = false
        position = 0
        phase = .idle
        coordinator.end(self)
    }

    // MARK: - Private

    private func itemStatusChanged(_ status: AVPlayerItem.Status, loadToken: Int) {
        guard loadToken == loadCount, player.currentItem != nil else { return }
        switch status {
        case .readyToPlay:
            isReady = true
            if wantsPlayback {
                startFromSpanStart()
            } else if phase == .loading {
                phase = .ready
            }
        case .failed:
            failed()
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    private func startFromSpanStart() {
        guard let span else { return }
        inGap = false
        if isSilent {
            position = span.start
            phase = .playing
            return
        }
        let token = generation
        let target = CMTime(seconds: span.start, preferredTimescale: 600)
        player.pause()
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            let owner = self
            Task { @MainActor in
                owner?.seekLanded(token: token)
            }
        }
    }

    private func seekLanded(token: Int) {
        guard token == generation, wantsPlayback, let span else { return }
        position = span.start
        player.defaultRate = rate
        player.play()
        phase = .playing
    }

    private func progressed(_ seconds: Double) {
        guard seconds.isFinite, wantsPlayback, phase == .playing, let span else { return }
        position = seconds
        if seconds >= span.end {
            reachedEnd()
        }
    }

    /// Tests only: acts as if the stretch reached its end.
    func simulateEnd() {
        reachedEnd()
    }

    private func reachedEnd() {
        guard wantsPlayback, phase == .playing, !inGap else { return }
        player.pause()
        if loops {
            inGap = true
            generation += 1
            let token = generation
            let nanoseconds = UInt64(Self.loopGap * 1_000_000_000)
            gapTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled, let self, token == self.generation, self.wantsPlayback else { return }
                self.startFromSpanStart()
            }
        } else {
            wantsPlayback = false
            phase = .ready
            coordinator.end(self)
            onFinished?()
        }
    }

    private func failed() {
        cancelGap()
        generation += 1
        let wasActive = wantsPlayback
        wantsPlayback = false
        player.pause()
        isReady = false
        phase = .failed
        coordinator.end(self)
        if wasActive { onCutOff?() }
    }

    private func cancelGap() {
        gapTask?.cancel()
        gapTask = nil
        inGap = false
    }
}
