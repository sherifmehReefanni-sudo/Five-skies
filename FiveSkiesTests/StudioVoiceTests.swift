import UIKit
import XCTest
@testable import FiveSkies

// The optional studio voice (FiveSkies/Narration/StudioVoice*.swift): the pure parts, the installer
// and the store with a fake fetcher, and the engine switch with fake engines.
// Nothing here touches the network, loads a model or plays a sound.
// Every text is a placeholder. Arabic script is only ever built from a code point at run time.

private func studioTempFolder(_ name: String) -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("StudioVoiceTests-\(name)-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func studioBytes(_ count: Int, seed: UInt8) -> Data {
    var bytes = [UInt8](repeating: 0, count: count)
    for index in 0..<count {
        bytes[index] = UInt8(truncatingIfNeeded: index &* 31 &+ Int(seed))
    }
    return Data(bytes)
}

private let studioTestBase = "https://example.invalid/pinned/"

/// Serves made-up files from memory and records what it was asked for.
private final class FakeStudioFetcher: StudioVoiceFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var payloads: [String: Data] = [:]
    private var failing: Set<String> = []
    private var requestedURLs: [String] = []
    private var cellular: [Bool] = []

    func serve(_ path: String, _ data: Data) {
        lock.lock()
        payloads[studioTestBase + path] = data
        lock.unlock()
    }

    func setFailing(_ path: String, _ fails: Bool) {
        lock.lock()
        if fails {
            failing.insert(studioTestBase + path)
        } else {
            failing.remove(studioTestBase + path)
        }
        lock.unlock()
    }

    var requested: [String] {
        lock.lock()
        defer { lock.unlock() }
        return requestedURLs
    }

    var cellularFlags: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return cellular
    }

    func fetch(_ url: URL, allowsCellular: Bool, onBytes: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let key = url.absoluteString
        lock.lock()
        requestedURLs.append(key)
        cellular.append(allowsCellular)
        let fails = failing.contains(key)
        let data = payloads[key]
        lock.unlock()
        if fails { throw URLError(.notConnectedToInternet) }
        guard let data else { throw URLError(.fileDoesNotExist) }
        onBytes(Int64(data.count / 2))
        onBytes(Int64(data.count))
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("studiovoice-test-" + UUID().uuidString)
        try data.write(to: file)
        return file
    }
}

private final class StudioProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Double] = []

    func add(_ value: Double) {
        lock.lock()
        stored.append(value)
        lock.unlock()
    }

    var values: [Double] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}

private struct StudioFixture {
    let files: [StudioVoiceFile]
    let contents: [String: Data]

    static func make() -> StudioFixture {
        let contents: [String: Data] = [
            "Model.mlmodelc/weights/weight.bin": studioBytes(5_000, seed: 1),
            "Model.mlmodelc/model.mil": studioBytes(700, seed: 2),
            "voice.json": studioBytes(300, seed: 3),
        ]
        let order = ["Model.mlmodelc/weights/weight.bin", "Model.mlmodelc/model.mil", "voice.json"]
        let files = order.map { path -> StudioVoiceFile in
            let data = contents[path] ?? Data()
            return StudioVoiceFile(path: path, size: Int64(data.count), sha256: StudioVoiceChecksum.sha256Hex(of: data))
        }
        return StudioFixture(files: files, contents: contents)
    }

    func fetcher() -> FakeStudioFetcher {
        let fetcher = FakeStudioFetcher()
        for (path, data) in contents {
            fetcher.serve(path, data)
        }
        return fetcher
    }
}

// MARK: - State machine

final class StudioVoiceMachineTests: XCTestCase {
    func testStartBeginsADownloadOnlyWhenThereIsNothingOrAFailure() {
        XCTAssertEqual(StudioVoiceMachine.next(.notInstalled, .start), .downloading(progress: 0))
        XCTAssertEqual(StudioVoiceMachine.next(.failed(message: "x"), .start), .downloading(progress: 0))
        XCTAssertEqual(StudioVoiceMachine.next(.ready, .start), .ready)
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.4), .start), .downloading(progress: 0.4))
    }

    func testProgressIsClampedAndNeverGoesBack() {
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.2), .progress(0.5)), .downloading(progress: 0.5))
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.5), .progress(0.3)), .downloading(progress: 0.5))
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.5), .progress(7)), .downloading(progress: 1))
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.5), .progress(-1)), .downloading(progress: 0.5))
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.5), .progress(.nan)), .downloading(progress: 0.5))
    }

    func testProgressOutsideADownloadChangesNothing() {
        XCTAssertEqual(StudioVoiceMachine.next(.notInstalled, .progress(0.5)), .notInstalled)
        XCTAssertEqual(StudioVoiceMachine.next(.ready, .progress(0.5)), .ready)
        XCTAssertEqual(StudioVoiceMachine.next(.failed(message: "x"), .progress(0.5)), .failed(message: "x"))
    }

    func testOnlyADownloadCanEndAsReadyFailedOrCancelled() {
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 1), .verified), .ready)
        XCTAssertEqual(StudioVoiceMachine.next(.notInstalled, .verified), .notInstalled)
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.1), .failed("why")), .failed(message: "why"))
        XCTAssertEqual(StudioVoiceMachine.next(.ready, .failed("why")), .ready)
        XCTAssertEqual(StudioVoiceMachine.next(.downloading(progress: 0.1), .cancelled), .notInstalled)
        XCTAssertEqual(StudioVoiceMachine.next(.ready, .cancelled), .ready)
    }

    func testDeleteAlwaysEndsAsNotInstalled() {
        let states: [StudioVoiceState] = [.notInstalled, .downloading(progress: 0.3), .ready, .failed(message: "x")]
        for state in states {
            XCTAssertEqual(StudioVoiceMachine.next(state, .deleted), .notInstalled)
        }
    }

    func testStateFlags() {
        XCTAssertTrue(StudioVoiceState.ready.isReady)
        XCTAssertFalse(StudioVoiceState.notInstalled.isReady)
        XCTAssertTrue(StudioVoiceState.downloading(progress: 0).isDownloading)
        XCTAssertFalse(StudioVoiceState.failed(message: "x").isDownloading)
    }
}

// MARK: - Pinned files and checksum

final class StudioVoiceManifestTests: XCTestCase {
    func testThePinnedListIsWhatWasResearched() {
        XCTAssertEqual(StudioVoiceManifest.files.count, 19)
        XCTAssertEqual(StudioVoiceManifest.totalBytes(), 199_390_130)
        XCTAssertEqual(StudioVoiceManifest.megabytes(), 200)
        XCTAssertEqual(StudioVoiceManifest.revision.count, 40)
        XCTAssertTrue(StudioVoiceManifest.baseURL.hasPrefix("https://huggingface.co/"))
        XCTAssertTrue(StudioVoiceManifest.baseURL.hasSuffix("/resolve/\(StudioVoiceManifest.revision)/"))
        XCTAssertTrue(StudioVoiceManifest.licenceURL.contains(StudioVoiceManifest.revision))
    }

    func testEveryFileHasASafePathASizeAndALowercaseSha256() {
        let hex = Set("0123456789abcdef")
        var seen = Set<String>()
        for file in StudioVoiceManifest.files {
            XCTAssertTrue(seen.insert(file.path).inserted, "duplicate \(file.path)")
            XCTAssertFalse(file.path.hasPrefix("/"))
            XCTAssertFalse(file.path.contains(".."))
            XCTAssertFalse(file.path.contains(" "))
            XCTAssertGreaterThan(file.size, 0)
            XCTAssertEqual(file.sha256.count, 64, file.path)
            XCTAssertTrue(file.sha256.allSatisfy { hex.contains($0) }, file.path)
            XCTAssertEqual(
                StudioVoiceManifest.url(for: file)?.absoluteString,
                StudioVoiceManifest.baseURL + file.path
            )
        }
    }

    func testTheListHasEverythingTheEngineLooksFor() {
        let paths = StudioVoiceManifest.files.map(\.path)
        for bundle in ["TextEncoder.mlmodelc", "DurationPredictor.mlmodelc", "VectorEstimator.mlmodelc", "Vocoder.mlmodelc"] {
            XCTAssertTrue(paths.contains("\(bundle)/model.mil"), bundle)
            XCTAssertTrue(paths.contains("\(bundle)/coremldata.bin"), bundle)
            XCTAssertTrue(paths.contains("\(bundle)/weights/weight.bin"), bundle)
        }
        XCTAssertTrue(paths.contains("tts.json"))
        XCTAssertTrue(paths.contains("unicode_indexer.json"))
        XCTAssertTrue(paths.contains(StudioVoiceManifest.voiceStylePath))
        XCTAssertEqual(StudioVoiceManifest.folderName, "supertonic-3")
    }

    func testMegabytesRoundsForTheButton() {
        func one(_ size: Int64) -> [StudioVoiceFile] {
            [StudioVoiceFile(path: "a", size: size, sha256: "")]
        }
        XCTAssertEqual(StudioVoiceManifest.megabytes(one(500)), 1)
        XCTAssertEqual(StudioVoiceManifest.megabytes(one(4_400_000)), 4)
        XCTAssertEqual(StudioVoiceManifest.megabytes(one(14_400_000)), 10)
        XCTAssertEqual(StudioVoiceManifest.megabytes(one(136_000_000)), 140)
    }

    func testInstalledMeansEveryFileAtItsExactSize() {
        let files = [
            StudioVoiceFile(path: "a", size: 10, sha256: ""),
            StudioVoiceFile(path: "b/c", size: 20, sha256: ""),
        ]
        let complete: [String: Int64] = ["a": 10, "b/c": 20]
        let missing: [String: Int64] = ["a": 10]
        let wrongSize: [String: Int64] = ["a": 10, "b/c": 19]
        XCTAssertTrue(StudioVoiceManifest.isInstalled(files, sizeOf: { complete[$0] }))
        XCTAssertFalse(StudioVoiceManifest.isInstalled(files, sizeOf: { missing[$0] }))
        XCTAssertFalse(StudioVoiceManifest.isInstalled(files, sizeOf: { wrongSize[$0] }))
        XCTAssertFalse(StudioVoiceManifest.isInstalled([], sizeOf: { _ in Int64(1) }))
    }

    func testProgressFraction() {
        XCTAssertEqual(StudioVoiceManifest.progress(completedBytes: 50, totalBytes: 200), 0.25, accuracy: 0.0001)
        XCTAssertEqual(StudioVoiceManifest.progress(completedBytes: 500, totalBytes: 200), 1)
        XCTAssertEqual(StudioVoiceManifest.progress(completedBytes: -5, totalBytes: 200), 0)
        XCTAssertEqual(StudioVoiceManifest.progress(completedBytes: 5, totalBytes: 0), 0)
    }
}

final class StudioVoiceChecksumTests: XCTestCase {
    func testKnownSha256Values() {
        XCTAssertEqual(
            StudioVoiceChecksum.sha256Hex(of: Data("abc".utf8)),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertEqual(
            StudioVoiceChecksum.sha256Hex(of: Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
    }

    func testAFileIsHashedInPiecesToTheSameValue() throws {
        let folder = studioTempFolder("hash")
        defer { try? FileManager.default.removeItem(at: folder) }
        // Larger than the one megabyte read size, and not a multiple of it.
        let data = studioBytes(2_500_123, seed: 9)
        let url = folder.appendingPathComponent("big.bin")
        try data.write(to: url)
        XCTAssertEqual(try StudioVoiceChecksum.sha256Hex(ofFileAt: url), StudioVoiceChecksum.sha256Hex(of: data))
        XCTAssertEqual(StudioVoiceChecksum.fileSize(at: url), 2_500_123)
    }

    func testMatchesNeedsTheSizeAndTheHash() throws {
        let folder = studioTempFolder("match")
        defer { try? FileManager.default.removeItem(at: folder) }
        let data = Data("abc".utf8)
        let url = folder.appendingPathComponent("abc.txt")
        try data.write(to: url)
        let good = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        XCTAssertTrue(StudioVoiceChecksum.matches(fileAt: url, size: 3, sha256: good))
        XCTAssertTrue(StudioVoiceChecksum.matches(fileAt: url, size: 3, sha256: good.uppercased()))
        XCTAssertFalse(StudioVoiceChecksum.matches(fileAt: url, size: 4, sha256: good))
        XCTAssertFalse(StudioVoiceChecksum.matches(fileAt: url, size: 3, sha256: String(repeating: "0", count: 64)))
        XCTAssertFalse(StudioVoiceChecksum.matches(
            fileAt: folder.appendingPathComponent("missing"),
            size: 3,
            sha256: good
        ))
        XCTAssertNil(StudioVoiceChecksum.fileSize(at: folder.appendingPathComponent("missing")))
    }
}

// MARK: - Segment queue

final class StudioVoiceQueueTests: XCTestCase {
    func testOneSentencePerPiece() {
        let text = "This is the first placeholder sentence. Here is the second placeholder sentence! And is this the third one?"
        XCTAssertEqual(StudioVoiceQueue.pieces(text), [
            "This is the first placeholder sentence.",
            "Here is the second placeholder sentence!",
            "And is this the third one?",
        ])
    }

    func testShortSentencesAreReadTogether() {
        XCTAssertEqual(
            StudioVoiceQueue.pieces("Short one. Another short. This placeholder sentence is long enough to stand alone."),
            ["Short one. Another short.", "This placeholder sentence is long enough to stand alone."]
        )
        XCTAssertEqual(StudioVoiceQueue.pieces("One. Two. Three."), ["One. Two. Three."])
    }

    func testAbbreviationsInitialsAndDecimalsDoNotEndASentence() {
        XCTAssertEqual(
            StudioVoiceQueue.pieces("Dr. Sample met Mr. Example at 3.5 km. They walked on.", minLength: 5),
            ["Dr. Sample met Mr. Example at 3.5 km.", "They walked on."]
        )
        XCTAssertEqual(
            StudioVoiceQueue.pieces("The U.S. Example office opened. It was a placeholder day.", minLength: 5),
            ["The U.S. Example office opened.", "It was a placeholder day."]
        )
    }

    func testClosingQuotesAndRepeatedMarksStayWithTheirSentence() {
        XCTAssertEqual(
            StudioVoiceQueue.pieces("He said \"stop.\" Then the placeholder story went on for a while.", minLength: 5),
            ["He said \"stop.\"", "Then the placeholder story went on for a while."]
        )
        XCTAssertEqual(
            StudioVoiceQueue.pieces("Wait... what happened next? Nobody in the placeholder knew.", minLength: 5),
            ["Wait... what happened next?", "Nobody in the placeholder knew."]
        )
    }

    func testALineBreakEndsAPiece() {
        XCTAssertEqual(
            StudioVoiceQueue.pieces("First line of placeholder text\nSecond line of placeholder text", minLength: 5),
            ["First line of placeholder text", "Second line of placeholder text"]
        )
    }

    func testALongSentenceIsCutAtACommaThenAtASpace() {
        let text = "alpha beta gamma, delta epsilon zeta, eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau"
        let pieces = StudioVoiceQueue.pieces(text, maxLength: 40, minLength: 5)
        XCTAssertEqual(pieces, [
            "alpha beta gamma, delta epsilon zeta,",
            "eta theta iota kappa lambda mu nu xi",
            "omicron pi rho sigma tau",
        ])
        XCTAssertTrue(pieces.allSatisfy { $0.count <= 40 })
        // Nothing is lost or reworded.
        XCTAssertEqual(pieces.joined(separator: " "), text)
    }

    func testAWordLongerThanTheLimitIsCutHard() {
        let text = "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz"
        let pieces = StudioVoiceQueue.pieces(text, maxLength: 20, minLength: 5)
        XCTAssertEqual(pieces, ["abcdefghijklmnopqrst", "uvwxyzabcdefghijklmn", "opqrstuvwxyz"])
        XCTAssertEqual(pieces.joined(), text)
    }

    func testNothingToSayGivesNoPieces() {
        XCTAssertEqual(StudioVoiceQueue.pieces(""), [])
        XCTAssertEqual(StudioVoiceQueue.pieces("   \n  "), [])
        XCTAssertEqual(StudioVoiceQueue.pieces("... !!! ?"), [])
    }

    func testEveryPieceOfALongParagraphFitsTheLimit() {
        let sentence = "This placeholder sentence has a comma, a second part, and then it ends. "
        let text = String(repeating: sentence, count: 12)
        let pieces = StudioVoiceQueue.pieces(text)
        XCTAssertEqual(pieces.count, 12)
        XCTAssertTrue(pieces.allSatisfy { $0.count <= StudioVoiceQueue.maxPieceLength })
    }
}

final class StudioVoicePlanTests: XCTestCase {
    func testThePieceToPlayIsMadeFirstThenOneAhead() {
        var plan = StudioVoicePlan(count: 4)
        XCTAssertFalse(plan.isFinished)
        XCTAssertFalse(plan.canPlay)
        XCTAssertEqual(plan.nextToPrepare(), 0)
        plan.markPrepared(0)
        XCTAssertTrue(plan.canPlay)
        XCTAssertEqual(plan.nextToPrepare(), 1)
        plan.markPrepared(1)
        // The window is full: nothing more is made until the playing piece ends.
        XCTAssertNil(plan.nextToPrepare())
    }

    func testAdvanceMovesTheWindowAndForgetsTheOldPiece() {
        var plan = StudioVoicePlan(count: 3)
        plan.markPrepared(0)
        plan.markPrepared(1)
        plan.advance()
        XCTAssertEqual(plan.playing, 1)
        XCTAssertFalse(plan.prepared.contains(0))
        XCTAssertTrue(plan.canPlay)
        XCTAssertEqual(plan.nextToPrepare(), 2)
        plan.markPrepared(2)
        XCTAssertNil(plan.nextToPrepare())
        plan.advance()
        XCTAssertTrue(plan.canPlay)
        plan.advance()
        XCTAssertTrue(plan.isFinished)
        XCTAssertFalse(plan.canPlay)
        XCTAssertNil(plan.nextToPrepare())
        plan.advance()
        XCTAssertEqual(plan.playing, 3)
    }

    func testAPieceThatIsNotReadyMakesThePlayerWait() {
        var plan = StudioVoicePlan(count: 2)
        plan.markPrepared(0)
        plan.advance()
        XCTAssertFalse(plan.canPlay)
        XCTAssertEqual(plan.nextToPrepare(), 1)
    }

    func testOutOfRangeAndEmptyPlans() {
        var plan = StudioVoicePlan(count: 2)
        plan.markPrepared(5)
        plan.markPrepared(-1)
        XCTAssertTrue(plan.prepared.isEmpty)
        let empty = StudioVoicePlan(count: 0)
        XCTAssertTrue(empty.isFinished)
        XCTAssertNil(empty.nextToPrepare())
        XCTAssertEqual(StudioVoicePlan(count: -3).count, 0)
        XCTAssertEqual(StudioVoicePlan(count: 3, lookahead: 0).lookahead, 1)
    }
}

// MARK: - Sound and copy

final class StudioVoiceSoundTests: XCTestCase {
    private func uint32(_ data: Data, at offset: Int) -> UInt32 {
        let bytes = [UInt8](data)
        return UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8
            | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
    }

    private func int16(_ data: Data, frame: Int) -> Int16 {
        let bytes = [UInt8](data)
        let offset = StudioVoiceWAV.headerSize + frame * 2
        return Int16(bitPattern: UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8)
    }

    func testWavHeaderAndSamples() {
        let data = StudioVoiceWAV.data(samples: [0, 1, -1, 2, .nan, 0.5], sampleRate: 44_100)
        XCTAssertEqual(data.count, 44 + 12)
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: data.subdata(in: 8..<16), as: UTF8.self), "WAVEfmt ")
        XCTAssertEqual(String(decoding: data.subdata(in: 36..<40), as: UTF8.self), "data")
        XCTAssertEqual(uint32(data, at: 4), 36 + 12)
        XCTAssertEqual(uint32(data, at: 24), 44_100)
        XCTAssertEqual(uint32(data, at: 28), 88_200)
        XCTAssertEqual(uint32(data, at: 40), 12)
        XCTAssertEqual(int16(data, frame: 0), 0)
        XCTAssertEqual(int16(data, frame: 1), 32_767)
        XCTAssertEqual(int16(data, frame: 2), -32_767)
        XCTAssertEqual(int16(data, frame: 3), 32_767)
        XCTAssertEqual(int16(data, frame: 4), 0)
        XCTAssertEqual(int16(data, frame: 5), 16_384)
    }

    func testTrailingSilenceIsAddedAsFrames() {
        let data = StudioVoiceWAV.data(samples: [0.25], sampleRate: 100, trailingSilence: 0.5)
        XCTAssertEqual(data.count, 44 + (1 + 50) * 2)
        XCTAssertEqual(uint32(data, at: 40), 102)
        XCTAssertEqual(int16(data, frame: 50), 0)
    }

    func testAppendingSilenceFixesBothLengthFields() {
        let sound = StudioVoiceWAV.data(samples: [0.5, -0.5], sampleRate: StudioVoice.sampleRate)
        let longer = StudioVoiceEngine.appendingSilence(to: sound, seconds: 0.25)
        let frames = Int((0.25 * Double(StudioVoice.sampleRate)).rounded())
        XCTAssertEqual(longer.count, sound.count + frames * 2)
        XCTAssertEqual(uint32(longer, at: 40), UInt32(4 + frames * 2))
        XCTAssertEqual(uint32(longer, at: 4), UInt32(36 + 4 + frames * 2))
        XCTAssertEqual(int16(longer, frame: 0), 16_384)
        XCTAssertEqual(StudioVoiceEngine.appendingSilence(to: sound, seconds: 0), sound)
        XCTAssertEqual(StudioVoiceEngine.appendingSilence(to: Data([1, 2, 3]), seconds: 1), Data([1, 2, 3]))
    }

    func testCopyIsPlainAndNamesTheSize() {
        XCTAssertEqual(StudioVoice.name, "Five Skies voice")
        XCTAssertEqual(StudioVoice.sizeLabel(megabytes: 200), "About 200 MB. Free.")
        XCTAssertTrue(StudioVoice.cellularMessage(megabytes: 200).contains("200 MB"))
        XCTAssertEqual(StudioVoice.stateLabel(.notInstalled), "Not downloaded")
        XCTAssertEqual(StudioVoice.stateLabel(.downloading(progress: 0.426)), "Downloading 42%")
        XCTAssertEqual(StudioVoice.stateLabel(.ready), "Ready")
        XCTAssertEqual(StudioVoice.stateLabel(.failed(message: "x")), StudioVoice.failedState)
        XCTAssertEqual(
            StudioVoice.playerRow(isBuiltIn: true, state: .ready),
            "Voice: Five Skies voice \u{00B7} Ready"
        )
        XCTAssertEqual(
            StudioVoice.playerRow(isBuiltIn: true, state: .notInstalled),
            "Voice: Five Skies voice \u{00B7} Not downloaded"
        )
        XCTAssertEqual(StudioVoice.playerRow(isBuiltIn: false, state: .notInstalled), "Voice: iPhone voice")
        XCTAssertEqual(StudioVoice.progressLabel(0.426), "Downloading 42%")
        XCTAssertEqual(StudioVoice.percent(1), 99)
        XCTAssertEqual(StudioVoice.percent(-1), 0)
        XCTAssertEqual(StudioVoice.percent(.nan), 0)

        let copy = [
            StudioVoice.name, StudioVoice.detail, StudioVoice.notDownloaded, StudioVoice.ready,
            StudioVoice.failedState, StudioVoice.untilReady, StudioVoice.unavailable, StudioVoice.iPhoneVoice,
            StudioVoice.downloadLabel, StudioVoice.retryLabel, StudioVoice.cancelLabel, StudioVoice.deleteLabel,
            StudioVoice.sampleLabel, StudioVoice.stopSampleLabel, StudioVoice.cellularTitle,
            StudioVoice.cellularConfirm, StudioVoice.deleteTitle, StudioVoice.deleteMessage,
            StudioVoice.licenceNote, StudioVoice.licenceLinkLabel, StudioVoice.failedDownload,
            StudioVoice.failedChecksum, StudioVoice.failedStorage,
            StudioVoice.sizeLabel(megabytes: 200), StudioVoice.cellularMessage(megabytes: 200),
        ]
        let banned = ["delve", "leverage", "robust", "seamless", "crucial", "pivotal", "elevate", "unlock", "journey", "showcase"]
        for line in copy {
            XCTAssertFalse(line.isEmpty)
            XCTAssertFalse(line.unicodeScalars.contains { $0.value == 0x2014 || $0.value == 0x2013 }, line)
            for word in banned {
                XCTAssertFalse(line.lowercased().contains(word), line)
            }
        }
        // The licence asks that listeners are told the voice is machine made.
        XCTAssertTrue(StudioVoice.licenceNote.contains("computer voice"))
        XCTAssertTrue(StudioVoice.licenceNote.contains("OpenRAIL-M"))
        // The notice and its link must stay word for word (owner's licence condition).
        XCTAssertEqual(
            StudioVoice.licenceNote,
            "Voice model: Supertonic 3 by Supertone, under the OpenRAIL-M licence. It is a computer voice. It must not be used to harm, deceive or impersonate anyone."
        )
        XCTAssertEqual(StudioVoice.licenceLinkLabel, "Read the licence")
        XCTAssertTrue(StudioVoiceManifest.licenceURL.hasSuffix("/LICENSE"))
    }

    func testSpeedAndPauses() {
        XCTAssertEqual(StudioVoice.synthesisSpeed(for: .slow), 0.8, accuracy: 0.0001)
        XCTAssertEqual(StudioVoice.synthesisSpeed(for: .normal), 1.0, accuracy: 0.0001)
        XCTAssertEqual(StudioVoice.synthesisSpeed(for: .fast), 1.2, accuracy: 0.0001)
        XCTAssertGreaterThan(StudioVoice.pause(after: .heading), StudioVoice.pause(after: .paragraph))
        XCTAssertFalse(NarrationVoice.isStudio(nil))
        XCTAssertFalse(NarrationVoice.isStudio("com.apple.voice.compact.en-US.Samantha"))
        XCTAssertTrue(NarrationVoice.isStudio(StudioVoice.voiceIdentifier))
    }
}

// MARK: - Installer and store

final class StudioVoiceInstallerTests: XCTestCase {
    func testInstallFetchesChecksAndPlacesEveryFile() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        let folder = studioTempFolder("install").appendingPathComponent("model")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let progress = StudioProgressBox()

        let result = await StudioVoiceInstaller.install(
            files: fixture.files,
            into: folder,
            baseURL: studioTestBase,
            fetcher: fetcher,
            allowsCellular: false,
            progress: { progress.add($0) }
        )

        XCTAssertEqual(result, .installed)
        XCTAssertEqual(fetcher.requested, fixture.files.map { studioTestBase + $0.path })
        XCTAssertEqual(fetcher.cellularFlags, [false, false, false])
        for file in fixture.files {
            let placed = try? Data(contentsOf: folder.appendingPathComponent(file.path))
            XCTAssertEqual(placed, fixture.contents[file.path], file.path)
        }
        let values = progress.values
        XCTAssertEqual(values.last ?? 0, 1, accuracy: 0.0001)
        XCTAssertEqual(values, values.sorted())
    }

    func testFilesAlreadyInPlaceAreNotFetchedAgain() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        let folder = studioTempFolder("again").appendingPathComponent("model")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        _ = await StudioVoiceInstaller.install(
            files: fixture.files, into: folder, baseURL: studioTestBase,
            fetcher: fetcher, allowsCellular: true, progress: { _ in }
        )
        XCTAssertEqual(fetcher.requested.count, 3)
        XCTAssertEqual(fetcher.cellularFlags, [true, true, true])

        let second = await StudioVoiceInstaller.install(
            files: fixture.files, into: folder, baseURL: studioTestBase,
            fetcher: fetcher, allowsCellular: true, progress: { _ in }
        )
        XCTAssertEqual(second, .installed)
        XCTAssertEqual(fetcher.requested.count, 3)
    }

    func testAFileThatDoesNotMatchIsRefused() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        // Same length, different bytes: only the SHA-256 can tell.
        fetcher.serve("Model.mlmodelc/model.mil", studioBytes(700, seed: 77))
        let folder = studioTempFolder("bad").appendingPathComponent("model")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        let result = await StudioVoiceInstaller.install(
            files: fixture.files, into: folder, baseURL: studioTestBase,
            fetcher: fetcher, allowsCellular: false, progress: { _ in }
        )
        XCTAssertEqual(result, .failed(StudioVoice.failedChecksum))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Model.mlmodelc/model.mil").path))
        // The file after the bad one was never asked for.
        XCTAssertEqual(fetcher.requested.count, 2)
    }

    func testAFailedDownloadKeepsWhatWasDoneAndContinuesNextTime() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        fetcher.setFailing("voice.json", true)
        let folder = studioTempFolder("resume").appendingPathComponent("model")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        let first = await StudioVoiceInstaller.install(
            files: fixture.files, into: folder, baseURL: studioTestBase,
            fetcher: fetcher, allowsCellular: false, progress: { _ in }
        )
        XCTAssertEqual(first, .failed(StudioVoice.failedDownload))
        XCTAssertEqual(fetcher.requested.count, 3)

        fetcher.setFailing("voice.json", false)
        let second = await StudioVoiceInstaller.install(
            files: fixture.files, into: folder, baseURL: studioTestBase,
            fetcher: fetcher, allowsCellular: false, progress: { _ in }
        )
        XCTAssertEqual(second, .installed)
        XCTAssertEqual(fetcher.requested.count, 4)
        XCTAssertEqual(fetcher.requested.last, studioTestBase + "voice.json")
    }
}

final class StudioVoiceStoreTests: XCTestCase {
    @MainActor
    func testDownloadVerifyThenDelete() async {
        let fixture = StudioFixture.make()
        let root = studioTempFolder("store").appendingPathComponent("StudioVoice", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let store = StudioVoiceStore(root: root, files: fixture.files, baseURL: studioTestBase, fetcher: fixture.fetcher())
        var installed = 0
        var deleted = 0
        store.onInstalled = { installed += 1 }
        store.onDeleted = { deleted += 1 }

        XCTAssertEqual(store.state, .notInstalled)
        XCTAssertFalse(store.isReady)
        XCTAssertFalse(store.needsCellularConsent)

        store.download(allowsCellular: false)
        XCTAssertEqual(store.state, .downloading(progress: 0))
        await store.waitUntilIdle()

        XCTAssertEqual(store.state, .ready)
        XCTAssertTrue(store.isReady)
        XCTAssertEqual(installed, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.modelFolder.appendingPathComponent("voice.json").path))
        XCTAssertTrue(StudioVoiceStore.isExcludedFromBackup(root))

        // A new launch finds the files and starts ready, with no download.
        let relaunchFetcher = FakeStudioFetcher()
        let relaunched = StudioVoiceStore(root: root, files: fixture.files, baseURL: studioTestBase, fetcher: relaunchFetcher)
        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertTrue(relaunchFetcher.requested.isEmpty)

        store.delete()
        XCTAssertEqual(store.state, .notInstalled)
        XCTAssertEqual(deleted, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    @MainActor
    func testAFailureCanBeTriedAgain() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        fetcher.setFailing("Model.mlmodelc/model.mil", true)
        let root = studioTempFolder("retry").appendingPathComponent("StudioVoice", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let store = StudioVoiceStore(root: root, files: fixture.files, baseURL: studioTestBase, fetcher: fetcher)
        var installed = 0
        store.onInstalled = { installed += 1 }

        store.download(allowsCellular: false)
        await store.waitUntilIdle()
        XCTAssertEqual(store.state, .failed(message: StudioVoice.failedDownload))
        XCTAssertEqual(installed, 0)

        fetcher.setFailing("Model.mlmodelc/model.mil", false)
        store.download(allowsCellular: false)
        await store.waitUntilIdle()
        XCTAssertEqual(store.state, .ready)
        XCTAssertEqual(installed, 1)
    }

    @MainActor
    func testNothingDownloadsUnderScreenshotMode() async {
        let fixture = StudioFixture.make()
        let fetcher = fixture.fetcher()
        let root = studioTempFolder("disabled").appendingPathComponent("StudioVoice", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let store = StudioVoiceStore(
            root: root, files: fixture.files, baseURL: studioTestBase, fetcher: fetcher, isDisabled: true
        )
        store.download(allowsCellular: true)
        await store.waitUntilIdle()
        XCTAssertEqual(store.state, .notInstalled)
        XCTAssertTrue(fetcher.requested.isEmpty)
    }

    @MainActor
    func testWrongSizeOnDiskIsNotInstalled() throws {
        let fixture = StudioFixture.make()
        let root = studioTempFolder("partial").appendingPathComponent("StudioVoice", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let folder = root.appendingPathComponent(StudioVoiceManifest.folderName)
        for file in fixture.files {
            let url = folder.appendingPathComponent(file.path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        let store = StudioVoiceStore(root: root, files: fixture.files, baseURL: studioTestBase, fetcher: FakeStudioFetcher())
        XCTAssertEqual(store.state, .notInstalled)
    }
}

// MARK: - Engines

/// A stand-in for the studio engine: silent, and it can be told to finish or to fail.
@MainActor
private final class FakeStudioEngine: StudioVoiceSpeechEngine {
    var onFinish: (@MainActor () -> Void)?
    var onFailure: (@MainActor () -> Void)?
    var hasVoice = true
    private(set) var spoken: [NarrationSegment] = []
    private(set) var speeds: [NarrationSpeed] = []
    private(set) var pauseCount = 0
    private(set) var resumeCount = 0
    private(set) var isSpeaking = false

    func speak(_ segment: NarrationSegment, voiceIdentifier: String?, speed: NarrationSpeed) -> Bool {
        guard hasVoice else { return false }
        spoken.append(segment)
        speeds.append(speed)
        isSpeaking = true
        return true
    }

    func pause() { pauseCount += 1 }
    func resume() { resumeCount += 1 }
    func stop() { isSpeaking = false }

    func finish() {
        guard isSpeaking else { return }
        isSpeaking = false
        onFinish?()
    }

    func fail() {
        guard isSpeaking else { return }
        isSpeaking = false
        onFailure?()
    }
}

private final class ThrowingStudioSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    func audio(for text: String, speed: Float) async throws -> Data {
        throw StudioVoiceEngineError.emptyAudio
    }

    func unload() async {}
}

/// Answers only when told to, with a failure.
private final class HeldStudioSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOver = false

    func audio(for text: String, speed: Float) async throws -> Data {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumesNow = lock.withLock { () -> Bool in
                if !isOver { waiting.append(continuation) }
                return isOver
            }
            if resumesNow { continuation.resume() }
        }
        throw StudioVoiceEngineError.emptyAudio
    }

    func unload() async {}

    func fail() {
        let list = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            isOver = true
            defer { waiting = [] }
            return waiting
        }
        list.forEach { $0.resume() }
    }
}

/// Never answers.
private final class StuckStudioSynthesizer: StudioVoiceSynthesizing, @unchecked Sendable {
    func audio(for text: String, speed: Float) async throws -> Data {
        try await Task.sleep(nanoseconds: 60_000_000_000)
        throw StudioVoiceEngineError.emptyAudio
    }

    func unload() async {}
}

final class StudioVoiceSwitchEngineTests: XCTestCase {
    private let segment = NarrationSegment(id: "one", text: "A placeholder paragraph for the voice.")

    @MainActor
    func testAnAppleVoiceIdentifierGoesToTheAppleVoice() {
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: "a.basic", speed: .normal))
        XCTAssertEqual(apple.spoken.map(\.voiceIdentifier), ["a.basic"])
        XCTAssertTrue(studio.spoken.isEmpty)
    }

    @MainActor
    func testTheStudioIdentifierGoesToTheStudioVoiceAndFinishesOnce() {
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        var finished = 0
        engine.onFinish = { finished += 1 }

        XCTAssertTrue(engine.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .fast))
        XCTAssertEqual(studio.spoken, [segment])
        XCTAssertEqual(studio.speeds, [.fast])
        XCTAssertTrue(apple.spoken.isEmpty)

        engine.pause()
        engine.resume()
        XCTAssertEqual(studio.pauseCount, 1)
        XCTAssertEqual(studio.resumeCount, 1)
        XCTAssertFalse(apple.isPaused)

        studio.finish()
        XCTAssertEqual(finished, 1)
        XCTAssertEqual(engine.fallbackCount, 0)
    }

    @MainActor
    func testWhenTheStudioVoiceIsNotReadyTheAppleVoiceReadsWithItsBestVoice() {
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        studio.hasVoice = false
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .slow))
        XCTAssertEqual(apple.spoken.count, 1)
        XCTAssertNil(apple.spoken.first?.voiceIdentifier)
        XCTAssertEqual(apple.spoken.first?.speed, .slow)
        XCTAssertTrue(engine.hasVoice)
    }

    @MainActor
    func testAStudioFailureIsReadAgainByTheAppleVoice() {
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        var finished = 0
        engine.onFinish = { finished += 1 }

        XCTAssertTrue(engine.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .fast))
        studio.fail()

        XCTAssertEqual(engine.fallbackCount, 1)
        XCTAssertEqual(apple.spoken.map(\.segment), [segment])
        XCTAssertNil(apple.spoken.first?.voiceIdentifier)
        XCTAssertEqual(apple.spoken.first?.speed, .fast)
        XCTAssertEqual(finished, 0)

        apple.finish()
        XCTAssertEqual(finished, 1)
    }

    @MainActor
    func testWithNoVoiceAtAllAFailureMovesOn() {
        let apple = SilentNarrationEngine()
        apple.hasVoice = false
        let studio = FakeStudioEngine()
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        var finished = 0
        engine.onFinish = { finished += 1 }
        XCTAssertTrue(engine.hasVoice)
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal))
        studio.fail()
        XCTAssertEqual(finished, 1)

        studio.hasVoice = false
        XCTAssertFalse(engine.hasVoice)
    }
}

final class StudioVoiceEngineTests: XCTestCase {
    private func arabicLetter() -> String {
        var view = String.UnicodeScalarView()
        if let scalar = Unicode.Scalar(UInt32(0x0627)) {
            view.append(scalar)
        }
        return String(view)
    }

    @MainActor
    func testItOnlyReadsWhenBuiltInInstalledAndGivenEnglish() {
        let none = StudioVoiceEngine(synthesizer: nil, isInstalled: { true })
        XCTAssertFalse(none.hasVoice)
        XCTAssertFalse(none.speak(NarrationSegment(id: "a", text: "Placeholder."), voiceIdentifier: nil, speed: .normal))

        var installed = false
        let engine = StudioVoiceEngine(
            synthesizer: ThrowingStudioSynthesizer(),
            isInstalled: { installed }
        )
        XCTAssertFalse(engine.hasVoice)
        XCTAssertFalse(engine.speak(NarrationSegment(id: "a", text: "Placeholder."), voiceIdentifier: nil, speed: .normal))

        installed = true
        XCTAssertTrue(engine.hasVoice)
        XCTAssertFalse(engine.speak(NarrationSegment(id: "b", text: "..."), voiceIdentifier: nil, speed: .normal))
        let mixed = "Placeholder " + arabicLetter()
        XCTAssertFalse(engine.speak(NarrationSegment(id: "c", text: mixed), voiceIdentifier: nil, speed: .normal))
        XCTAssertFalse(engine.isBusy)
    }

    @MainActor
    func testAnErrorReportsAFailureAndRepeatedErrorsSwitchTheVoiceOff() async {
        let engine = StudioVoiceEngine(
            synthesizer: ThrowingStudioSynthesizer(),
            isInstalled: { true }
        )
        var failures = 0
        var finishes = 0
        engine.onFailure = { failures += 1 }
        engine.onFinish = { finishes += 1 }
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")

        for round in 1...StudioVoice.failureLimit {
            XCTAssertTrue(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
            XCTAssertTrue(engine.isBusy)
            for _ in 0..<300 where failures < round {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            XCTAssertEqual(failures, round)
            XCTAssertFalse(engine.isBusy)
        }
        XCTAssertEqual(engine.failureCount, StudioVoice.failureLimit)
        XCTAssertEqual(finishes, 0)
        XCTAssertFalse(engine.hasVoice)
        XCTAssertFalse(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
    }

    @MainActor
    func testStopDropsALateFailure() async {
        let engine = StudioVoiceEngine(
            synthesizer: ThrowingStudioSynthesizer(),
            isInstalled: { true }
        )
        var failures = 0
        engine.onFailure = { failures += 1 }
        XCTAssertTrue(engine.speak(
            NarrationSegment(id: "a", text: "A placeholder sentence for the voice."),
            voiceIdentifier: nil,
            speed: .normal
        ))
        engine.stop()
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(failures, 0)
        XCTAssertEqual(engine.failureCount, 0)
        XCTAssertTrue(engine.hasVoice)
    }

    /// iOS may refuse the model while the phone is locked. The iPhone voice reads instead, and the
    /// Five Skies voice is tried again once the app is on the screen.
    @MainActor
    func testAFailureWithThePhoneLockedOnlyRestsTheVoice() async {
        var isLocked = true
        let engine = StudioVoiceEngine(
            synthesizer: ThrowingStudioSynthesizer(),
            isInstalled: { true },
            isInBackground: { isLocked }
        )
        var failures = 0
        engine.onFailure = { failures += 1 }
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
        for _ in 0..<300 where failures == 0 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(failures, 1)
        XCTAssertEqual(engine.failureCount, 0)
        XCTAssertFalse(engine.hasVoice)
        XCTAssertFalse(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
        isLocked = false
        XCTAssertTrue(engine.hasVoice)
    }

    /// The first load is too slow, then fails: the voice must not stay off until the app restarts.
    @MainActor
    func testASlowFirstLoadThatFailsLetsTheVoiceTryAgain() async {
        let synthesizer = HeldStudioSynthesizer()
        let engine = StudioVoiceEngine(
            synthesizer: synthesizer,
            isInstalled: { true },
            isWarm: { false },
            isInBackground: { false },
            makeLimit: { _ in 0.05 }
        )
        var failures = 0
        engine.onFailure = { failures += 1 }
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
        for _ in 0..<300 where failures == 0 {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(failures, 1)
        XCTAssertFalse(engine.hasVoice, "It is still loading")
        XCTAssertEqual(engine.failureCount, 0)

        synthesizer.fail()
        for _ in 0..<300 where !engine.hasVoice {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(engine.hasVoice)
        XCTAssertEqual(engine.failureCount, 1)
        XCTAssertEqual(failures, 1, "The listener was already handed to the iPhone voice")
    }

    @MainActor
    func testComingBackToTheAppEndsTheRestAfterASlowLoad() async {
        let synthesizer = HeldStudioSynthesizer()
        let engine = StudioVoiceEngine(
            synthesizer: synthesizer,
            isInstalled: { true },
            isWarm: { false },
            isInBackground: { false },
            makeLimit: { _ in 0.05 }
        )
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: nil, speed: .normal))
        for _ in 0..<300 where engine.hasVoice {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(engine.hasVoice)
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        for _ in 0..<300 where !engine.hasVoice {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(engine.hasVoice)
        XCTAssertEqual(engine.failureCount, 0)
        synthesizer.fail()
    }

    /// A model that never answers: the part goes to the iPhone voice after the limit, once.
    @MainActor
    func testAModelThatNeverAnswersFallsBackAfterTheLimit() async {
        let apple = SilentNarrationEngine()
        let studio = StudioVoiceEngine(
            synthesizer: StuckStudioSynthesizer(),
            isInstalled: { true },
            isWarm: { true },
            isInBackground: { false },
            makeLimit: { _ in 0.05 }
        )
        let engine = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        var finishes = 0
        engine.onFinish = { finishes += 1 }
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")
        XCTAssertTrue(engine.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal))
        for _ in 0..<300 where apple.spoken.isEmpty {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(apple.spoken.map(\.segment), [segment])
        XCTAssertEqual(studio.failureCount, 1)
        XCTAssertEqual(finishes, 0)
        apple.finish()
        XCTAssertEqual(finishes, 1)
    }
}

final class StudioVoicePlayerTests: XCTestCase {
    private static let suiteName = "StudioVoicePlayerTests"

    private struct Harness {
        let player: NarrationPlayer
        let apple: SilentNarrationEngine
        let studio: FakeStudioEngine
        let defaults: UserDefaults
    }

    @MainActor
    private func makeHarness(ready: @escaping () -> Bool) -> Harness {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let voices = [
            NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice A", language: "en-US", quality: .basic),
        ]
        let player = NarrationPlayer(
            engine: StudioVoiceSwitchEngine(apple: apple, studio: studio),
            defaults: defaults,
            voiceSource: { voices },
            preferredLanguages: { ["en-US"] },
            studioIsReady: ready
        )
        return Harness(player: player, apple: apple, studio: studio, defaults: defaults)
    }

    private func segments() -> [NarrationSegment] {
        [
            NarrationSegment(id: "segment-0", text: "Placeholder paragraph number zero."),
            NarrationSegment(id: "segment-1", text: "Placeholder paragraph number one."),
        ]
    }

    @MainActor
    func testTheDownloadedVoiceReadsWithoutBeingChosen() {
        let h = makeHarness(ready: { true })
        XCTAssertTrue(h.player.usesStudioVoice)
        XCTAssertFalse(h.player.studioHasFallenBack)
        // The iPhone voice is still found, as the safety net.
        XCTAssertEqual(h.player.fallbackVoice?.identifier, "a.basic")

        h.player.play(source: "one", segments: segments())
        XCTAssertEqual(h.studio.spoken.map(\.id), ["segment-0"])
        XCTAssertTrue(h.apple.spoken.isEmpty)

        h.studio.finish()
        XCTAssertEqual(h.studio.spoken.map(\.id), ["segment-0", "segment-1"])
        h.studio.finish()
        XCTAssertEqual(h.player.state, .idle)
    }

    @MainActor
    func testASavedAppleVoiceNoLongerKeepsTheFiveSkiesVoiceFromReading() {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        defaults.set("a.basic", forKey: NarrationVoice.savedKey)
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let player = NarrationPlayer(
            engine: StudioVoiceSwitchEngine(apple: apple, studio: studio),
            defaults: defaults,
            voiceSource: {
                [NarrationVoiceDescriptor(identifier: "a.basic", name: "Voice A", language: "en-US", quality: .basic)]
            },
            preferredLanguages: { ["en-US"] },
            studioIsReady: { true }
        )
        XCTAssertEqual(defaults.string(forKey: NarrationVoice.savedKey), StudioVoice.voiceIdentifier)
        player.play(source: "one", segments: segments())
        XCTAssertEqual(studio.spoken.map(\.id), ["segment-0"])
        XCTAssertTrue(apple.spoken.isEmpty)
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    @MainActor
    func testNotDownloadedMeansTheIPhoneVoiceReads() {
        let h = makeHarness(ready: { false })
        XCTAssertFalse(h.player.usesStudioVoice)

        h.player.play(source: "one", segments: segments())
        XCTAssertTrue(h.studio.spoken.isEmpty)
        XCTAssertEqual(h.apple.spoken.map(\.voiceIdentifier), ["a.basic"])
    }

    @MainActor
    func testTheVoiceTakesOverFromTheNextPartWhenItsDownloadEnds() {
        var ready = false
        let h = makeHarness(ready: { ready })
        h.player.play(source: "one", segments: segments())
        XCTAssertEqual(h.apple.spoken.map(\.segment.id), ["segment-0"])

        ready = true
        h.player.studioVoiceInstalled()
        XCTAssertEqual(h.apple.spoken.count, 1, "The part being read is not started again")
        XCTAssertTrue(h.studio.spoken.isEmpty)

        h.apple.finish()
        XCTAssertEqual(h.studio.spoken.map(\.id), ["segment-1"])
    }

    @MainActor
    func testAFailureWhileReadingFallsBackAndTheStoryGoesOn() {
        let h = makeHarness(ready: { true })
        h.player.play(source: "one", segments: segments())
        h.studio.fail()

        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-0")
        XCTAssertEqual(h.apple.spoken.map(\.segment.id), ["segment-0"])

        h.apple.finish()
        XCTAssertEqual(h.player.currentSegmentID(for: "one"), "segment-1")
    }

    @MainActor
    func testTheSwitchEngineSaysWhenTheIPhoneVoiceHadToTakeOver() {
        let apple = SilentNarrationEngine()
        let studio = FakeStudioEngine()
        let switcher = StudioVoiceSwitchEngine(apple: apple, studio: studio)
        var changes = 0
        switcher.onFallbackChanged = { changes += 1 }
        let segment = NarrationSegment(id: "a", text: "A placeholder sentence for the voice.")

        XCTAssertFalse(switcher.isUsingFallback)
        XCTAssertTrue(switcher.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal))
        XCTAssertFalse(switcher.isUsingFallback)
        XCTAssertEqual(changes, 0)

        // The voice fails part way: the iPhone voice reads the same part.
        studio.fail()
        XCTAssertTrue(switcher.isUsingFallback)
        XCTAssertEqual(changes, 1)

        // The voice reads the next part itself again.
        XCTAssertTrue(switcher.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal))
        XCTAssertFalse(switcher.isUsingFallback)
        XCTAssertEqual(changes, 2)

        // The voice cannot start at all (for example it stepped aside after repeated errors).
        studio.hasVoice = false
        XCTAssertTrue(switcher.speak(segment, voiceIdentifier: StudioVoice.voiceIdentifier, speed: .normal))
        XCTAssertTrue(switcher.isUsingFallback)
        XCTAssertEqual(changes, 3)

        // Asked for the iPhone voice outright (the voice is not downloaded): not a takeover.
        XCTAssertTrue(switcher.speak(segment, voiceIdentifier: "a.basic", speed: .normal))
        XCTAssertFalse(switcher.isUsingFallback)
        XCTAssertEqual(changes, 4)
    }

    @MainActor
    func testDeletingTheVoiceGoesBackToTheIPhoneVoice() {
        var ready = true
        let h = makeHarness(ready: { ready })
        h.player.play(source: "one", segments: segments())
        XCTAssertEqual(h.studio.spoken.count, 1)

        ready = false
        h.player.studioVoiceRemoved()
        XCTAssertFalse(h.player.usesStudioVoice)
        XCTAssertEqual(h.player.state, .playing)
        XCTAssertEqual(h.apple.spoken.map(\.segment.id), ["segment-0"])
        XCTAssertEqual(h.apple.spoken.map(\.voiceIdentifier), ["a.basic"])
    }

    @MainActor
    func testTheSampleUsesTheStudioVoice() {
        let h = makeHarness(ready: { true })
        h.player.playSample(voiceIdentifier: StudioVoice.voiceIdentifier)
        XCTAssertEqual(h.player.samplingVoiceID, StudioVoice.voiceIdentifier)
        XCTAssertEqual(h.studio.spoken.map(\.text), [NarrationPlayer.sampleSentence])
        XCTAssertTrue(h.apple.spoken.isEmpty)
        h.studio.finish()
        XCTAssertNil(h.player.samplingVoiceID)
    }
}
