import AVFoundation
import Foundation

/// Plays one word recording at a time for the Words sheet. Streams straight from the URL the API
/// gave; nothing is cached or copied. `AudioCoordinator` pauses the recitation or the narrator
/// before a word starts, so two sounds never play together.
@MainActor
final class AyahWordAudio: ObservableObject, AudioClient {
    let audioSource: AudioSource = .word

    /// The word playing now, or nil.
    @Published private(set) var playingPosition: Int?

    private let coordinator: AudioCoordinator
    private let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    /// A file that never opens reports it only here, not as "failed to play to its end".
    private var statusObservation: NSKeyValueObservation?

    init(coordinator: AudioCoordinator? = nil) {
        self.coordinator = coordinator ?? .shared
        player.actionAtItemEnd = .pause
    }

    /// Plays the word, or stops it when it is the one already playing.
    func toggle(position: Int, url: URL) {
        if playingPosition == position {
            stop()
        } else {
            play(position: position, url: url)
        }
    }

    func play(position: Int, url: URL) {
        stop()
        guard coordinator.begin(self) else {
            coordinator.end(self)
            return
        }
        let item = AVPlayerItem(url: url)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finished(item)
            }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finished(item)
            }
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let id = ObjectIdentifier(item)
            Task { @MainActor [weak self] in
                self?.couldNotOpen(id)
            }
        }
        player.replaceCurrentItem(with: item)
        playingPosition = position
        player.play()
    }

    /// Stops and lets go of the current word. Called when the sheet closes.
    func stop() {
        player.pause()
        removeObservers()
        player.replaceCurrentItem(with: nil)
        playingPosition = nil
        coordinator.end(self)
    }

    func audioStop() {
        stop()
    }

    private func finished(_ item: AVPlayerItem) {
        guard player.currentItem === item else { return }
        stop()
    }

    private func couldNotOpen(_ id: ObjectIdentifier) {
        guard let item = player.currentItem, ObjectIdentifier(item) == id else { return }
        stop()
    }

    private func removeObservers() {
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
    }
}
