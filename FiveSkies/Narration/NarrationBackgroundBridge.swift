import Combine
import Foundation

/// Who holds the audio session, the lock screen text and the remote commands.
enum NarrationBackgroundOwner: Equatable, Sendable {
    case nobody
    case narration
    case recitation
}

/// Pure rules for sharing the lock screen with the Quran recitation: whoever is playing owns it.
enum NarrationBackgroundOwnership {
    /// What narration must leave alone when it ends.
    struct Release: Equatable, Sendable {
        /// Leave play, pause and play/pause switched on (the recitation uses them).
        let keepsSharedCommands: Bool
        /// Leave the lock screen text alone (it is the recitation's).
        let keepsInfo: Bool
        /// Let the audio session go, so other apps' audio comes back.
        let deactivatesSession: Bool
    }

    /// Narration owns while it is reading or paused. The recitation owns when it has a surah
    /// loaded and narration is idle.
    static func owner(narrationActive: Bool, recitationLoaded: Bool) -> NarrationBackgroundOwner {
        if narrationActive { return .narration }
        return recitationLoaded ? .recitation : .nobody
    }

    /// True when the recitation must be closed before narration takes the lock screen: its
    /// handlers on play and pause stay in place while it is only paused, and would answer too.
    static func closesRecitation(recitationLoaded: Bool) -> Bool {
        recitationLoaded
    }

    static func release(recitationLoaded: Bool) -> Release {
        Release(
            keepsSharedCommands: recitationLoaded,
            keepsInfo: recitationLoaded,
            deactivatesSession: !recitationLoaded
        )
    }

    /// A remote button only does something while narration is the owner.
    static func accepts(_ command: NarrationBackgroundCommand, owner: NarrationBackgroundOwner) -> Bool {
        owner == .narration
    }
}

/// Watches `NarrationPlayer` and drives the audio session, the lock screen text and the remote
/// commands, so narration keeps reading with the phone locked or the app in the background.
/// The player itself needs two small calls: `install(on:)` once, and `attach(recitation:)`.
@MainActor
final class NarrationBackgroundBridge {
    /// The bridge for `NarrationPlayer.shared`, once installed. Nil under `-FSFakeListen` and in tests.
    private(set) static var installed: NarrationBackgroundBridge?

    /// Creates the one live bridge. Safe to call again: the first one stays.
    static func install(on player: NarrationPlayer) {
        guard installed == nil else { return }
        installed = NarrationBackgroundBridge(
            player: player,
            session: LiveNarrationBackgroundSession(),
            nowPlaying: LiveNarrationBackgroundNowPlaying()
        )
    }

    private weak var player: NarrationPlayer?
    private weak var recitation: ListenPlayer?
    private let session: NarrationBackgroundSessionControlling
    private let nowPlaying: NarrationBackgroundNowPlayingPublishing
    private let uptime: () -> TimeInterval

    private var watches: Set<AnyCancellable> = []
    private var lastState: NarrationPlayer.State = .idle
    private var lastInfo: NarrationBackgroundNowPlayingInfo?
    private var refreshIsPending = false
    /// Titles handed over by screens, by source id.
    private var givenTitles: [String: String] = [:]
    /// When the last change from reading to paused happened.
    private var pausedAt: TimeInterval?
    private var wasReadingBeforeInterruption = false
    /// The part whose start time is below, as "source#index".
    private var segmentKey: String?
    private var segmentStartedAt: TimeInterval?

    private(set) var owner: NarrationBackgroundOwner = .nobody

    init(
        player: NarrationPlayer,
        session: NarrationBackgroundSessionControlling,
        nowPlaying: NarrationBackgroundNowPlayingPublishing,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.player = player
        self.session = session
        self.nowPlaying = nowPlaying
        self.uptime = uptime
        self.lastState = player.state

        session.onEvent = { [weak self] event in
            self?.handle(event)
        }
        nowPlaying.onCommand = { [weak self] command in
            self?.perform(command)
        }
        // `$state` gives the new value before the player speaks, so the session and the commands
        // are ready first.
        player.$state
            .sink { [weak self] newState in
                self?.stateWillChange(to: newState)
            }
            .store(in: &watches)
        player.objectWillChange
            .sink { [weak self] _ in
                self?.scheduleRefresh()
            }
            .store(in: &watches)
    }

    /// Links the recitation player. Safe to call again.
    func attach(recitation player: ListenPlayer) {
        recitation = player
    }

    /// A screen may hand over a better title for what it reads (for example a surah name).
    func setTitle(_ title: String?, forSource source: String) {
        givenTitles[source] = title
        scheduleRefresh()
    }

    // MARK: - Player state

    private var recitationLoaded: Bool {
        recitation?.item != nil
    }

    private var recitationIsBusy: Bool {
        guard let recitation else { return false }
        return recitation.state == .playing || recitation.state == .loading
    }

    private func stateWillChange(to newState: NarrationPlayer.State) {
        let oldState = lastState
        lastState = newState
        guard newState != oldState else { return }
        switch newState {
        case .playing:
            pausedAt = nil
            takeOver()
        case .paused:
            if oldState == .playing { pausedAt = uptime() }
        case .idle:
            release()
        }
        scheduleRefresh()
    }

    /// Narration is about to read: close the recitation (its spot is remembered), then take the
    /// session and the commands.
    private func takeOver() {
        if let recitation, NarrationBackgroundOwnership.closesRecitation(recitationLoaded: recitationLoaded) {
            recitation.stop()
        }
        owner = .narration
        session.activate()
        session.startObserving()
        nowPlaying.connect()
    }

    /// Narration ended: hand everything back.
    private func release() {
        let plan = NarrationBackgroundOwnership.release(recitationLoaded: recitationLoaded)
        owner = NarrationBackgroundOwnership.owner(narrationActive: false, recitationLoaded: recitationLoaded)
        session.stopObserving()
        nowPlaying.disconnect(keepsSharedCommands: plan.keepsSharedCommands, keepsInfo: plan.keepsInfo)
        if plan.deactivatesSession {
            session.deactivate { [weak self] in
                guard let self else { return false }
                return self.owner == .nobody && !self.recitationIsBusy && !self.recitationLoaded
            }
        }
        lastInfo = nil
        pausedAt = nil
        wasReadingBeforeInterruption = false
        segmentKey = nil
        segmentStartedAt = nil
        givenTitles = [:]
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
        guard let player, owner == .narration, player.state != .idle else { return }
        let key = "\(player.sourceID ?? "")#\(player.index)"
        if key != segmentKey {
            segmentKey = key
            segmentStartedAt = uptime()
        }
        let title = NarrationBackgroundTitle.title(
            source: player.sourceID,
            segments: player.segments,
            given: player.sourceID.flatMap { givenTitles[$0] }
        )
        guard let info = NarrationBackgroundNowPlayingInfo.make(
            title: title,
            segments: player.segments,
            index: player.index,
            isPlaying: player.state == .playing,
            speed: player.speed
        ) else { return }
        guard info != lastInfo else { return }
        lastInfo = info
        nowPlaying.publish(info)
    }

    // MARK: - Remote commands

    /// A lock screen, Control Center or headset button.
    func perform(_ command: NarrationBackgroundCommand) {
        guard let player,
              NarrationBackgroundOwnership.accepts(command, owner: owner),
              player.state != .idle
        else { return }
        switch command {
        case .play:
            player.resume()
        case .pause:
            player.pause()
        case .toggle:
            player.togglePlayPause()
        case .next:
            player.skip()
        case .previous:
            guard let source = player.sourceID else { return }
            let now = uptime()
            let target = NarrationBackgroundPrevious.target(
                index: player.index,
                secondsIntoSegment: segmentStartedAt.map { now - $0 }
            )
            // Counted from now, so a second press right away goes one part further back.
            segmentKey = "\(source)#\(target)"
            segmentStartedAt = now
            player.play(source: source, segments: player.segments, startAt: target)
        case .stop:
            player.stop()
        }
    }

    // MARK: - Session events

    private func handle(_ event: NarrationBackgroundSessionEvent) {
        guard let player, owner == .narration else { return }
        switch event {
        case .interruptionBegan:
            let now = uptime()
            wasReadingBeforeInterruption = NarrationBackgroundInterruption.wasReading(
                isPlaying: player.state == .playing,
                secondsSincePause: pausedAt.map { now - $0 }
            )
            // Pauses, and reads the part again from its start afterwards.
            player.interrupted()
        case .interruptionEnded(let shouldResume):
            let resumes = NarrationBackgroundInterruption.resumes(
                systemSaysResume: shouldResume,
                wasReading: wasReadingBeforeInterruption,
                isPaused: player.state == .paused
            )
            wasReadingBeforeInterruption = false
            if resumes { player.resume() }
        case .outputDeviceRemoved:
            player.pause()
        }
    }
}
