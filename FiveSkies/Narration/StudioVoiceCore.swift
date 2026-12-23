import CryptoKit
import Foundation

/// The Five Skies voice (called the studio voice in code): a free neural English voice that runs
/// on the iPhone. It is the one voice of the app. It is an optional download, so until it is
/// there, and whenever it cannot run, the iPhone's own voice reads instead (never as a choice).
/// Model: Supertonic 3 by Supertone (weights under the BigScience OpenRAIL-M licence), in the
/// Core ML build published by FluidInference, run through the FluidAudio package (Apache-2.0).
/// No phonemizer and no GPL part: the model reads Unicode characters directly.
/// Research and sources: STUDIO_VOICE_NOTES.md (kept outside the repo).
///
/// This file is the pure part (no network, no audio, no UI), so it is covered by unit tests.
enum StudioVoice {
    /// The only value kept under `NarrationVoice.savedKey`.
    /// It is never an Apple voice identifier, so the Apple voice code uses its best voice.
    static let voiceIdentifier = "fiveskies.studio.supertonic3.m5"

    /// The model's output rate (`tts.json`, `ae.sample_rate`, in the pinned files).
    static let sampleRate = 44_100
    /// The language tag the model is given. English only: the app never gives it anything else.
    static let language = "en"

    /// A short breath after a paragraph and a longer one after a heading, as with the Apple voice.
    static let paragraphPause: Double = 0.25
    static let headingPause: Double = 0.5

    /// After this many failures in one run of the app the studio voice steps aside for good
    /// (until the next launch) and the Apple voice reads instead.
    static let failureLimit = 2

    /// How long one sentence may take to make before the Apple voice reads instead. Longer while
    /// the model is still loading. Below the time iOS leaves a silent app in the background.
    static func makeLimit(isWarm: Bool) -> TimeInterval {
        isWarm ? 12 : 25
    }

    // MARK: Copy (plain words, no em dashes)

    static let name = "Five Skies voice"
    static let detail = "A natural computer voice that runs on this iPhone. Nothing is sent anywhere."
    static let notDownloaded = "Not downloaded"
    static let ready = "Ready"
    static let failedState = "Download did not finish"
    static let untilReady = "Until it is downloaded, your iPhone's voice reads."
    static let unavailable = "The Five Skies voice is not available in this build. Your iPhone's voice reads instead."
    static let iPhoneVoice = "iPhone voice"
    static let downloadLabel = "Download"
    static let retryLabel = "Try again"
    static let cancelLabel = "Cancel"
    static let deleteLabel = "Delete"
    static let sampleLabel = "Play sample"
    static let stopSampleLabel = "Stop sample"
    static let cellularTitle = "You are not on Wi-Fi"
    static let cellularConfirm = "Download with mobile data"
    static let deleteTitle = "Delete the Five Skies voice?"
    static let deleteMessage = "This frees the space on your iPhone. Your iPhone's voice reads until you download it again."
    static let licenceNote = "Voice model: Supertonic 3 by Supertone, under the OpenRAIL-M licence. It is a computer voice. It must not be used to harm, deceive or impersonate anyone."
    static let licenceLinkLabel = "Read the licence"
    static let failedDownload = "The download did not finish. Check your connection and try again."
    static let failedChecksum = "A downloaded file did not match. Try again."
    static let failedStorage = "The voice could not be saved. Check the free space on your iPhone."

    /// "About 200 MB. Free." for the Voice screen.
    static func sizeLabel(megabytes: Int) -> String {
        "About \(megabytes) MB. Free."
    }

    static func cellularMessage(megabytes: Int) -> String {
        "The Five Skies voice is about \(megabytes) MB. Download it with mobile data?"
    }

    /// The voice's state in a few words: "Not downloaded", "Downloading 42%", "Ready".
    static func stateLabel(_ state: StudioVoiceState) -> String {
        switch state {
        case .notInstalled: return notDownloaded
        case .downloading(let progress): return progressLabel(progress)
        case .ready: return ready
        case .failed: return failedState
        }
    }

    /// The line in the Quran player's options: "Voice: Five Skies voice", then its state.
    /// On a build without the voice engine it names the iPhone voice.
    static func playerRow(isBuiltIn: Bool, state: StudioVoiceState) -> String {
        guard isBuiltIn else { return "Voice: \(iPhoneVoice)" }
        return "Voice: \(name) \u{00B7} \(stateLabel(state))"
    }

    static func progressLabel(_ progress: Double) -> String {
        "Downloading \(percent(progress))%"
    }

    /// 0 to 100, never 100 before the download is really done.
    static func percent(_ progress: Double) -> Int {
        guard progress.isFinite else { return 0 }
        return min(99, max(0, Int((progress * 100).rounded(.down))))
    }

    /// The model's speed setting for the listener's speed. 1.0 is the model's natural pace.
    static func synthesisSpeed(for speed: NarrationSpeed) -> Float {
        speed.multiplier
    }

    static func pause(after kind: NarrationSegment.Kind) -> Double {
        switch kind {
        case .heading: return headingPause
        case .paragraph: return paragraphPause
        }
    }

    /// The one rule for "read with the Five Skies voice": its files are downloaded. `saved` is
    /// what `NarrationVoice.savedIdentifier` returns, which is always this voice now.
    /// Used by `NarrationPlayer` and by the Quran meaning reader.
    static func isChosenAndReady(saved: String?, isReady: Bool) -> Bool {
        NarrationVoice.isStudio(saved) && isReady
    }
}

// MARK: - State machine

/// Where the optional download stands.
enum StudioVoiceState: Equatable, Sendable {
    case notInstalled
    /// 0 to 1.
    case downloading(progress: Double)
    case ready
    case failed(message: String)

    var isReady: Bool { self == .ready }

    var isDownloading: Bool {
        if case .downloading = self { return true }
        return false
    }
}

enum StudioVoiceEvent: Equatable, Sendable {
    /// The listener tapped Download or Try again.
    case start
    case progress(Double)
    /// Every file is on disk and matched its size and SHA-256.
    case verified
    case failed(String)
    /// The listener tapped Cancel.
    case cancelled
    /// The files were removed.
    case deleted
}

/// The only place the state changes. Pure.
enum StudioVoiceMachine {
    static func next(_ state: StudioVoiceState, _ event: StudioVoiceEvent) -> StudioVoiceState {
        switch event {
        case .start:
            switch state {
            case .notInstalled, .failed: return .downloading(progress: 0)
            case .downloading, .ready: return state
            }
        case .progress(let value):
            guard case .downloading(let current) = state else { return state }
            let clamped = value.isFinite ? min(1, max(0, value)) : 0
            // Progress never goes backwards on screen.
            return .downloading(progress: max(current, clamped))
        case .verified:
            guard case .downloading = state else { return state }
            return .ready
        case .failed(let message):
            guard case .downloading = state else { return state }
            return .failed(message: message)
        case .cancelled:
            guard case .downloading = state else { return state }
            return .notInstalled
        case .deleted:
            return .notInstalled
        }
    }
}

// MARK: - Pinned files

/// One file of the model, with the size and SHA-256 it must have.
struct StudioVoiceFile: Equatable, Sendable {
    /// Path inside the model folder, with forward slashes.
    let path: String
    let size: Int64
    /// Lowercase hex.
    let sha256: String
}

/// The exact files the app downloads: one revision of one repository, never "latest".
/// Sizes come from the Hugging Face tree at that revision. The SHA-256 of the small files was
/// computed from a download; for the four `weights/weight.bin` files it is the Git LFS object id.
enum StudioVoiceManifest {
    static let repository = "FluidInference/supertonic-3-coreml"
    static let revision = "2b5b939dfa1bca362c5212dcafeb8aadde90b1bc"
    static let baseURL = "https://huggingface.co/\(repository)/resolve/\(revision)/"
    static let licenceURL = "https://huggingface.co/\(repository)/blob/\(revision)/LICENSE"
    /// The folder name FluidAudio looks for inside the directory it is given.
    static let folderName = "supertonic-3"
    static let voiceStylePath = "voice_styles/M5.json"

    static let files: [StudioVoiceFile] = [
        StudioVoiceFile(path: "TextEncoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "b39c208b46f180dcbf4cfcd3b4437eeb93371fb77d6d636b99ca3ddff5327253"),
        StudioVoiceFile(path: "TextEncoder.mlmodelc/coremldata.bin", size: 431, sha256: "4349aa84bb4a4731e3be09eb235e1816a3d0c88500b151479e08fe15662a446c"),
        StudioVoiceFile(path: "TextEncoder.mlmodelc/model.mil", size: 150_952, sha256: "6ef23a27a343f540bee78f5b2e85bbd83443c960c151d0e3bd57ffe5c6082ed1"),
        StudioVoiceFile(path: "TextEncoder.mlmodelc/weights/weight.bin", size: 18_022_016, sha256: "7c7afa5d02426a8a363c9cef0e27ce64a5c57a67d1a59f60aac0ac58ffb9877f"),
        StudioVoiceFile(path: "DurationPredictor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "b836b72b388c2bc009a13bcc495cd08278a1742b1a866cdaf7faab7d80786bcb"),
        StudioVoiceFile(path: "DurationPredictor.mlmodelc/coremldata.bin", size: 425, sha256: "3ee71b864377bd54479f6b07d141ed37c9fc49718aba6dba21c56cc5cb975be0"),
        StudioVoiceFile(path: "DurationPredictor.mlmodelc/model.mil", size: 97_795, sha256: "e87f25d43a28b967628e6c0089535390687203e54520e7e3223c771b26fbc0bd"),
        StudioVoiceFile(path: "DurationPredictor.mlmodelc/weights/weight.bin", size: 1_797_952, sha256: "7f709c544087966d6b2538ac50b7a4014d6e1049e21d713cf3bc71c4c5b9307c"),
        StudioVoiceFile(path: "VectorEstimator.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "1f43626d16b133a8b302f4f7a0e6d0f789422b22df135b7af11df25c385bebe0"),
        StudioVoiceFile(path: "VectorEstimator.mlmodelc/coremldata.bin", size: 633, sha256: "e4ae2bd30a9130ac2d09996ad4f63ea2c5703f735d11d9cf7e494d14397fd495"),
        StudioVoiceFile(path: "VectorEstimator.mlmodelc/model.mil", size: 344_646, sha256: "56c549b708a496f94e2b7c3ff7671414fb4d8a676df0b026ebab71c334a76ccf"),
        StudioVoiceFile(path: "VectorEstimator.mlmodelc/weights/weight.bin", size: 127_648_384, sha256: "101cebe7759b5f5e8f188ed3c2bf5f624bbf048aa657fe5bed9c3110c5ce0c26"),
        StudioVoiceFile(path: "Vocoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "4fe1b825137629a96dc58a1339bc4ece32041b755f99d638f21a153f2e7faed6"),
        StudioVoiceFile(path: "Vocoder.mlmodelc/coremldata.bin", size: 388, sha256: "dbf54fc98879ee1c9a213452e16d09367f3c34ad489b175bcae7ef5f74f8d121"),
        StudioVoiceFile(path: "Vocoder.mlmodelc/model.mil", size: 75_626, sha256: "5f57d6b16a4ee7237e046a423c265aa2c487857eb0003bba1c89fa66e577353f"),
        StudioVoiceFile(path: "Vocoder.mlmodelc/weights/weight.bin", size: 50_672_512, sha256: "b45e4c17a45cc4de30dcedae9f662548aa35f8f9763632c342b8bbef3089fcee"),
        StudioVoiceFile(path: "tts.json", size: 8_253, sha256: "42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09"),
        StudioVoiceFile(path: "unicode_indexer.json", size: 277_676, sha256: "9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f"),
        StudioVoiceFile(path: "voice_styles/M5.json", size: 291_469, sha256: "dd22b92740314321f8ae11c5e87f8dd60d060f15dd3a632b5adf77f471f77af2"),
    ]

    static func totalBytes(_ files: [StudioVoiceFile] = StudioVoiceManifest.files) -> Int64 {
        files.reduce(0) { $0 + $1.size }
    }

    /// The download size for the button, rounded to the nearest 10 MB (at least 1).
    static func megabytes(_ files: [StudioVoiceFile] = StudioVoiceManifest.files) -> Int {
        let exact = Double(totalBytes(files)) / 1_000_000
        if exact < 10 { return max(1, Int(exact.rounded())) }
        return Int((exact / 10).rounded()) * 10
    }

    static func url(for file: StudioVoiceFile) -> URL? {
        URL(string: baseURL + file.path)
    }

    /// True when every file is there with exactly its pinned size. `sizeOf` returns nil for a
    /// missing file. Cheap, so it can run at launch; the SHA-256 is checked once, at download.
    static func isInstalled(_ files: [StudioVoiceFile] = StudioVoiceManifest.files, sizeOf: (String) -> Int64?) -> Bool {
        guard !files.isEmpty else { return false }
        return files.allSatisfy { sizeOf($0.path) == $0.size }
    }

    /// 0 to 1 for a number of bytes fetched so far.
    static func progress(completedBytes: Int64, totalBytes: Int64) -> Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(completedBytes) / Double(totalBytes)))
    }
}

// MARK: - Checksum

enum StudioVoiceChecksum {
    static func sha256Hex(of data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    /// Reads the file in pieces, so a 120 MB file never sits in memory.
    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var reachedEnd = false
        while !reachedEnd {
            try autoreleasepool {
                let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
                if chunk.isEmpty {
                    reachedEnd = true
                } else {
                    hasher.update(data: chunk)
                }
            }
        }
        return hex(hasher.finalize())
    }

    static func fileSize(at url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber
        else { return nil }
        return size.int64Value
    }

    /// True only when the file exists, has exactly `size` bytes and hashes to `sha256`.
    static func matches(fileAt url: URL, size: Int64, sha256: String) -> Bool {
        guard fileSize(at: url) == size else { return false }
        guard let actual = try? sha256Hex(ofFileAt: url) else { return false }
        return actual == sha256.lowercased()
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Segment queue

/// Cuts one narration segment into sentence sized pieces, so the first sound comes after one
/// sentence is made instead of a whole paragraph. Pure. Nothing is reworded.
enum StudioVoiceQueue {
    static let maxPieceLength = 220
    /// A piece shorter than this is read together with the one after it.
    static let minPieceLength = 25

    private static let abbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "st", "vs", "etc", "no", "vol", "ch", "pp", "e.g", "i.e", "c", "d", "b", "r",
    ]
    private static let closers: Set<Character> = ["\"", "'", ")", "]", "\u{201D}", "\u{2019}"]

    static func pieces(_ text: String, maxLength: Int = maxPieceLength, minLength: Int = minPieceLength) -> [String] {
        let limit = max(20, maxLength)
        var cut: [String] = []
        for sentence in sentences(text) {
            cut.append(contentsOf: split(sentence, maxLength: limit))
        }
        let spoken = cut.filter(hasSound)
        return merged(spoken, maxLength: limit, minLength: minLength)
    }

    /// Sentences in order, each trimmed. A full stop after a short abbreviation or a single
    /// letter, or before a lowercase word, does not end a sentence.
    static func sentences(_ text: String) -> [String] {
        let characters = Array(text)
        var result: [String] = []
        var current = ""
        var index = 0

        func flush() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result.append(trimmed) }
            current = ""
        }

        while index < characters.count {
            let character = characters[index]
            if character == "\n" {
                flush()
                index += 1
                continue
            }
            current.append(character)
            guard character == "." || character == "!" || character == "?" else {
                index += 1
                continue
            }
            // Take the marks that belong to the same ending: "?!", "...", a closing quote.
            var next = index + 1
            while next < characters.count,
                  characters[next] == "." || characters[next] == "!" || characters[next] == "?"
                    || closers.contains(characters[next]) {
                current.append(characters[next])
                next += 1
            }
            let atEnd = next >= characters.count
            let followedBySpace = !atEnd && characters[next].isWhitespace
            if atEnd {
                flush()
            } else if followedBySpace {
                var peek = next
                while peek < characters.count, characters[peek].isWhitespace { peek += 1 }
                let startsLower = peek < characters.count && characters[peek].isLowercase
                let afterAbbreviation = character == "." && endsWithAbbreviation(current)
                if !startsLower && !afterAbbreviation {
                    flush()
                }
            }
            index = next
        }
        flush()
        return result
    }

    /// A sentence longer than `maxLength` is cut at a comma, semicolon or colon, else at a space.
    static func split(_ sentence: String, maxLength: Int) -> [String] {
        var rest = Array(sentence.trimmingCharacters(in: .whitespacesAndNewlines))
        var result: [String] = []
        let limit = max(1, maxLength)
        while rest.count > limit {
            var cutAt: Int?
            var spaceAt: Int?
            var index = limit - 1
            while index > 0 {
                let character = rest[index]
                if character == " " {
                    if spaceAt == nil { spaceAt = index }
                    let before = rest[index - 1]
                    if before == "," || before == ";" || before == ":" {
                        cutAt = index
                        break
                    }
                }
                index -= 1
            }
            // A cut very near the start would leave a tiny piece: prefer the last space then.
            if let found = cutAt, found < limit / 3 { cutAt = nil }
            let position = cutAt ?? spaceAt ?? limit
            let head = String(rest[0..<position]).trimmingCharacters(in: .whitespaces)
            if !head.isEmpty { result.append(head) }
            rest = Array(String(rest[position...]).trimmingCharacters(in: .whitespaces))
        }
        let tail = String(rest)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func merged(_ pieces: [String], maxLength: Int, minLength: Int) -> [String] {
        var result: [String] = []
        var carry: String?
        for piece in pieces {
            if let held = carry {
                if held.count + 1 + piece.count <= maxLength {
                    carry = nil
                    let joined = held + " " + piece
                    if joined.count < minLength {
                        carry = joined
                    } else {
                        result.append(joined)
                    }
                    continue
                }
                result.append(held)
                carry = nil
            }
            if piece.count < minLength {
                carry = piece
            } else {
                result.append(piece)
            }
        }
        if let held = carry {
            if let last = result.last, last.count + 1 + held.count <= maxLength {
                result[result.count - 1] = last + " " + held
            } else {
                result.append(held)
            }
        }
        return result
    }

    private static func hasSound(_ piece: String) -> Bool {
        piece.contains { $0.isLetter || $0.isNumber }
    }

    /// `text` ends with a full stop. True when the word before it is a known abbreviation or a
    /// single letter (an initial).
    private static func endsWithAbbreviation(_ text: String) -> Bool {
        var characters = Array(text)
        while let last = characters.last, last == "." || closers.contains(last) {
            characters.removeLast()
        }
        var word: [Character] = []
        while let last = characters.last, !last.isWhitespace, last != "(" {
            word.insert(last, at: 0)
            characters.removeLast()
        }
        let token = String(word).lowercased()
        guard !token.isEmpty else { return false }
        if token.count == 1, let only = token.first, only.isLetter { return true }
        if abbreviations.contains(token) { return true }
        // Dotted initials such as "U.S": every part is one or two letters.
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 1 && parts.allSatisfy { !$0.isEmpty && $0.count <= 2 && $0.allSatisfy(\.isLetter) }
    }
}

/// Which piece plays and which pieces have their sound ready. Pure.
/// The engine makes the piece being waited for first, then up to `lookahead - 1` pieces after it,
/// one at a time, while the current piece plays.
struct StudioVoicePlan: Equatable, Sendable {
    static let defaultLookahead = 2

    let count: Int
    let lookahead: Int
    /// The piece that is playing, or that will play as soon as its sound is ready.
    private(set) var playing = 0
    private(set) var prepared: Set<Int> = []

    init(count: Int, lookahead: Int = StudioVoicePlan.defaultLookahead) {
        self.count = max(0, count)
        self.lookahead = max(1, lookahead)
    }

    var isFinished: Bool { playing >= count }

    /// True when the piece to play has its sound.
    var canPlay: Bool { !isFinished && prepared.contains(playing) }

    /// The next piece to make, or nil when the window is full or everything is made.
    func nextToPrepare() -> Int? {
        guard !isFinished else { return nil }
        let end = min(count, playing + lookahead)
        var index = playing
        while index < end {
            if !prepared.contains(index) { return index }
            index += 1
        }
        return nil
    }

    mutating func markPrepared(_ index: Int) {
        guard index >= playing, index < count else { return }
        prepared.insert(index)
    }

    /// The playing piece ended: move on and forget its sound.
    mutating func advance() {
        guard !isFinished else { return }
        prepared.remove(playing)
        playing += 1
    }
}

// MARK: - Sound

/// Wraps the model's samples as a 16 bit mono WAV file in memory, for AVAudioPlayer. Pure.
enum StudioVoiceWAV {
    static let headerSize = 44

    static func data(samples: [Float], sampleRate: Int, trailingSilence: Double = 0) -> Data {
        let rate = max(1, sampleRate)
        let silentFrames = max(0, Int((trailingSilence * Double(rate)).rounded()))
        var frames = [Int16]()
        frames.reserveCapacity(samples.count + silentFrames)
        for sample in samples {
            let safe = sample.isFinite ? min(1, max(-1, sample)) : 0
            frames.append(Int16((safe * 32_767).rounded()))
        }
        if silentFrames > 0 {
            frames.append(contentsOf: [Int16](repeating: 0, count: silentFrames))
        }

        let byteCount = frames.count * 2
        var data = Data()
        data.reserveCapacity(headerSize + byteCount)
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount), to: &data)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data) // PCM
        append(UInt16(1), to: &data) // mono
        append(UInt32(rate), to: &data)
        append(UInt32(rate * 2), to: &data) // bytes per second
        append(UInt16(2), to: &data) // bytes per frame
        append(UInt16(16), to: &data) // bits per sample
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount), to: &data)
        // WAV samples are little endian. `littleEndian` changes nothing on an iPhone.
        let ordered = frames.map { $0.littleEndian }
        ordered.withUnsafeBufferPointer { pointer in
            data.append(Data(buffer: pointer))
        }
        return data
    }

    private static func append(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    private static func append(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }
}
