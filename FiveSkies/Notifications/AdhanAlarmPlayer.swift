import AVFoundation
import Foundation

/// Plays one adhan sound file inside the app, for the full screen player and for previews.
/// `AudioCoordinator` silences every other sound first: a recitation pauses and keeps its place,
/// the narrator stops.
@MainActor
final class AdhanAlarmPlayer: NSObject, ObservableObject, AudioClient, AVAudioPlayerDelegate {
    let audioSource: AudioSource = .adhan

    /// The file name of the sound playing now, or nil.
    @Published private(set) var playingFile: String?
    /// True once a sound has played to its end since the last `play`.
    @Published private(set) var didFinish = false

    private var player: AVAudioPlayer?
    private let catalog: AdhanVoiceCatalog
    private let coordinator: AudioCoordinator

    init(catalog: AdhanVoiceCatalog = AdhanVoiceCatalog.live(), coordinator: AudioCoordinator? = nil) {
        self.catalog = catalog
        self.coordinator = coordinator ?? .shared
    }

    var isPlaying: Bool {
        playingFile != nil
    }

    /// The length of the sound that is loaded, in seconds; 0 when nothing is.
    var duration: Double {
        player?.duration ?? 0
    }

    /// Seconds played so far.
    var position: Double {
        player?.currentTime ?? 0
    }

    /// Starts `file` from its beginning. False when the file is missing or cannot be played.
    @discardableResult
    func play(file: String) -> Bool {
        stop()
        didFinish = false
        guard let url = catalog.url(forFile: file),
              let newPlayer = try? AVAudioPlayer(contentsOf: url) else { return false }
        guard coordinator.begin(self), newPlayer.play() else {
            coordinator.end(self)
            return false
        }
        newPlayer.delegate = self
        player = newPlayer
        playingFile = file
        return true
    }

    /// Plays `file`, or stops when it is the one playing.
    func toggle(file: String) {
        if playingFile == file {
            stop()
        } else {
            play(file: file)
        }
    }

    func stop() {
        guard player != nil else { return }
        player?.stop()
        player = nil
        playingFile = nil
        coordinator.end(self)
    }

    func audioStop() {
        stop()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.finished(id)
        }
    }

    private func finished(_ id: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == id else { return }
        self.player = nil
        playingFile = nil
        didFinish = true
        coordinator.end(self)
    }
}
