import AVFoundation
import Foundation

/// What the audio session tells the narrator while it is reading.
enum NarrationBackgroundSessionEvent: Equatable, Sendable {
    /// A phone call, an alarm or another app took the sound.
    case interruptionBegan
    /// The interruption is over. `shouldResume` is what iOS says about carrying on.
    case interruptionEnded(shouldResume: Bool)
    /// Headphones were unplugged or a Bluetooth device went away.
    case outputDeviceRemoved
}

/// The audio session side of background narration. `LiveNarrationBackgroundSession` talks to iOS;
/// tests use their own recorder.
@MainActor
protocol NarrationBackgroundSessionControlling: AnyObject {
    var onEvent: (@MainActor (NarrationBackgroundSessionEvent) -> Void)? { get set }
    /// Sets `.playback` with `.spokenAudio` (no mixing) and activates the session. False if iOS refused.
    @discardableResult func activate() -> Bool
    /// Lets other apps' audio come back. If iOS is still busy with the voice it tries once more a
    /// little later, but only while `stillUnused` says nobody needs the session.
    func deactivate(stillUnused: @escaping @MainActor () -> Bool)
    /// Starts listening for interruptions and route changes. Safe to call again.
    func startObserving()
    func stopObserving()
}

/// Pure rules for interruptions (a phone call and the like).
enum NarrationBackgroundInterruption {
    /// `NarrationPlayer` has its own observer that pauses when an interruption begins, and it may
    /// run just before ours. A pause this recent counts as "was reading when it began".
    static let pauseWindow: TimeInterval = 1.0

    /// True when narration was reading at the moment the interruption began.
    static func wasReading(isPlaying: Bool, secondsSincePause: TimeInterval?) -> Bool {
        if isPlaying { return true }
        guard let secondsSincePause else { return false }
        return secondsSincePause >= 0 && secondsSincePause <= pauseWindow
    }

    /// True when narration should carry on after the interruption: iOS says so, it was reading
    /// before, and it is still waiting (the listener has not stopped it in between).
    static func resumes(systemSaysResume: Bool, wasReading: Bool, isPaused: Bool) -> Bool {
        systemSaysResume && wasReading && isPaused
    }
}

/// The real shared AVAudioSession, set up the way `LiveListenSystem` sets it for the recitation:
/// `.playback` and `.spokenAudio` with no mix option, so the voice goes on with the screen locked
/// and the app shows on the lock screen.
@MainActor
final class LiveNarrationBackgroundSession: NarrationBackgroundSessionControlling {
    /// How long to wait before the second try at letting the session go.
    static let retryDelay: TimeInterval = 0.6

    var onEvent: (@MainActor (NarrationBackgroundSessionEvent) -> Void)?

    private var observers: [NSObjectProtocol] = []
    /// Goes up on every activate and deactivate, so a late second try can tell it is out of date.
    private var generation = 0

    @discardableResult
    func activate() -> Bool {
        generation += 1
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    func deactivate(stillUnused: @escaping @MainActor () -> Bool) {
        generation += 1
        let token = generation
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // iOS refuses while the voice is still winding down. One more try, a little later.
            let nanoseconds = UInt64(Self.retryDelay * 1_000_000_000)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard let self, self.generation == token, stillUnused() else { return }
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    func startObserving() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleRouteChange(reasonValue: reasonValue)
            }
        })
    }

    func stopObserving() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers = []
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
