import AVFoundation
import Foundation

/// Reads an ayah's English meaning aloud between ayahs (docs/LEARN_LISTEN_PLAN.md section 6:
/// an English computer voice for English text only, never for any Arabic, Quran or dua).
/// `LiveMeaningSpeaker` reads with the Five Skies voice when it is downloaded, otherwise
/// with AVSpeechSynthesizer; `SimulatedMeaningSpeaker` (debug builds only) is silent and is used in
/// unit tests and under `-FSFakeListen`, so tests and screenshots never speak.
@MainActor
protocol MeaningSpeaking: AnyObject {
    /// Starts reading `text`. Calls `completion` once when the reading ends by itself, or when
    /// the text could not be read.
    /// After `stop()` the completion of the stopped reading is never called.
    func speak(_ text: String, completion: @escaping @MainActor () -> Void)
    /// Stops at once. Safe to call when nothing is being read.
    func stop()
}

/// Checks for the meaning reader. Pure functions, no Arabic literals (scalar ranges only).
enum ListenMeaningText {
    /// The line the player shows while a meaning is read, for example "Meaning · Translator".
    static func label(for meaning: AyahMeaning) -> String {
        "Meaning \u{00B7} \(meaning.source)"
    }

    /// Unicode blocks of the Arabic script, as code point ranges.
    static let arabicScriptRanges: [ClosedRange<UInt32>] = [
        0x0600...0x06FF, // Arabic
        0x0750...0x077F, // Arabic Supplement
        0x0870...0x089F, // Arabic Extended-B
        0x08A0...0x08FF, // Arabic Extended-A
        0xFB50...0xFDFF, // Arabic Presentation Forms-A
        0xFE70...0xFEFF, // Arabic Presentation Forms-B
        0x10E60...0x10E7F, // Rumi Numeral Symbols
        0x10EC0...0x10EFF, // Arabic Extended-C
        0x1EC70...0x1ECBF, // Indic Siyaq Numbers
        0x1ED00...0x1ED4F, // Ottoman Siyaq Numbers
        0x1EE00...0x1EEFF, // Arabic Mathematical Alphabetic Symbols
    ]

    static func containsArabicScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            arabicScriptRanges.contains { $0.contains(scalar.value) }
        }
    }

    /// True only for text a computer voice may read: some letters or digits, and not one
    /// scalar from an Arabic block.
    static func isSpeakable(_ text: String) -> Bool {
        guard !containsArabicScript(text) else { return false }
        return text.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    /// Language codes to try for the voice, best first: the listener's own English choices
    /// (for example "en-GB"), then "en-US". Codes that are not English are left out.
    static func voiceLanguages(preferred: [String]) -> [String] {
        var codes: [String] = []
        for code in preferred where isEnglish(code) && !codes.contains(code) {
            codes.append(code)
        }
        if !codes.contains("en-US") {
            codes.append("en-US")
        }
        return codes
    }

    /// One installed voice, reduced to what the choice needs (pure, for tests).
    struct VoiceCandidate: Equatable {
        let identifier: String
        let language: String
        /// 3 premium, 2 enhanced, 1 default (compact).
        let qualityRank: Int
    }

    /// The best English voice (FABLE R2, Nov 28): highest quality first, then the listener's
    /// own English choices in order, then American English, then any English. Stable on ties.
    static func bestVoice(_ candidates: [VoiceCandidate], preferred: [String]) -> VoiceCandidate? {
        let order = voiceLanguages(preferred: preferred).map { $0.lowercased().replacingOccurrences(of: "_", with: "-") }
        func languageRank(_ language: String) -> Int {
            let code = language.lowercased().replacingOccurrences(of: "_", with: "-")
            return order.firstIndex(of: code) ?? order.count
        }
        return candidates
            .filter { isEnglish($0.language) }
            .sorted { left, right in
                if left.qualityRank != right.qualityRank { return left.qualityRank > right.qualityRank }
                let l = languageRank(left.language), r = languageRank(right.language)
                if l != r { return l < r }
                return left.identifier < right.identifier
            }
            .first
    }

    /// "Device voice" hint for the Reading sheet, when only the compact voice is installed.
    /// Path from Apple's iPhone support page "Adjust voice and speed for VoiceOver and Speak Screen".
    static let betterVoiceHint = "For a more natural voice, download an Enhanced or Premium English voice in Settings > Accessibility > Spoken Content > Voices."

    /// How long the Apple voice may take to start. It normally starts in well under a second.
    static let appleStartLimit: TimeInterval = 6

    /// How long the studio voice may take for `text` (making the sound and playing it) before
    /// the Apple voice takes over, so a stuck model can never stall the recitation.
    /// Generous: about three times a slow reading, plus 20 seconds.
    static func studioStallLimit(for text: String) -> TimeInterval {
        20 + 0.2 * Double(text.count)
    }

    static func isEnglish(_ languageCode: String) -> Bool {
        let lower = languageCode.lowercased()
        return lower == "en" || lower.hasPrefix("en-") || lower.hasPrefix("en_")
    }
}

/// The voice of the Quran meaning reader. It reads with the Five Skies voice when it is
/// downloaded (the same rule as `NarrationPlayer`), and with the best Apple voice
/// otherwise, or when the Five Skies voice is still loading or fails. Nobody chooses the Apple voice.
/// It is a guest of the recitation (`AudioCoordinator.admits`): it uses the audio session the
/// recitation holds and never takes the sound from it, so it keeps reading with the screen locked.
@MainActor
final class LiveMeaningSpeaker: MeaningSpeaking {
    /// A little slower than the system default.
    static let calmRate: Float = AVSpeechUtteranceDefaultSpeechRate * 0.9
    static let pauseAround: TimeInterval = 0.3

    private let route: MeaningSpeaking
    private let coordinator: AudioCoordinator
    /// Changes on every `speak` and `stop`, so a late "not now" ending is dropped.
    private var generation = 0

    init(coordinator: AudioCoordinator? = nil) {
        self.coordinator = coordinator ?? .shared
        let apple = AppleMeaningSpeaker()
        #if canImport(FluidAudio)
        let shared = StudioVoiceSupport.sharedSynthesizer
        // The narrator's engine frees the model when memory is short; this one shares that model.
        let studio = StudioVoiceEngine(
            synthesizer: shared,
            isInstalled: { StudioVoiceStore.shared.isReady },
            unloadsOnMemoryWarning: false
        )
        route = StudioMeaningSpeaker(
            apple: apple,
            studio: studio,
            wantsStudio: {
                StudioVoice.isChosenAndReady(
                    saved: NarrationVoice.savedIdentifier(),
                    isReady: StudioVoiceStore.shared.isReady
                )
            },
            isWarm: { shared?.isWarm ?? false },
            warmUp: {
                // Loading a model with the screen locked may be refused, and a refusal would count
                // against the voice: it loads the next time the app is on the screen.
                guard !StudioVoiceSupport.isInBackground else { return }
                shared?.warmUp()
            }
        )
        #else
        route = apple
        #endif
    }

    /// The speech string gets the same cleaning as narration (`NarrationText.speechString`).
    /// The text on screen is never built from it.
    func speak(_ text: String, completion: @escaping @MainActor () -> Void) {
        generation += 1
        guard coordinator.admits(.meaning) else {
            // Something else has the sound: say nothing over it.
            route.stop()
            let token = generation
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                completion()
            }
            return
        }
        route.speak(NarrationText.speechString(text), completion: completion)
    }

    func stop() {
        generation += 1
        route.stop()
    }

    /// The best English voice installed (premium, then enhanced, then default), preferring the
    /// listener's own English dialects. Novelty and Personal Voice voices are left out.
    /// Nil when the device has no English voice. No stored choice: there is no Apple voice picker.
    static func englishVoice() -> AVSpeechSynthesisVoice? {
        let voices = installedEnglishVoices()
        let candidates = voices.map(Self.candidate)
        guard let best = ListenMeaningText.bestVoice(candidates, preferred: Locale.preferredLanguages) else {
            return nil
        }
        return voices.first { $0.identifier == best.identifier }
    }

    /// True when the best English voice on the phone is only the compact one.
    static func hasOnlyCompactEnglishVoice() -> Bool {
        let best = ListenMeaningText.bestVoice(installedEnglishVoices().map(Self.candidate), preferred: Locale.preferredLanguages)
        return (best?.qualityRank ?? 1) <= 1
    }

    private static func installedEnglishVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { voice in
            ListenMeaningText.isEnglish(voice.language)
                && !voice.voiceTraits.contains(.isNoveltyVoice)
                && !voice.voiceTraits.contains(.isPersonalVoice)
        }
    }

    private static func candidate(_ voice: AVSpeechSynthesisVoice) -> ListenMeaningText.VoiceCandidate {
        let rank: Int
        switch voice.quality {
        case .premium: rank = 3
        case .enhanced: rank = 2
        default: rank = 1
        }
        return ListenMeaningText.VoiceCandidate(identifier: voice.identifier, language: voice.language, qualityRank: rank)
    }
}

/// Reads with AVSpeechSynthesizer in an English voice, at a calm pace.
/// The completion is called once when the reading ends by itself, also when there was nothing
/// to read, no voice, or iOS cut the reading short or never started it, and never after `stop()`.
@MainActor
final class AppleMeaningSpeaker: NSObject, MeaningSpeaking, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var currentID: ObjectIdentifier?
    /// Kept so the identifier above stays unique while it is read.
    private var current: AVSpeechUtterance?
    private var completion: (@MainActor () -> Void)?
    /// Changes on every `speak` and `stop`, so a late "nothing to read" ending is dropped.
    private var generation = 0
    private var hasStarted = false
    /// Ends a reading that iOS accepted but never started or never finished.
    private var watch: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.usesApplicationAudioSession = true
        synthesizer.delegate = self
    }

    func speak(_ text: String, completion: @escaping @MainActor () -> Void) {
        stop()
        self.completion = completion
        // A second guard behind the player's: never a computer voice for Arabic.
        guard ListenMeaningText.isSpeakable(text), let voice = LiveMeaningSpeaker.englishVoice() else {
            let token = generation
            Task { @MainActor [weak self] in
                self?.nothingToRead(token)
            }
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = LiveMeaningSpeaker.calmRate
        utterance.preUtteranceDelay = LiveMeaningSpeaker.pauseAround
        utterance.postUtteranceDelay = LiveMeaningSpeaker.pauseAround
        current = utterance
        currentID = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
        startWatch(ObjectIdentifier(utterance), text)
    }

    func stop() {
        generation += 1
        completion = nil
        endReading()
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            self?.finished(id)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, id == self.currentID else { return }
            self.hasStarted = true
        }
    }

    /// Cancelled by iOS. A stop asked for here has cleared `currentID` first, so it is not counted.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            self?.finished(id)
        }
    }

    private func startWatch(_ id: ObjectIdentifier, _ text: String) {
        let limit = ListenMeaningText.studioStallLimit(for: text)
        watch = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ListenMeaningText.appleStartLimit * 1_000_000_000))
            guard !Task.isCancelled, let self, self.currentID == id else { return }
            if self.hasStarted {
                try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
                guard !Task.isCancelled, self.currentID == id else { return }
            }
            let completion = self.completion
            self.stop()
            completion?()
        }
    }

    private func endReading() {
        watch?.cancel()
        watch = nil
        hasStarted = false
        currentID = nil
        current = nil
    }

    private func nothingToRead(_ token: Int) {
        guard token == generation, let completion else { return }
        generation += 1
        self.completion = nil
        completion()
    }

    private func finished(_ id: ObjectIdentifier) {
        guard id == currentID, let completion else { return }
        generation += 1
        self.completion = nil
        endReading()
        completion()
    }
}

/// Chooses between the studio voice and the Apple voice for one meaning, and makes sure the
/// completion is called exactly once: when the text was read, or when it could not be read.
/// Every `speak` and `stop` changes `generation`, and an ending only counts when it carries the
/// generation of the reading under way, so a stopped or replaced reading can never call back.
/// The studio engine cuts the text into sentences itself (`StudioVoiceQueue`), so one meaning is
/// one segment and one `speak`.
@MainActor
final class StudioMeaningSpeaker: MeaningSpeaking {
    static let segmentID = "quranMeaning"

    private let apple: MeaningSpeaking
    private let studio: StudioVoiceSpeechEngine
    private let wantsStudio: @MainActor () -> Bool
    private let isWarm: @MainActor () -> Bool
    private let warmUp: @MainActor () -> Void
    private let stallLimit: @MainActor (String) -> TimeInterval?

    private var generation = 0
    private var completion: (@MainActor () -> Void)?
    /// What the studio voice is reading, kept so the Apple voice can read it again on a failure.
    private var studioText: String?
    private var watch: Task<Void, Never>?
    /// How many times the Apple voice took over from the studio voice. For tests.
    private(set) var fallbackCount = 0
    /// How many times the model was asked to load while the Apple voice read. For tests.
    private(set) var warmUpCount = 0

    /// `wantsStudio`: the shared rule (`StudioVoice.isChosenAndReady`). `isWarm`: the model is
    /// loaded. `warmUp`: start loading it in the background. `stallLimit`: seconds the studio
    /// voice may take for a text before the Apple voice takes over; nil means no limit.
    init(
        apple: MeaningSpeaking,
        studio: StudioVoiceSpeechEngine,
        wantsStudio: @escaping @MainActor () -> Bool,
        isWarm: @escaping @MainActor () -> Bool,
        warmUp: @escaping @MainActor () -> Void,
        stallLimit: @escaping @MainActor (String) -> TimeInterval? = { ListenMeaningText.studioStallLimit(for: $0) }
    ) {
        self.apple = apple
        self.studio = studio
        self.wantsStudio = wantsStudio
        self.isWarm = isWarm
        self.warmUp = warmUp
        self.stallLimit = stallLimit
        studio.onFinish = { [weak self] in
            self?.studioFinished()
        }
        studio.onFailure = { [weak self] in
            self?.studioFailed()
        }
    }

    func speak(_ text: String, completion: @escaping @MainActor () -> Void) {
        stop()
        let token = generation
        self.completion = completion
        guard ListenMeaningText.isSpeakable(text) else {
            Task { @MainActor [weak self] in
                self?.finish(token)
            }
            return
        }
        guard wantsStudio() else {
            speakWithApple(text, token)
            return
        }
        guard isWarm() else {
            // Loading the model takes a few seconds: this meaning is read by the Apple voice
            // and the studio voice reads from the next one that finds it loaded.
            warmUpCount += 1
            warmUp()
            speakWithApple(text, token)
            return
        }
        let segment = NarrationSegment(id: Self.segmentID, text: text, kind: .paragraph)
        guard studio.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal) else {
            speakWithApple(text, token)
            return
        }
        studioText = text
        startWatch(token, text)
    }

    func stop() {
        generation += 1
        completion = nil
        studioText = nil
        cancelWatch()
        studio.stop()
        apple.stop()
    }

    private func speakWithApple(_ text: String, _ token: Int) {
        apple.speak(text) { [weak self] in
            self?.finish(token)
        }
    }

    /// The one place the completion is called.
    private func finish(_ token: Int) {
        guard token == generation, let completion else { return }
        generation += 1
        self.completion = nil
        studioText = nil
        cancelWatch()
        completion()
    }

    private func studioFinished() {
        guard studioText != nil else { return }
        finish(generation)
    }

    /// The studio voice could not read (or finish) the text: the Apple voice reads it.
    private func studioFailed() {
        guard let text = studioText else { return }
        studioText = nil
        cancelWatch()
        fallbackCount += 1
        speakWithApple(text, generation)
    }

    private func startWatch(_ token: Int, _ text: String) {
        guard let limit = stallLimit(text), limit > 0 else { return }
        let nanoseconds = UInt64(limit * 1_000_000_000)
        watch = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled, let self, self.generation == token, self.studioText != nil else { return }
            self.studio.stop()
            self.studioFailed()
        }
    }

    private func cancelWatch() {
        watch?.cancel()
        watch = nil
    }
}

#if DEBUG
/// Debug builds only. Silent: records what it was asked to read. Tests end a reading with `finish()`.
/// With `finishesAfter` (used under `-FSFakeListen`) a reading ends by itself after that many
/// seconds, so screenshots can show the meaning line without any sound.
@MainActor
final class SimulatedMeaningSpeaker: MeaningSpeaking {
    private(set) var spoken: [String] = []
    private(set) var stopCount = 0
    private(set) var isSpeaking = false

    private let finishesAfter: Double?
    private var completion: (@MainActor () -> Void)?
    private var generation = 0

    init(finishesAfter: Double? = nil) {
        self.finishesAfter = finishesAfter
    }

    func speak(_ text: String, completion: @escaping @MainActor () -> Void) {
        generation += 1
        spoken.append(text)
        isSpeaking = true
        self.completion = completion
        guard let finishesAfter else { return }
        let token = generation
        let nanoseconds = UInt64(max(0, finishesAfter) * 1_000_000_000)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard let self, self.generation == token else { return }
            self.finish()
        }
    }

    func stop() {
        generation += 1
        stopCount += 1
        isSpeaking = false
        completion = nil
    }

    /// Ends the current reading as if the voice had finished.
    func finish() {
        guard isSpeaking, let completion else { return }
        isSpeaking = false
        self.completion = nil
        completion()
    }
}
#endif
