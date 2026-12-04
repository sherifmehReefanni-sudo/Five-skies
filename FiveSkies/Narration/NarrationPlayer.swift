import AVFoundation
import Combine
import Foundation
import UIKit

/// How fast the voice reads, relative to the calm base pace.
enum NarrationSpeed: String, CaseIterable, Equatable, Sendable {
    case slow
    case normal
    case fast

    /// UserDefaults key for the chosen speed.
    static let key = "narration.speed"

    var multiplier: Float {
        switch self {
        case .slow: return 0.8
        case .normal: return 1.0
        case .fast: return 1.2
        }
    }

    var label: String {
        switch self {
        case .slow: return "0.8x"
        case .normal: return "1x"
        case .fast: return "1.2x"
        }
    }

    /// The next speed when the button is tapped: slow, normal, fast, then slow again.
    var next: NarrationSpeed {
        switch self {
        case .slow: return .normal
        case .normal: return .fast
        case .fast: return .slow
        }
    }

    /// The utterance rate for a base rate, kept inside the limits the voice allows.
    func rate(base: Float, minimum: Float, maximum: Float) -> Float {
        min(max(base * multiplier, minimum), maximum)
    }

    static func saved(in defaults: UserDefaults) -> NarrationSpeed {
        defaults.string(forKey: key).flatMap(NarrationSpeed.init(rawValue:)) ?? .normal
    }
}

/// The voice itself. `LiveNarrationEngine` speaks with AVSpeechSynthesizer;
/// `SilentNarrationEngine` makes no sound (unit tests and `-FSFakeListen`).
@MainActor
protocol NarrationSpeechEngine: AnyObject {
    /// Called once when a segment ends by itself. Never called for a segment that was stopped.
    var onFinish: (@MainActor () -> Void)? { get set }
    /// False when the phone has no English voice at all.
    var hasVoice: Bool { get }
    /// Starts reading. False when this text cannot be read (nothing to say, or no voice).
    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool
    func pause()
    func resume()
    /// Stops at once. Safe to call when nothing is being read.
    func stop()
    /// Lets other apps' audio come back. Called only when the recitation is not using the session.
    func releaseSession()
}

/// Reads with AVSpeechSynthesizer on the device. No network and no stored audio.
/// Uses the app's audio session the way `LiveListenSystem` does (`.playback`, `.spokenAudio`).
@MainActor
final class LiveNarrationEngine: NSObject, NarrationSpeechEngine, AVSpeechSynthesizerDelegate {
    /// The same calm pace as the Quran meaning reader.
    static let baseRate: Float = LiveMeaningSpeaker.calmRate
    static let paragraphPause: TimeInterval = 0.25
    /// A heading gets a longer breath before and after, so it sounds like a heading.
    static let headingPauseBefore: TimeInterval = 0.6
    static let headingPauseAfter: TimeInterval = 0.5

    var onFinish: (@MainActor () -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var currentID: ObjectIdentifier?
    /// Kept so the identifier above stays unique while it is read.
    private var current: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.usesApplicationAudioSession = true
        synthesizer.delegate = self
    }

    var hasVoice: Bool {
        LiveMeaningSpeaker.englishVoice() != nil
    }

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        stop()
        // A second guard behind the builders: never a computer voice for Arabic.
        guard ListenMeaningText.isSpeakable(segment.text) else { return false }
        let chosen = voiceIdentifier.flatMap { AVSpeechSynthesisVoice(identifier: $0) }
        guard let voice = chosen ?? LiveMeaningSpeaker.englishVoice() else { return false }
        guard ListenMeaningText.isEnglish(voice.language) else { return false }

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: segment.text)
        utterance.voice = voice
        utterance.rate = speed.rate(
            base: Self.baseRate,
            minimum: AVSpeechUtteranceMinimumSpeechRate,
            maximum: AVSpeechUtteranceMaximumSpeechRate
        )
        switch segment.kind {
        case .heading:
            utterance.preUtteranceDelay = Self.headingPauseBefore
            utterance.postUtteranceDelay = Self.headingPauseAfter
        case .paragraph:
            utterance.preUtteranceDelay = Self.paragraphPause
            utterance.postUtteranceDelay = Self.paragraphPause
        }
        current = utterance
        currentID = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
        return true
    }

    func pause() {
        if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .immediate)
        }
    }

    func resume() {
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
        }
    }

    func stop() {
        currentID = nil
        current = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    func releaseSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            self?.finished(id)
        }
    }

    private func finished(_ id: ObjectIdentifier) {
        guard id == currentID else { return }
        currentID = nil
        current = nil
        onFinish?()
    }
}

/// Silent: records what it was asked to read. Tests end a segment with `finish()`.
/// With `finishesAfter` (used under `-FSFakeListen`) a segment ends by itself after that many seconds.
@MainActor
final class SilentNarrationEngine: NarrationSpeechEngine {
    struct Spoken: Equatable {
        let segment: NarrationSegment
        let voiceIdentifier: String?
        let speed: NarrationSpeed
    }

    var onFinish: (@MainActor () -> Void)?
    var hasVoice = true
    private(set) var spoken: [Spoken] = []
    private(set) var isSpeaking = false
    private(set) var isPaused = false
    private(set) var stopCount = 0
    private(set) var releaseCount = 0

    private let finishesAfter: Double?
    private var generation = 0

    init(finishesAfter: Double? = nil) {
        self.finishesAfter = finishesAfter
    }

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        guard hasVoice, ListenMeaningText.isSpeakable(segment.text) else { return false }
        generation += 1
        spoken.append(Spoken(segment: segment, voiceIdentifier: voiceIdentifier, speed: speed))
        isSpeaking = true
        isPaused = false
        guard let finishesAfter else { return true }
        let token = generation
        let nanoseconds = UInt64(max(0, finishesAfter) * 1_000_000_000)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard let self, self.generation == token, !self.isPaused else { return }
            self.finish()
        }
        return true
    }

    func pause() {
        if isSpeaking { isPaused = true }
    }

    func resume() {
        isPaused = false
    }

    func stop() {
        generation += 1
        stopCount += 1
        isSpeaking = false
        isPaused = false
    }

    func releaseSession() {
        releaseCount += 1
    }

    /// Ends the current segment as if the voice had finished it.
    func finish() {
        guard isSpeaking else { return }
        isSpeaking = false
        isPaused = false
        onFinish?()
    }
}

/// The one narrator for the app: reads a list of segments in order, in English, on the device.
/// Stories, hadith and adhkar screens all use `NarrationPlayer.shared`.
/// It reads with the Five Skies voice. While that voice is not downloaded, or cannot run, the
/// best English voice of the iPhone reads instead: nobody chooses that voice, and the screen
/// says so in one line (`NarrationFallback`).
/// It never plays over the Quran recitation: starting narration pauses the recitation, and the
/// recitation starting stops narration (see `attach(recitation:)`).
/// No lock screen controls: when the app goes to the background narration pauses.
@MainActor
final class NarrationPlayer: ObservableObject {
    enum State: Equatable, Sendable {
        case idle
        case playing
        case paused
    }

    /// A neutral sentence for trying a voice. Never religious text.
    static let sampleSentence = "This is how this voice sounds."
    static let noVoiceMessage = "No English voice is installed on this iPhone."

    /// The one narrator the app uses: silent under `-FSFakeListen`, the device voice otherwise.
    static let shared: NarrationPlayer = {
        let player = NarrationPlayer.live()
        if !ListenLaunch.usesFakes(processInfo: .processInfo) {
            NarrationBackgroundBridge.install(on: player)
        }
        return player
    }()

    static func live(processInfo: ProcessInfo = .processInfo) -> NarrationPlayer {
        if ListenLaunch.usesFakes(processInfo: processInfo) {
            return NarrationPlayer(engine: SilentNarrationEngine(finishesAfter: 3))
        }
        guard StudioVoiceSupport.isBuiltIn else {
            return NarrationPlayer(engine: LiveNarrationEngine(), observesSystem: true)
        }
        // With the studio voice built in, one engine chooses per segment between it and the
        // Apple voice, and falls back to the Apple voice on any error.
        let store = StudioVoiceStore.shared
        // The model runner is shared with the Quran meaning reader, so the model loads once.
        let studio = StudioVoiceEngine(
            synthesizer: StudioVoiceSupport.sharedSynthesizer,
            isInstalled: { StudioVoiceStore.shared.isReady }
        )
        let switcher = StudioVoiceSwitchEngine(apple: LiveNarrationEngine(), studio: studio)
        let player = NarrationPlayer(
            engine: switcher,
            studioIsReady: { StudioVoiceStore.shared.isReady },
            studioFellBack: { [weak switcher] in switcher?.isUsingFallback ?? false },
            observesSystem: true
        )
        switcher.onFallbackChanged = { [weak player] in
            player?.fallbackChanged()
        }
        store.onInstalled = { [weak player] in
            player?.studioVoiceInstalled()
        }
        store.onDeleted = { [weak player, weak studio] in
            studio?.unload()
            player?.studioVoiceRemoved()
        }
        return player
    }

    @Published private(set) var state: State = .idle
    /// What is being read, for example one story. Nil when idle.
    @Published private(set) var sourceID: String?
    @Published private(set) var segments: [NarrationSegment] = []
    /// The segment being read (or paused on).
    @Published private(set) var index = 0
    @Published private(set) var speed: NarrationSpeed
    /// Installed English iPhone voices, best first. Only the first one is ever used, as the
    /// voice that reads when the Five Skies voice cannot. They are never shown as choices.
    @Published private(set) var voices: [NarrationVoiceDescriptor] = []
    /// The voice whose sample is playing, if any.
    @Published private(set) var samplingVoiceID: String?
    /// A short line for the listener when narration could not start.
    @Published private(set) var notice: String?

    private let engine: NarrationSpeechEngine
    private let defaults: UserDefaults
    private let voiceSource: () -> [NarrationVoiceDescriptor]
    private let preferredLanguages: () -> [String]
    /// True when the Five Skies voice is downloaded and can read. Always false in tests
    /// that do not pass it.
    private let studioIsReady: () -> Bool
    /// True while the iPhone voice reads something the Five Skies voice was asked to read.
    private let studioFellBack: () -> Bool

    /// Set when the current segment must be read again from its start on resume
    /// (after an interruption, a sample, or a speed or voice change while paused).
    private var restartsOnResume = false
    /// Set when a segment ended while paused, so resume moves on.
    private var finishedWhilePaused = false
    private weak var recitation: ListenPlayer?
    private var recitationWatch: AnyCancellable?
    private var observers: [NSObjectProtocol] = []

    init(
        engine: NarrationSpeechEngine,
        defaults: UserDefaults = .standard,
        voiceSource: @escaping () -> [NarrationVoiceDescriptor] = { NarrationVoice.installed() },
        preferredLanguages: @escaping () -> [String] = { Locale.preferredLanguages },
        studioIsReady: @escaping () -> Bool = { false },
        studioFellBack: @escaping () -> Bool = { false },
        observesSystem: Bool = false
    ) {
        self.engine = engine
        self.defaults = defaults
        self.voiceSource = voiceSource
        self.preferredLanguages = preferredLanguages
        self.studioIsReady = studioIsReady
        self.studioFellBack = studioFellBack
        self.speed = NarrationSpeed.saved(in: defaults)
        // A voice chosen in an older build becomes the Five Skies voice, silently.
        NarrationVoice.migrateSavedChoice(in: defaults)
        self.voices = NarrationVoiceRanking.ordered(voiceSource(), preferred: preferredLanguages())
        engine.onFinish = { [weak self] in
            self?.segmentFinished()
        }
        if observesSystem {
            addSystemObservers()
        }
    }

    // MARK: - What the screens read

    var isPlaying: Bool { state == .playing }

    func isActive(for source: String) -> Bool {
        state != .idle && sourceID == source
    }

    /// The id of the segment being read for `source`, or nil when that source is not being read.
    func currentSegmentID(for source: String) -> String? {
        guard isActive(for: source), segments.indices.contains(index) else { return nil }
        return segments[index].id
    }

    /// "3 of 12" for the control bar.
    var progressText: String {
        guard !segments.isEmpty else { return "" }
        return "\(min(index + 1, segments.count)) of \(segments.count)"
    }

    /// The iPhone voice that reads when the Five Skies voice cannot, or nil when no English
    /// voice is installed.
    var fallbackVoice: NarrationVoiceDescriptor? {
        NarrationVoiceRanking.best(voices, preferred: preferredLanguages())
    }

    /// True when the Five Skies voice is downloaded, so it is the one asked to read.
    var usesStudioVoice: Bool {
        StudioVoice.isChosenAndReady(saved: StudioVoice.voiceIdentifier, isReady: studioIsReady())
    }

    /// True while the iPhone voice reads something the Five Skies voice was asked to read
    /// (it failed, or it cannot run right now).
    var studioHasFallenBack: Bool {
        studioFellBack()
    }

    /// What `engine.speak` is asked to read with: the Five Skies voice when it is downloaded,
    /// otherwise the best iPhone voice.
    private var speakingVoiceID: String? {
        usesStudioVoice ? StudioVoice.voiceIdentifier : fallbackVoice?.identifier
    }

    // MARK: - Transport

    /// Starts reading `segments` for `source` from `startAt`. Replaces anything being read.
    func play(source: String, segments newSegments: [NarrationSegment], startAt: Int = 0) {
        endSample()
        engine.stop()
        refreshVoices()
        notice = nil
        guard !newSegments.isEmpty else {
            clear()
            return
        }
        guard engine.hasVoice else {
            clear()
            notice = Self.noVoiceMessage
            return
        }
        pauseRecitation()
        sourceID = source
        segments = newSegments
        index = min(max(0, startAt), newSegments.count - 1)
        restartsOnResume = false
        finishedWhilePaused = false
        state = .playing
        speakCurrent()
    }

    func pause() {
        guard state == .playing else { return }
        engine.pause()
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        endSample()
        pauseRecitation()
        state = .playing
        if finishedWhilePaused {
            finishedWhilePaused = false
            restartsOnResume = false
            advance()
        } else if restartsOnResume {
            restartsOnResume = false
            engine.stop()
            speakCurrent()
        } else {
            engine.resume()
        }
    }

    func togglePlayPause() {
        switch state {
        case .playing: pause()
        case .paused: resume()
        case .idle: break
        }
    }

    /// Goes to the next segment and reads it. On the last segment narration ends.
    func skip() {
        guard state != .idle else { return }
        endSample()
        engine.stop()
        finishedWhilePaused = false
        restartsOnResume = false
        if state == .paused {
            pauseRecitation()
            state = .playing
        }
        advance()
    }

    /// Stops and forgets what was being read.
    func stop() {
        stop(releasesSession: true)
    }

    /// Stops only if `source` is the one being read (a screen going away).
    func stop(ifSource source: String) {
        if sourceID == source { stop() }
    }

    func setSpeed(_ newSpeed: NarrationSpeed) {
        guard newSpeed != speed else { return }
        speed = newSpeed
        defaults.set(newSpeed.rawValue, forKey: NarrationSpeed.key)
        restartCurrentSegment()
    }

    func cycleSpeed() {
        setSpeed(speed.next)
    }

    // MARK: - Voices

    /// Reads the installed iPhone voices again (the set can change while the app is away).
    /// A voice value restored from an old backup is migrated here too.
    func refreshVoices() {
        let fresh = NarrationVoiceRanking.ordered(voiceSource(), preferred: preferredLanguages())
        if fresh != voices { voices = fresh }
        NarrationVoice.migrateSavedChoice(in: defaults)
    }

    /// Speaks the neutral sample sentence in one voice. Narration under way is paused first.
    func playSample(voiceIdentifier: String) {
        endSample()
        if state == .playing {
            engine.stop()
            state = .paused
            restartsOnResume = true
        } else if state == .paused {
            engine.stop()
            restartsOnResume = !finishedWhilePaused
        }
        pauseRecitation()
        let sample = NarrationSegment(id: "narrationSample", text: Self.sampleSentence, kind: .paragraph)
        if engine.speak(sample, voiceIdentifier: voiceIdentifier, speed: .normal) {
            samplingVoiceID = voiceIdentifier
        }
    }

    func stopSample() {
        let wasSampling = samplingVoiceID != nil
        endSample()
        if wasSampling, state == .idle, !recitationIsBusy {
            engine.releaseSession()
        }
    }

    // MARK: - Studio voice

    /// The Five Skies voice finished downloading: it reads from the next part on. The part
    /// being read is not started again, so nothing is heard twice.
    func studioVoiceInstalled() {
        objectWillChange.send()
    }

    /// The Five Skies voice files were deleted: the iPhone voice reads the current part again
    /// from its start and goes on from there.
    func studioVoiceRemoved() {
        if NarrationVoice.isStudio(samplingVoiceID) {
            stopSample()
        }
        objectWillChange.send()
        restartCurrentSegment()
    }

    /// The engine began or stopped reading with the iPhone voice in place of the Five Skies
    /// voice: the screens show or hide their one line about it.
    func fallbackChanged() {
        objectWillChange.send()
    }

    // MARK: - Quran recitation

    /// Links the recitation player so the two never play together. Safe to call again.
    func attach(recitation player: ListenPlayer) {
        guard recitation !== player else { return }
        recitation = player
        NarrationBackgroundBridge.installed?.attach(recitation: player)
        recitationWatch = player.objectWillChange.sink { [weak self] _ in
            // The change has not happened yet: look after it has.
            Task { @MainActor [weak self] in
                self?.recitationChanged()
            }
        }
    }

    private var recitationIsBusy: Bool {
        guard let recitation else { return false }
        return recitation.state == .playing || recitation.state == .loading
    }

    private func pauseRecitation() {
        guard let recitation, recitationIsBusy else { return }
        recitation.pause()
    }

    /// The recitation started while the voice was reading: the voice gives way.
    private func recitationChanged() {
        guard recitationIsBusy else { return }
        if samplingVoiceID != nil {
            endSample()
        }
        if state != .idle {
            stop(releasesSession: false)
        }
    }

    // MARK: - Internals

    private func speakCurrent() {
        while index < segments.count {
            let voice = speakingVoiceID
            if engine.speak(segments[index], voiceIdentifier: voice, speed: speed) {
                return
            }
            if index + 1 >= segments.count { break }
            index += 1
        }
        stop(releasesSession: true)
    }

    /// Called with the source id when a source has been read to its end (not when stopped by hand).
    var onSourceFinished: (@MainActor (String) -> Void)?

    private func advance() {
        if index + 1 < segments.count {
            index += 1
            speakCurrent()
        } else {
            let finished = sourceID
            stop(releasesSession: true)
            if let finished { onSourceFinished?(finished) }
        }
    }

    private func segmentFinished() {
        if samplingVoiceID != nil {
            samplingVoiceID = nil
            if state == .idle, !recitationIsBusy {
                engine.releaseSession()
            }
            return
        }
        switch state {
        case .playing:
            advance()
        case .paused:
            finishedWhilePaused = true
        case .idle:
            break
        }
    }

    /// Reads the current segment again from its start, with the new speed or voice.
    private func restartCurrentSegment() {
        guard samplingVoiceID == nil else { return }
        switch state {
        case .playing:
            engine.stop()
            speakCurrent()
        case .paused:
            if !finishedWhilePaused { restartsOnResume = true }
        case .idle:
            break
        }
    }

    private func endSample() {
        guard samplingVoiceID != nil else { return }
        samplingVoiceID = nil
        engine.stop()
    }

    private func stop(releasesSession: Bool) {
        let wasActive = state != .idle || samplingVoiceID != nil
        samplingVoiceID = nil
        engine.stop()
        clear()
        if wasActive, releasesSession, !recitationIsBusy {
            engine.releaseSession()
        }
    }

    private func clear() {
        state = .idle
        sourceID = nil
        segments = []
        index = 0
        restartsOnResume = false
        finishedWhilePaused = false
    }

    // MARK: - System

    /// A phone call or another app took the sound: pause, and read the segment again on resume.
    func interrupted() {
        endSample()
        guard state == .playing else { return }
        engine.stop()
        state = .paused
        restartsOnResume = true
    }

    private func addSystemObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated {
                guard let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue),
                      type == .began
                else { return }
                self?.interrupted()
            }
        })
        observers.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshVoices()
            }
        })
    }
}
