import AVFoundation
import Foundation
import MediaPlayer

/// What the audio session tells the coordinator.
enum AudioSessionEvent: Equatable, Sendable {
    case interruptionBegan
    /// `shouldResume` is what iOS says about carrying on.
    case interruptionEnded(shouldResume: Bool)
    /// Headphones were unplugged or a Bluetooth device went away.
    case outputDeviceRemoved
}

/// The audio session. `LiveAudioSession` talks to iOS; tests use a recorder.
@MainActor
protocol AudioSessionControlling: AnyObject {
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)? { get set }
    /// Sets the category and activates the session. False if iOS refused.
    func activate(_ setup: AudioSessionSetup) -> Bool
    /// Lets other apps' audio come back, a moment later and only if `stillUnused` says so then.
    func deactivate(stillUnused: @escaping @MainActor () -> Bool)
    /// Plays silence while true, so iOS does not suspend the app in a quiet moment.
    func setSilentHold(_ isOn: Bool)
}

/// The lock screen text and buttons. `LiveAudioLockScreen` talks to iOS; tests use a recorder.
@MainActor
protocol AudioLockScreenControlling: AnyObject {
    var onCommand: (@MainActor (AudioCommand) -> Void)? { get set }
    /// Replaces the buttons. Nil removes them.
    func connect(_ controls: AudioControls?)
    /// Replaces the text. Nil clears it.
    func show(_ info: AudioNowPlayingInfo?)
}

/// The real shared AVAudioSession. Nothing else in the app sets its category or activates it.
@MainActor
final class LiveAudioSession: AudioSessionControlling {
    /// The session is let go this long after the last sound, so two short sounds in a row do not
    /// switch it off and on, and a voice that is still winding down does not make iOS refuse.
    static let releaseDelay: TimeInterval = 0.6

    var onEvent: (@MainActor (AudioSessionEvent) -> Void)?

    private var isObserving = false
    /// Goes up on every activate and deactivate, so a late release can tell it is out of date.
    private var generation = 0
    private var silence: AVAudioPlayer?

    func activate(_ setup: AudioSessionSetup) -> Bool {
        generation += 1
        startObserving()
        let session = AVAudioSession.sharedInstance()
        do {
            switch setup {
            case .spoken:
                try session.setCategory(.playback, mode: .spokenAudio)
            case .playback:
                try session.setCategory(.playback, mode: .default)
            case .recording:
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            }
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    func deactivate(stillUnused: @escaping @MainActor () -> Bool) {
        generation += 1
        let token = generation
        let nanoseconds = UInt64(Self.releaseDelay * 1_000_000_000)
        Task { @MainActor [weak self] in
            // iOS refuses while a voice is still winding down, so there is one more try.
            for _ in 0..<2 {
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard let self, self.generation == token, stillUnused() else { return }
                do {
                    try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                    return
                } catch {
                    continue
                }
            }
        }
    }

    func setSilentHold(_ isOn: Bool) {
        guard isOn else {
            silence?.stop()
            silence = nil
            return
        }
        if silence == nil {
            let samples = [Float](repeating: 0, count: StudioVoice.sampleRate / 2)
            let sound = StudioVoiceWAV.data(samples: samples, sampleRate: StudioVoice.sampleRate)
            silence = try? AVAudioPlayer(data: sound)
            silence?.numberOfLoops = -1
        }
        if silence?.isPlaying == false {
            silence?.play()
        }
    }

    /// Once, for the life of the app.
    private func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        _ = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        }
        _ = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleRouteChange(reasonValue: reasonValue)
            }
        }
    }

    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            onEvent?(.interruptionBegan)
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
            onEvent?(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonValue: UInt?) {
        guard let reasonValue,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue),
              reason == .oldDeviceUnavailable
        else { return }
        onEvent?(.outputDeviceRemoved)
    }
}

/// The real MPNowPlayingInfoCenter and MPRemoteCommandCenter. Nothing else in the app uses them.
@MainActor
final class LiveAudioLockScreen: AudioLockScreenControlling {
    static let skipInterval: Double = 15

    var onCommand: (@MainActor (AudioCommand) -> Void)?

    private var targets: [(MPRemoteCommand, Any)] = []

    func connect(_ controls: AudioControls?) {
        for (command, target) in targets {
            command.removeTarget(target)
            command.isEnabled = false
        }
        targets = []
        guard let controls else { return }
        let center = MPRemoteCommandCenter.shared()
        add(center.playCommand, .play)
        add(center.pauseCommand, .pause)
        add(center.togglePlayPauseCommand, .toggle)
        switch controls {
        case .recitation:
            center.skipForwardCommand.preferredIntervals = [NSNumber(value: Self.skipInterval)]
            add(center.skipForwardCommand, .skip(Self.skipInterval))
            center.skipBackwardCommand.preferredIntervals = [NSNumber(value: Self.skipInterval)]
            add(center.skipBackwardCommand, .skip(-Self.skipInterval))
            addPosition(center.changePlaybackPositionCommand)
        case .narration:
            // Seconds make no sense for a voice read in parts: no 15 second skips, no time bar.
            add(center.nextTrackCommand, .next)
            add(center.previousTrackCommand, .previous)
            add(center.stopCommand, .stop)
        }
    }

    func show(_ info: AudioNowPlayingInfo?) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info?.dictionary
    }

    private func add(_ command: MPRemoteCommand, _ action: AudioCommand) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] _ in
            let owner = self
            Task { @MainActor in
                owner?.onCommand?(action)
            }
            return .success
        }
        targets.append((command, target))
    }

    private func addPosition(_ command: MPChangePlaybackPositionCommand) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let seconds = event.positionTime
            let owner = self
            Task { @MainActor in
                owner?.onCommand?(.seek(seconds))
            }
            return .success
        }
        targets.append((command, target))
    }
}

#if DEBUG
/// Does nothing. Used under `-FSFakeListen`.
@MainActor
final class SilentAudioSession: AudioSessionControlling {
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)?
    func activate(_ setup: AudioSessionSetup) -> Bool { true }
    func deactivate(stillUnused: @escaping @MainActor () -> Bool) {}
    func setSilentHold(_ isOn: Bool) {}
}

/// Does nothing. Used under `-FSFakeListen`.
@MainActor
final class SilentAudioLockScreen: AudioLockScreenControlling {
    var onCommand: (@MainActor (AudioCommand) -> Void)?
    func connect(_ controls: AudioControls?) {}
    func show(_ info: AudioNowPlayingInfo?) {}
}
#endif
