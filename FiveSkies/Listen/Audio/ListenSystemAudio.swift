import Foundation
import MediaPlayer

/// What the lock screen and Control Center show for the current recitation.
struct ListenNowPlayingInfo: Equatable, Sendable, AudioNowPlayingInfo {
    static let album = "Quran Foundation"

    /// The surah name.
    let title: String
    /// The reciter name exactly as the API gives it (D9).
    let artist: String
    let album: String
    let elapsed: Double
    /// Zero when not known yet.
    let duration: Double
    /// Zero while paused or loading, so the lock screen clock stops.
    let rate: Float
    let defaultRate: Float

    /// The dictionary for MPNowPlayingInfoCenter.
    var dictionary: [String: Any] {
        var values: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPMediaItemPropertyAlbumTitle: album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: Double(rate),
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(defaultRate),
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if duration > 0 {
            values[MPMediaItemPropertyPlaybackDuration] = duration
        }
        return values
    }
}

/// The system side of the recitation, as `ListenPlayer` sees it. `LiveListenSystem` passes
/// everything to the app's `AudioCoordinator`; `QuietListenSystem` does nothing (unit tests).
@MainActor
protocol ListenSystemHooks: AnyObject {
    /// Takes the sound: everything else gives way. False if iOS refused the audio session.
    func activateSession() -> Bool
    /// Links the player, so the lock screen and interruptions reach it. Safe to call again.
    func connect(to player: ListenPlayer)
    /// Gives the sound and the lock screen back.
    func disconnect()
    func updateNowPlaying(_ info: ListenNowPlayingInfo?)
    /// True while the recitation is going on but silent (the listener's turn, a meaning being
    /// prepared, the next surah loading), so the app is not suspended with the screen locked.
    func holdThroughSilence(_ isOn: Bool)
}

extension ListenSystemHooks {
    func holdThroughSilence(_ isOn: Bool) {}
}

/// The recitation as a client of the audio coordinator.
@MainActor
final class LiveListenSystem: ListenSystemHooks, AudioClient {
    let audioSource: AudioSource = .recitation

    private let coordinator: AudioCoordinator
    private weak var player: ListenPlayer?

    init(coordinator: AudioCoordinator? = nil) {
        self.coordinator = coordinator ?? .shared
    }

    func activateSession() -> Bool {
        coordinator.begin(self)
    }

    func connect(to player: ListenPlayer) {
        self.player = player
    }

    func disconnect() {
        coordinator.end(self)
    }

    func updateNowPlaying(_ info: ListenNowPlayingInfo?) {
        coordinator.publish(info, for: self)
    }

    func holdThroughSilence(_ isOn: Bool) {
        coordinator.holdThroughSilence(isOn, for: self)
    }

    // MARK: - From the coordinator

    func audioPause() {
        player?.pause()
    }

    func audioStop() {
        player?.stop()
    }

    func audioInterruptionBegan() {
        player?.interruptionBegan()
    }

    func audioInterruptionEnded(shouldResume: Bool) {
        player?.interruptionEnded(shouldResume: shouldResume)
    }

    func audioOutputRemoved() {
        player?.outputDeviceRemoved()
    }

    func audioCommand(_ command: AudioCommand) {
        guard let player else { return }
        switch command {
        case .play:
            player.resume()
        case .pause:
            player.pause()
        case .toggle:
            player.togglePlayPause()
        case .skip(let seconds):
            player.skip(by: seconds)
        case .seek(let seconds):
            player.seek(to: seconds)
        case .stop:
            player.stop()
        case .next, .previous:
            break
        }
    }
}

#if DEBUG
/// Does nothing. Used in unit tests.
@MainActor
final class QuietListenSystem: ListenSystemHooks {
    func activateSession() -> Bool { true }
    func connect(to player: ListenPlayer) {}
    func disconnect() {}
    func updateNowPlaying(_ info: ListenNowPlayingInfo?) {}
}
#endif
