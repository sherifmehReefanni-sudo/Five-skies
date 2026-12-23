import Combine
import Foundation

/// The narrator and its queue as one client of the audio coordinator: takes the sound before the
/// voice reads, keeps it between two items of a queue, gives it back at the end, fills in the lock
/// screen text and answers its buttons. Narration goes on with the phone locked.
@MainActor
final class NarrationBackgroundBridge: AudioClient {
    /// The bridge for `NarrationPlayer.shared`, once installed.
    private(set) static var installed: NarrationBackgroundBridge?

    /// Creates the one bridge of the app. Safe to call again: the first one stays.
    static func install(on player: NarrationPlayer) {
        guard installed == nil else { return }
        installed = NarrationBackgroundBridge(player: player, coordinator: .shared)
    }

    let audioSource: AudioSource = .narration

    private weak var player: NarrationPlayer?
    private weak var queue: NarrationQueue?
    private let coordinator: AudioCoordinator
    private let uptime: () -> TimeInterval

    private var watches: Set<AnyCancellable> = []
    private var state: NarrationPlayer.State = .idle
    private var isSampling = false
    private var queueIsRunning = false
    /// True from a claim until everything here is quiet.
    private var hasSound = false
    private var refreshIsPending = false
    private var lastInfo: NarrationBackgroundNowPlayingInfo?
    private var wasReadingBeforeInterruption = false
    /// The part whose start time is below, as "source#index".
    private var segmentKey: String?
    private var segmentStartedAt: TimeInterval?

    init(
        player: NarrationPlayer,
        coordinator: AudioCoordinator,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.player = player
        self.coordinator = coordinator
        self.uptime = uptime

        player.claimsSound = { [weak self] in
            self?.claim() ?? true
        }
        // These give the new value just before it is set.
        player.$state
            .sink { [weak self] newState in
                self?.state = newState
                self?.settle()
            }
            .store(in: &watches)
        player.$samplingVoiceID
            .sink { [weak self] voice in
                self?.isSampling = voice != nil
                self?.settle()
            }
            .store(in: &watches)
        player.objectWillChange
            .sink { [weak self] _ in
                self?.scheduleRefresh()
            }
            .store(in: &watches)
    }

    /// Links the queue, so the sound is kept while its next item loads.
    func attach(queue: NarrationQueue) {
        self.queue = queue
        queue.$phase
            .sink { [weak self] phase in
                self?.queueIsRunning = phase != .idle
                self?.settle()
            }
            .store(in: &watches)
    }

    // MARK: - Taking and giving back the sound

    private func claim() -> Bool {
        hasSound = true
        if coordinator.begin(self) { return true }
        hasSound = false
        coordinator.end(self)
        return false
    }

    /// Called after every change: keeps the sound while anything here still needs it.
    private func settle() {
        guard hasSound else { return }
        if state == .idle && !isSampling && !queueIsRunning {
            hasSound = false
            lastInfo = nil
            wasReadingBeforeInterruption = false
            segmentKey = nil
            segmentStartedAt = nil
            coordinator.end(self)
            return
        }
        // A sentence being made, or the next item loading, is silent.
        coordinator.holdThroughSilence(state == .playing || (queueIsRunning && state == .idle), for: self)
    }

    // MARK: - From the coordinator

    func audioPause() {
        if state == .idle, queueIsRunning {
            // Between two items there is nothing to pause, and the next one must not start later.
            queue?.stop()
            return
        }
        // Reads the part again from its start when resumed.
        player?.interrupted()
    }

    func audioStop() {
        queue?.stop()
        player?.stop()
    }

    func audioInterruptionBegan() {
        wasReadingBeforeInterruption = state == .playing
        player?.interrupted()
    }

    func audioInterruptionEnded(shouldResume: Bool) {
        let resumes = shouldResume && wasReadingBeforeInterruption && state == .paused
        wasReadingBeforeInterruption = false
        if resumes { player?.resume() }
    }

    func audioOutputRemoved() {
        if state == .idle {
            audioPause()
        } else {
            player?.pause()
        }
    }

    func audioCommand(_ command: AudioCommand) {
        if command == .stop {
            // Also between two items of a queue.
            audioStop()
            return
        }
        guard let player, player.state != .idle else { return }
        switch command {
        case .play:
            player.resume()
        case .pause:
            player.pause()
        case .toggle:
            player.togglePlayPause()
        case .next:
            if let queue, queue.isReading(player.sourceID) {
                queue.next()
            } else {
                player.skip()
            }
        case .previous:
            if let queue, queue.isReading(player.sourceID) {
                queue.previous()
            } else {
                readPreviousPart()
            }
        case .stop, .skip, .seek:
            break
        }
    }

    private func readPreviousPart() {
        guard let player, let source = player.sourceID else { return }
        let now = uptime()
        let target = NarrationBackgroundPrevious.target(
            index: player.index,
            secondsIntoSegment: segmentStartedAt.map { now - $0 }
        )
        // Counted from now, so a second press right away goes one part further back.
        segmentKey = "\(source)#\(target)"
        segmentStartedAt = now
        player.play(source: source, segments: player.segments, startAt: target)
    }

    // MARK: - Lock screen text

    private func scheduleRefresh() {
        guard !refreshIsPending else { return }
        refreshIsPending = true
        // The player's change has not happened yet: look after it has.
        Task { @MainActor [weak self] in
            self?.refresh()
        }
    }

    private func refresh() {
        refreshIsPending = false
        guard let player, hasSound, player.state != .idle else { return }
        let key = "\(player.sourceID ?? "")#\(player.index)"
        if key != segmentKey {
            segmentKey = key
            segmentStartedAt = uptime()
        }
        let title = NarrationBackgroundTitle.title(
            source: player.sourceID,
            segments: player.segments,
            given: queue.flatMap { $0.isReading(player.sourceID) ? $0.currentItem?.title : nil }
        )
        guard let info = NarrationBackgroundNowPlayingInfo.make(
            title: title,
            segments: player.segments,
            index: player.index,
            isPlaying: player.state == .playing,
            speed: player.speed
        ), info != lastInfo else { return }
        lastInfo = info
        coordinator.publish(info, for: self)
    }
}
