import AVFoundation
import Foundation

/// Records the listener's own voice for "record and compare", and plays it back.
///
/// - The recording is one file in the app's temporary folder (`PracticeRecordingFiles`). A new take
///   replaces the last one, and everything is deleted when the practice screen closes.
/// - Nothing is uploaded, analysed, scored or recognised. The app only plays the file back.
/// - The microphone is asked for only when the person taps Record, and only when the build has the
///   usage line in Info.plist (`MicrophoneUsage`); without it the feature is hidden.
/// - `AudioCoordinator` silences every other sound before a take or its playback starts.
@MainActor
final class PronounceRecorder: NSObject, ObservableObject, AudioClient, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    enum Phase: Equatable {
        case idle
        case recording
        case playingMine
    }

    /// A take stops by itself after this long.
    static let maxSeconds: TimeInterval = 120

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var hasRecording = false
    /// True after the person said no to the microphone.
    @Published private(set) var permissionDenied = false
    /// True when a take could not start or be saved.
    @Published private(set) var failed = false

    /// False when this build cannot ask for the microphone. The screen hides recording then.
    let isAvailable: Bool
    /// Called when the person's own recording finishes playing.
    var onMineFinished: (@MainActor () -> Void)?
    /// Where "the reciter, then me" stands, or nil when no comparison is running.
    @Published private(set) var compareStep: CompareStep?

    /// `.recording` during a take, `.practice` while the take is played back.
    private(set) var audioSource: AudioSource = .practice

    private let files: PracticeRecordingFiles
    private let coordinator: AudioCoordinator
    private var recorder: AVAudioRecorder?
    private var minePlayer: AVAudioPlayer?
    private var currentFile: URL?

    init(
        files: PracticeRecordingFiles = PracticeRecordingFiles(),
        isAvailable: Bool = MicrophoneUsage.isDeclared(),
        coordinator: AudioCoordinator? = nil
    ) {
        self.files = files
        self.isAvailable = isAvailable
        self.coordinator = coordinator ?? .shared
        super.init()
    }

    /// Clears takes left behind by an earlier visit (for example after the app was closed mid practice).
    func prepare() {
        files.removeAll()
        currentFile = nil
        hasRecording = false
    }

    /// Starts a take, asking for the microphone the first time.
    func startRecording() {
        guard isAvailable, phase != .recording else { return }
        cancelCompare()
        failed = false
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            permissionDenied = false
            beginRecording()
        case .denied:
            permissionDenied = true
        case .undetermined:
            AVAudioApplication.requestRecordPermission { [weak self] granted in
                let owner = self
                Task { @MainActor in
                    guard let owner else { return }
                    owner.permissionDenied = !granted
                    if granted {
                        owner.beginRecording()
                    }
                }
            }
        @unknown default:
            permissionDenied = true
        }
    }

    func stopRecording() {
        guard phase == .recording else { return }
        // No delegate call for a stop asked for here, so a late report cannot touch the next take.
        recorder?.delegate = nil
        recorder?.stop()
        finishRecording(success: true)
    }

    /// Plays the last take. Does nothing when there is none.
    func playMine() {
        guard phase != .recording, hasRecording, let currentFile else { return }
        stopMine()
        audioSource = .practice
        guard coordinator.begin(self),
              let made = try? AVAudioPlayer(contentsOf: currentFile),
              made.play()
        else {
            failed = true
            coordinator.end(self)
            return
        }
        made.delegate = self
        minePlayer = made
        phase = .playingMine
    }

    func stopMine() {
        minePlayer?.stop()
        minePlayer = nil
        if phase == .playingMine {
            phase = .idle
            coordinator.end(self)
        }
    }

    /// Another sound starts, or the headphones went away. A take that was running is kept.
    func audioStop() {
        compareStep = nil
        stopRecording()
        stopMine()
    }

    // MARK: - The reciter, then me

    /// Starts a comparison: the screen plays the reciter once, then calls `reciterFinished()`.
    func beginCompare() {
        guard hasRecording, phase != .recording else { return }
        stopMine()
        compareStep = .reciter
    }

    /// The reciter's part ended: play the person's own take.
    func reciterFinished() {
        guard compareStep == .reciter else { return }
        guard let next = CompareStep.next(after: .reciter) else {
            compareStep = nil
            return
        }
        compareStep = next
        playMine()
        if phase != .playingMine {
            compareStep = nil
        }
    }

    /// The reciter's part was cut off (another sound, unplugged headphones, no connection): the
    /// comparison is over, so the person's own take never starts by itself later.
    func reciterCutOff() {
        if compareStep == .reciter { compareStep = nil }
    }

    /// Ends a comparison and stops the person's own take if it is playing.
    func cancelCompare() {
        compareStep = nil
        stopMine()
    }

    /// Deletes the take.
    func discard() {
        stopMine()
        if phase == .recording {
            recorder?.delegate = nil
            recorder?.stop()
            recorder = nil
            phase = .idle
            coordinator.end(self)
        }
        files.removeAll()
        currentFile = nil
        hasRecording = false
    }

    /// Stops everything and deletes every take. Called when the screen closes.
    func tearDown() {
        compareStep = nil
        discard()
        onMineFinished = nil
    }

    // MARK: - Private

    private func beginRecording() {
        guard phase != .recording else { return }
        stopMine()
        // One take at a time: the last one goes before the new one starts.
        files.removeAll()
        currentFile = nil
        hasRecording = false
        audioSource = .recording
        guard coordinator.begin(self) else {
            takeFailed()
            return
        }
        do {
            let url = try files.newFileURL()
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let made = try AVAudioRecorder(url: url, settings: settings)
            made.delegate = self
            guard made.record(forDuration: Self.maxSeconds) else {
                takeFailed()
                return
            }
            recorder = made
            currentFile = url
            phase = .recording
        } catch {
            takeFailed()
        }
    }

    /// A take that could not start: nothing is kept, and the sound is given back.
    private func takeFailed() {
        failed = true
        files.removeAll()
        coordinator.end(self)
    }

    private func finishRecording(success: Bool) {
        guard phase == .recording else { return }
        recorder = nil
        phase = .idle
        if success, let currentFile, FileManager.default.fileExists(atPath: currentFile.path) {
            hasRecording = true
        } else {
            failed = true
            files.removeAll()
            currentFile = nil
            hasRecording = false
        }
        coordinator.end(self)
    }

    private func mineFinished() {
        guard phase == .playingMine else { return }
        minePlayer = nil
        phase = .idle
        coordinator.end(self)
        compareStep = nil
        onMineFinished?()
    }

    // MARK: - Delegates

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.finishRecording(success: flag)
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor [weak self] in
            self?.finishRecording(success: false)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.mineFinished()
        }
    }
}
