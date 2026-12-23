import AVFoundation
import Foundation
import UIKit
#if canImport(FluidAudio)
import FluidAudio
#endif

/// Turns one piece of English text into a WAV file in memory. The live one runs the neural model
/// on the iPhone; tests use a fake.
protocol StudioVoiceSynthesizing: AnyObject, Sendable {
    func audio(for text: String, speed: Float) async throws -> Data
    /// Frees the model's memory. It loads again the next time it is needed.
    func unload() async
}

enum StudioVoiceEngineError: Error {
    case emptyAudio
    case notPlayable
}

/// A narration engine that can also say "I could not read this", so the Apple voice takes over.
@MainActor
protocol StudioVoiceSpeechEngine: NarrationSpeechEngine {
    /// Called once when the segment being read cannot be finished. Never called after `stop()`.
    var onFailure: (@MainActor () -> Void)? { get set }
}

/// Where the studio voice comes from on this build.
enum StudioVoiceSupport {
    /// True when the app was built with the FluidAudio package. Without it the app still builds
    /// and runs, the Voice screen says the voice is not available and the Apple voice reads everything.
    static var isBuiltIn: Bool {
        #if canImport(FluidAudio)
        return true
        #else
        return false
        #endif
    }

    /// True when the voice may be offered and the "iPhone's voice" line may show: the voice is
    /// built in and this is not a silent test or screenshot run (`-FSFakeListen`).
    static var isOffered: Bool {
        isBuiltIn && !ListenLaunch.usesFakes()
    }

    /// True with the phone locked or another app in front.
    @MainActor
    static var isInBackground: Bool {
        UIApplication.shared.applicationState == .background
    }

    /// The model runner for the files in `directory`, or nil on a build without the package.
    static func makeSynthesizer(directory: URL, voiceStyleURL: URL) -> StudioVoiceSynthesizing? {
        #if canImport(FluidAudio)
        return StudioVoiceSupertonic(directory: directory, voiceStyleURL: voiceStyleURL)
        #else
        return nil
        #endif
    }

    /// The one model runner for the app, or nil on a build without the package. The narrator
    /// and the Quran meaning reader both use it, so the model is in memory once.
    @MainActor
    static let sharedSynthesizer: StudioVoiceWarmSynthesizer? = {
        let store = StudioVoiceStore.shared
        guard let base = makeSynthesizer(directory: store.root, voiceStyleURL: store.voiceStyleURL) else {
            return nil
        }
        return StudioVoiceWarmSynthesizer(base: base)
    }()
}

/// Wraps a model runner and remembers whether the model is loaded ("warm"): true after any
/// sound was made, false again after `unload()`. `warmUp()` loads the model in the background
/// by making one short neutral sentence and dropping the sound, so a caller that must not wait
/// (the Quran meaning reader) can use the Apple voice until the studio voice is warm.
final class StudioVoiceWarmSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    private let base: StudioVoiceSynthesizing
    private let phrase: String
    private let lock = NSLock()
    private var warm = false
    private var warming = false
    private var warmUpFailures = 0

    /// A neutral sentence, never religious text. Its sound is dropped.
    static let warmUpPhrase = "This is how this voice sounds."

    init(base: StudioVoiceSynthesizing, phrase: String = StudioVoiceWarmSynthesizer.warmUpPhrase) {
        self.base = base
        self.phrase = phrase
    }

    /// True when the model is loaded, so the next sound comes without the loading wait.
    var isWarm: Bool {
        lock.lock()
        defer { lock.unlock() }
        return warm
    }

    func audio(for text: String, speed: Float) async throws -> Data {
        let sound = try await base.audio(for: text, speed: speed)
        setWarm(true)
        return sound
    }

    func unload() async {
        setWarm(false)
        await base.unload()
    }

    /// Starts loading the model off the main thread. Does nothing when it is warm, when a
    /// warm-up is under way, or after `StudioVoice.failureLimit` warm-ups failed in this run.
    func warmUp() {
        guard beginWarmUp() else { return }
        let phrase = self.phrase
        Task.detached(priority: .utility) { [self] in
            let made = try? await self.audio(for: phrase, speed: 1)
            self.endWarmUp(succeeded: made != nil)
        }
    }

    private func setWarm(_ value: Bool) {
        lock.lock()
        warm = value
        lock.unlock()
    }

    private func beginWarmUp() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !warm, !warming, warmUpFailures < StudioVoice.failureLimit else { return false }
        warming = true
        return true
    }

    private func endWarmUp(succeeded: Bool) {
        lock.lock()
        warming = false
        if !succeeded { warmUpFailures += 1 }
        lock.unlock()
    }
}

#if canImport(FluidAudio)
/// Supertonic 3 through FluidAudio. `directory` holds the `supertonic-3` folder that
/// `StudioVoiceStore` downloaded and verified, so FluidAudio finds every file and downloads nothing.
actor StudioVoiceSupertonic: StudioVoiceSynthesizing {
    private struct Loaded: Sendable {
        let manager: Supertonic3Manager
        let style: Supertonic3VoiceStyle
    }

    private let directory: URL
    private let voiceStyleURL: URL
    private var loading: Task<Loaded, Error>?

    init(directory: URL, voiceStyleURL: URL) {
        self.directory = directory
        self.voiceStyleURL = voiceStyleURL
    }

    func audio(for text: String, speed: Float) async throws -> Data {
        let loaded = try await load()
        let result = try await loaded.manager.synthesize(
            text: text,
            language: StudioVoice.language,
            style: loaded.style,
            speed: speed
        )
        guard !result.samples.isEmpty else { throw StudioVoiceEngineError.emptyAudio }
        return StudioVoiceWAV.data(samples: result.samples, sampleRate: StudioVoice.sampleRate)
    }

    func unload() async {
        let pending = loading
        loading = nil
        if let pending, let loaded = try? await pending.value {
            await loaded.manager.cleanup()
        }
    }

    /// Loads the four Core ML models and the voice once. A second caller waits for the first.
    private func load() async throws -> Loaded {
        if let loading {
            return try await loading.value
        }
        let directory = self.directory
        let voiceStyleURL = self.voiceStyleURL
        let task = Task<Loaded, Error> {
            let manager = Supertonic3Manager(directory: directory)
            try await manager.initialize()
            let style = try Supertonic3VoiceStyle.load(from: voiceStyleURL)
            return Loaded(manager: manager, style: style)
        }
        loading = task
        do {
            return try await task.value
        } catch {
            loading = nil
            throw error
        }
    }
}
#endif

/// Reads one narration segment with the studio voice.
/// The segment is cut into sentences (`StudioVoiceQueue`). Each sentence is made off the main
/// thread and played with AVAudioPlayer; the next sentence is made while the current one plays.
/// Any error, and a sentence that takes too long, ends the segment through `onFailure`, and
/// `StudioVoiceSwitchEngine` reads it again with the Apple voice. iOS may refuse or starve Core ML
/// work while the phone is locked: that rests the voice until the app is on the screen again, and
/// does not count as one of the failures that switch it off.
/// It never touches the audio session: its owner has it from `AudioCoordinator`.
@MainActor
final class StudioVoiceEngine: NSObject, StudioVoiceSpeechEngine, AVAudioPlayerDelegate {
    var onFinish: (@MainActor () -> Void)?
    var onFailure: (@MainActor () -> Void)?

    private let synthesizer: StudioVoiceSynthesizing?
    private let isInstalled: @MainActor () -> Bool
    private let isWarm: @MainActor () -> Bool
    private let isInBackground: @MainActor () -> Bool
    private let makeLimit: @MainActor (Bool) -> TimeInterval

    private var pieces: [String] = []
    private var plan = StudioVoicePlan(count: 0)
    private var sounds: [Int: Data] = [:]
    private var speed: Float = 1
    private var pauseAfterSegment: Double = 0
    /// Changes on every `speak` and `stop`, so late results of an old segment are dropped.
    private var generation = 0
    private var isMaking = false
    /// Gives up on the sentence being made.
    private var makeWatch: Task<Void, Never>?
    /// Failed with the phone locked: not tried again until the app is on the screen.
    private var restsInBackground = false
    /// Too slow while the model was still loading: not tried again until it has loaded, that load
    /// has failed, or the app comes back to the screen.
    private var restsUntilWarm = false
    /// The call that was too slow, whose answer still says how that load ended.
    private var slowLoad: Int?
    private var isPaused = false
    private var player: AVAudioPlayer?
    private(set) var failureCount = 0
    private var memoryObserver: NSObjectProtocol?
    private var foregroundObserver: NSObjectProtocol?

    init(
        synthesizer: StudioVoiceSynthesizing?,
        isInstalled: @escaping @MainActor () -> Bool,
        unloadsOnMemoryWarning: Bool = true,
        isWarm: (@MainActor () -> Bool)? = nil,
        isInBackground: (@MainActor () -> Bool)? = nil,
        makeLimit: (@MainActor (Bool) -> TimeInterval)? = nil
    ) {
        self.synthesizer = synthesizer
        self.isInstalled = isInstalled
        self.isWarm = isWarm ?? { (synthesizer as? StudioVoiceWarmSynthesizer)?.isWarm ?? true }
        self.isInBackground = isInBackground ?? { StudioVoiceSupport.isInBackground }
        self.makeLimit = makeLimit ?? { StudioVoice.makeLimit(isWarm: $0) }
        super.init()
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.endSlowLoad()
            }
        }
        if unloadsOnMemoryWarning {
            memoryObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.memoryWarning()
                }
            }
        }
    }

    /// True when the studio voice can read right now: built in, downloaded, and not failing.
    var hasVoice: Bool {
        synthesizer != nil && failureCount < StudioVoice.failureLimit && isInstalled() && !isResting
    }

    private var isResting: Bool {
        (restsInBackground && isInBackground()) || (restsUntilWarm && !isWarm())
    }

    /// True while a segment is being made or played.
    var isBusy: Bool { !pieces.isEmpty }

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        stop()
        guard hasVoice else { return false }
        // The same guard as the Apple voice: never a computer voice for Arabic.
        guard ListenMeaningText.isSpeakable(segment.text) else { return false }
        let cut = StudioVoiceQueue.pieces(segment.text)
        guard !cut.isEmpty else { return false }

        generation += 1
        pieces = cut
        plan = StudioVoicePlan(count: cut.count)
        sounds = [:]
        isPaused = false
        self.speed = StudioVoice.synthesisSpeed(for: speed)
        pauseAfterSegment = StudioVoice.pause(after: segment.kind)
        makeNext()
        return true
    }

    func pause() {
        guard isBusy else { return }
        isPaused = true
        player?.pause()
    }

    func resume() {
        guard isBusy else { return }
        isPaused = false
        if let player {
            if !player.play() {
                fail(generation)
            }
        } else {
            playIfReady()
        }
    }

    func stop() {
        generation += 1
        if let player {
            player.delegate = nil
            player.stop()
        }
        player = nil
        pieces = []
        plan = StudioVoicePlan(count: 0)
        sounds = [:]
        isMaking = false
        makeWatch?.cancel()
        makeWatch = nil
        isPaused = false
    }

    /// Frees the model (after the files are deleted, or when memory is short and nothing plays).
    func unload() {
        stop()
        guard let synthesizer else { return }
        Task {
            await synthesizer.unload()
        }
    }

    // MARK: - Making sound

    private func makeNext() {
        guard !isMaking, let synthesizer, let index = plan.nextToPrepare(), pieces.indices.contains(index) else {
            return
        }
        isMaking = true
        let token = generation
        let text = pieces[index]
        let speed = self.speed
        let isLast = index == pieces.count - 1
        let silence = isLast ? pauseAfterSegment : 0
        let wasWarm = isWarm()
        startMakeWatch(token, wasWarm: wasWarm)
        Task { [weak self] in
            do {
                var sound = try await synthesizer.audio(for: text, speed: speed)
                if silence > 0 {
                    sound = StudioVoiceEngine.appendingSilence(to: sound, seconds: silence)
                }
                self?.slowLoadAnswered(token, failed: false)
                self?.made(index, sound, token)
            } catch {
                self?.slowLoadAnswered(token, failed: true)
                self?.makingFailed(token)
            }
        }
    }

    /// The answer to a call that was given up on while the model loaded. Its sound is not used, but
    /// the voice may read again: with the model loaded now, or by loading it once more.
    private func slowLoadAnswered(_ token: Int, failed: Bool) {
        guard token == slowLoad else { return }
        endSlowLoad()
        guard failed else { return }
        if isInBackground() {
            restsInBackground = true
        } else {
            failureCount += 1
        }
    }

    private func endSlowLoad() {
        slowLoad = nil
        restsUntilWarm = false
    }

    private func made(_ index: Int, _ sound: Data, _ token: Int) {
        guard token == generation else { return }
        isMaking = false
        makeWatch?.cancel()
        makeWatch = nil
        restsInBackground = false
        endSlowLoad()
        sounds[index] = sound
        plan.markPrepared(index)
        playIfReady()
        makeNext()
    }

    private func makingFailed(_ token: Int) {
        guard token == generation else { return }
        isMaking = false
        if isInBackground() {
            giveWay { $0.restsInBackground = true }
        } else {
            fail(token)
        }
    }

    /// The model cannot be told to stop, and a call that never answers would leave the listener in
    /// silence: after the limit its answer is no longer waited for.
    private func startMakeWatch(_ token: Int, wasWarm: Bool) {
        let nanoseconds = UInt64(max(0, makeLimit(wasWarm)) * 1_000_000_000)
        makeWatch?.cancel()
        makeWatch = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled, let self, self.generation == token, self.isMaking else { return }
            if wasWarm {
                self.makingFailed(token)
            } else {
                self.giveWay {
                    $0.restsUntilWarm = true
                    $0.slowLoad = token
                }
            }
        }
    }

    /// Ends the segment without counting a failure.
    private func giveWay(_ rest: (StudioVoiceEngine) -> Void) {
        rest(self)
        stop()
        onFailure?()
    }

    // MARK: - Playing

    private func playIfReady() {
        guard player == nil, !isPaused, plan.canPlay, let sound = sounds[plan.playing] else { return }
        do {
            let next = try AVAudioPlayer(data: sound)
            next.delegate = self
            guard next.prepareToPlay(), next.play() else {
                throw StudioVoiceEngineError.notPlayable
            }
            player = next
        } catch {
            fail(generation)
        }
    }

    private func pieceFinished(_ id: ObjectIdentifier, successfully: Bool) {
        guard let player, ObjectIdentifier(player) == id else { return }
        guard successfully else {
            fail(generation)
            return
        }
        self.player = nil
        sounds[plan.playing] = nil
        plan.advance()
        if plan.isFinished {
            pieces = []
            sounds = [:]
            generation += 1
            onFinish?()
        } else {
            playIfReady()
            makeNext()
        }
    }

    private func fail(_ token: Int) {
        guard token == generation else { return }
        failureCount += 1
        stop()
        onFailure?()
    }

    private func memoryWarning() {
        guard !isBusy, let synthesizer else { return }
        Task {
            await synthesizer.unload()
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.pieceFinished(id, successfully: flag)
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.pieceFinished(id, successfully: false)
        }
    }

    /// `sound` is a WAV made by `StudioVoiceWAV`: 16 bit mono. Adds silence and fixes the two
    /// length fields in the header.
    nonisolated static func appendingSilence(to sound: Data, seconds: Double) -> Data {
        let header = StudioVoiceWAV.headerSize
        guard sound.count >= header, seconds > 0 else { return sound }
        let frames = Int((seconds * Double(StudioVoice.sampleRate)).rounded())
        guard frames > 0 else { return sound }
        var bytes = [UInt8](sound)
        bytes.append(contentsOf: [UInt8](repeating: 0, count: frames * 2))
        let dataSize = UInt32(bytes.count - header)
        let riffSize = UInt32(bytes.count - 8)
        write(riffSize, at: 4, in: &bytes)
        write(dataSize, at: 40, in: &bytes)
        return Data(bytes)
    }

    nonisolated private static func write(_ value: UInt32, at offset: Int, in bytes: inout [UInt8]) {
        bytes[offset] = UInt8(value & 0xFF)
        bytes[offset + 1] = UInt8((value >> 8) & 0xFF)
        bytes[offset + 2] = UInt8((value >> 16) & 0xFF)
        bytes[offset + 3] = UInt8((value >> 24) & 0xFF)
    }
}

/// Chooses between the studio voice and the Apple voice for each segment.
/// The player asks for the studio voice by passing `StudioVoice.voiceIdentifier`. If the studio
/// voice is not ready, or fails part way, the same segment is read by the Apple voice instead.
@MainActor
final class StudioVoiceSwitchEngine: NarrationSpeechEngine {
    private enum Speaker {
        case apple
        case studio
    }

    var onFinish: (@MainActor () -> Void)?

    private let apple: NarrationSpeechEngine
    private let studio: StudioVoiceSpeechEngine
    private var speaker: Speaker = .apple
    /// What the studio voice is reading, kept so the Apple voice can read it again on a failure.
    private var studioSegment: NarrationSegment?
    private var studioSpeed: NarrationSpeed = .normal
    private var isPaused = false
    /// The studio voice failed while paused: the Apple voice reads this on resume, not before.
    private var appleWaits: NarrationSegment?
    /// How many times the Apple voice had to take over. For tests.
    private(set) var fallbackCount = 0
    /// True while the Apple voice reads a segment the studio voice was asked to read.
    private(set) var isUsingFallback = false
    /// Called when `isUsingFallback` changes, so the screen can show or hide its one line.
    var onFallbackChanged: (@MainActor () -> Void)?

    init(apple: NarrationSpeechEngine, studio: StudioVoiceSpeechEngine) {
        self.apple = apple
        self.studio = studio
        apple.onFinish = { [weak self] in
            self?.finished(.apple)
        }
        studio.onFinish = { [weak self] in
            self?.finished(.studio)
        }
        studio.onFailure = { [weak self] in
            self?.studioFailed()
        }
    }

    var hasVoice: Bool {
        apple.hasVoice || studio.hasVoice
    }

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        stop()
        guard voiceIdentifier == StudioVoice.voiceIdentifier else {
            speaker = .apple
            setUsingFallback(false)
            return apple.speak(segment, voiceIdentifier: voiceIdentifier, speed: speed)
        }
        if studio.speak(segment, voiceIdentifier: voiceIdentifier, speed: speed) {
            speaker = .studio
            studioSegment = segment
            studioSpeed = speed
            setUsingFallback(false)
            return true
        }
        // Not ready: the Apple voice reads with its own best voice.
        speaker = .apple
        setUsingFallback(true)
        return apple.speak(segment, voiceIdentifier: nil, speed: speed)
    }

    private func setUsingFallback(_ value: Bool) {
        guard value != isUsingFallback else { return }
        isUsingFallback = value
        onFallbackChanged?()
    }

    func pause() {
        isPaused = true
        switch speaker {
        case .apple: apple.pause()
        case .studio: studio.pause()
        }
    }

    func resume() {
        isPaused = false
        if let segment = appleWaits {
            appleWaits = nil
            readWithApple(segment)
            return
        }
        switch speaker {
        case .apple: apple.resume()
        case .studio: studio.resume()
        }
    }

    func stop() {
        studioSegment = nil
        appleWaits = nil
        isPaused = false
        apple.stop()
        studio.stop()
    }

    private func finished(_ who: Speaker) {
        guard who == speaker else { return }
        studioSegment = nil
        onFinish?()
    }

    private func studioFailed() {
        guard speaker == .studio, let segment = studioSegment else { return }
        studioSegment = nil
        speaker = .apple
        fallbackCount += 1
        setUsingFallback(true)
        if isPaused {
            appleWaits = segment
        } else {
            readWithApple(segment)
        }
    }

    private func readWithApple(_ segment: NarrationSegment) {
        if !apple.speak(segment, voiceIdentifier: nil, speed: studioSpeed) {
            // No Apple voice either: move on instead of waiting for ever.
            onFinish?()
        }
    }
}
