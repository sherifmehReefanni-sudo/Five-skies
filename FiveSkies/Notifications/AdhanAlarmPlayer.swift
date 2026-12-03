import AVFoundation
import Foundation

/// Plays one adhan sound file inside the app, for the full screen player and for previews.
/// The caller stops the recitation and the narration first (see `AdhanPlayerView`).
final class AdhanAlarmPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    /// The file name of the sound playing now, or nil.
    @Published private(set) var playingFile: String?
    /// True once a sound has played to its end since the last `play`.
    @Published private(set) var didFinish = false

    private var player: AVAudioPlayer?
    private let catalog: AdhanVoiceCatalog

    init(catalog: AdhanVoiceCatalog = AdhanVoiceCatalog.live()) {
        self.catalog = catalog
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
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        newPlayer.delegate = self
        player = newPlayer
        if newPlayer.play() {
            playingFile = file
            return true
        }
        player = nil
        return false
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
        // Lets other apps' audio come back.
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            if self.player === player {
                self.player = nil
                self.playingFile = nil
                self.didFinish = true
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}
