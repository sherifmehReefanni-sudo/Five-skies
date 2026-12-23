import Foundation

/// One thing that can make or take sound. It asks `AudioCoordinator` before it starts and tells it
/// when it is done; the coordinator tells it when to give way.
@MainActor
protocol AudioClient: AnyObject {
    var audioSource: AudioSource { get }
    /// Go silent and keep the place.
    func audioPause()
    /// Go silent and let go.
    func audioStop()
    /// A phone call, an alarm or another app took the sound.
    func audioInterruptionBegan()
    /// The interruption is over. `shouldResume` is what iOS says about carrying on.
    func audioInterruptionEnded(shouldResume: Bool)
    /// Headphones were unplugged or a Bluetooth device went away.
    func audioOutputRemoved()
    /// A lock screen, Control Center or headset button.
    func audioCommand(_ command: AudioCommand)
}

/// A short sound has no place to keep: everything simply stops it.
extension AudioClient {
    func audioPause() { audioStop() }
    func audioInterruptionBegan() { audioPause() }
    func audioInterruptionEnded(shouldResume: Bool) {}
    func audioOutputRemoved() { audioPause() }
    func audioCommand(_ command: AudioCommand) {}
}

/// The one place that decides who is heard. Every sound in the app calls `begin` before it starts
/// and `end` when it is done, so exactly one of them owns the sound at a time (`AudioPolicy`).
/// It alone sets up and lets go of the audio session, hears interruptions and unplugged headphones,
/// and decides whose name and buttons the lock screen shows.
/// Clients are held weakly.
@MainActor
final class AudioCoordinator {
    /// The coordinator the app uses. Silent under `-FSFakeListen`.
    static let shared: AudioCoordinator = {
        #if DEBUG
        if ListenLaunch.usesFakes() {
            return AudioCoordinator(session: SilentAudioSession(), lockScreen: SilentAudioLockScreen())
        }
        #endif
        return AudioCoordinator(session: LiveAudioSession(), lockScreen: LiveAudioLockScreen())
    }()

    private struct Waiting {
        weak var client: AudioClient?
    }

    private let session: AudioSessionControlling
    private let lockScreen: AudioLockScreenControlling
    /// The one that has the sound: playing, or paused by the listener.
    private weak var owner: AudioClient?
    /// What the owner began as. One client can change what it does (play a take, then record).
    private var ownerSource: AudioSource?
    /// Paused because something else started. Oldest first. They can be resumed.
    private var waiting: [Waiting] = []
    private weak var interrupted: AudioClient?
    private var infos: [ObjectIdentifier: AudioNowPlayingInfo] = [:]
    /// The client whose buttons are on the lock screen now.
    private var connectedID: ObjectIdentifier?

    init(session: AudioSessionControlling, lockScreen: AudioLockScreenControlling) {
        self.session = session
        self.lockScreen = lockScreen
        session.onEvent = { [weak self] event in
            self?.handle(event)
        }
        lockScreen.onCommand = { [weak self] command in
            self?.lockScreenClient?.audioCommand(command)
        }
    }

    /// What has the sound now, or nil.
    var current: AudioSource? { owner == nil ? nil : ownerSource }

    func isOwner(_ client: AudioClient) -> Bool { owner === client }

    // MARK: - Starting and ending

    /// Call before making any sound, also when resuming. Everything else gives way first, then the
    /// audio session is set up for this client. False when iOS refused the session (for example
    /// during a phone call): do not play then. The client owns the sound either way until `end`.
    @discardableResult
    func begin(_ client: AudioClient) -> Bool {
        let source = client.audioSource
        if owner !== client || ownerSource != source {
            let others = (waiting.map(\.client) + [owner]).compactMap { $0 }.filter { $0 !== client }
            session.setSilentHold(false)
            owner = client
            ownerSource = source
            waiting = []
            for other in others {
                switch AudioPolicy.reaction(of: other.audioSource, whenStarting: source) {
                case .keep:
                    waiting.append(Waiting(client: other))
                case .pause:
                    // On the list first: a client that lets go instead takes itself off it.
                    waiting.append(Waiting(client: other))
                    other.audioPause()
                case .stop:
                    infos[ObjectIdentifier(other)] = nil
                    other.audioStop()
                }
            }
        }
        let isActive = session.activate(AudioPolicy.sessionSetup(for: source))
        refreshLockScreen()
        return isActive
    }

    /// Call when the sound is over or was closed. Safe to call again, and for a client that has
    /// already given way. A paused sound gets the lock screen back, but never starts by itself.
    func end(_ client: AudioClient) {
        let wasOwner = owner === client
        guard wasOwner || waiting.contains(where: { $0.client === client }) else { return }
        infos[ObjectIdentifier(client)] = nil
        waiting.removeAll { $0.client == nil || $0.client === client }
        if interrupted === client { interrupted = nil }
        if wasOwner {
            session.setSilentHold(false)
            owner = nil
            ownerSource = nil
        }
        refreshLockScreen()
        if owner == nil {
            session.deactivate { [weak self] in
                self?.owner == nil
            }
        }
    }

    /// True when `guest` may sound now without taking over, because the sound it belongs to has
    /// the audio (a meaning during a recitation).
    func admits(_ guest: AudioSource) -> Bool {
        guard let host = AudioPolicy.host(of: guest) else { return false }
        return current == host
    }

    /// Keeps the app awake through a quiet moment that belongs to the sound: the listener's turn,
    /// a voice being made, the next item loading. Without it iOS suspends an app that is silent
    /// with the screen locked, and nothing would go on afterwards. Only the owner is heard.
    func holdThroughSilence(_ isOn: Bool, for client: AudioClient) {
        guard owner === client else { return }
        session.setSilentHold(isOn)
    }

    // MARK: - Lock screen

    /// Hands over what the lock screen shows for a client. It appears when that client has the
    /// lock screen, now or later.
    func publish(_ info: AudioNowPlayingInfo?, for client: AudioClient) {
        guard owner === client || waiting.contains(where: { $0.client === client }) else { return }
        infos[ObjectIdentifier(client)] = info
        if lockScreenClient === client {
            lockScreen.show(info)
        }
    }

    /// The owner, or with no owner the last one that was paused. Nobody while a sound without
    /// lock screen buttons plays, so a button can never start something over it.
    private var lockScreenClient: AudioClient? {
        if let owner {
            return AudioPolicy.controls(for: owner.audioSource) == nil ? nil : owner
        }
        return waiting.compactMap(\.client).last { AudioPolicy.controls(for: $0.audioSource) != nil }
    }

    private func refreshLockScreen() {
        guard let client = lockScreenClient else {
            if connectedID != nil {
                connectedID = nil
                lockScreen.connect(nil)
                lockScreen.show(nil)
            }
            return
        }
        let id = ObjectIdentifier(client)
        guard id != connectedID else { return }
        connectedID = id
        lockScreen.connect(AudioPolicy.controls(for: client.audioSource))
        lockScreen.show(infos[id])
    }

    // MARK: - Session events

    private func handle(_ event: AudioSessionEvent) {
        switch event {
        case .interruptionBegan:
            interrupted = owner
            owner?.audioInterruptionBegan()
        case .interruptionEnded(let shouldResume):
            let client = interrupted
            interrupted = nil
            // Only when nothing else took the sound in between.
            if let client, client === owner {
                client.audioInterruptionEnded(shouldResume: shouldResume)
            }
        case .outputDeviceRemoved:
            owner?.audioOutputRemoved()
        }
    }
}
