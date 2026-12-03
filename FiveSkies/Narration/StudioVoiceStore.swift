import Foundation
import Network

/// Fetches one file to a temporary place on disk. `onBytes` reports the bytes written so far for
/// this file. The live one uses URLSession; tests use a fake.
protocol StudioVoiceFetching: AnyObject, Sendable {
    func fetch(_ url: URL, allowsCellular: Bool, onBytes: @escaping @Sendable (Int64) -> Void) async throws -> URL
}

enum StudioVoiceInstallResult: Equatable, Sendable {
    case installed
    case cancelled
    case failed(String)
}

enum StudioVoiceInstallError: Error {
    case badURL
    case badStatus(Int)
    case noFile
}

/// Downloads the pinned files into `folder`, one after the other, and checks each one against its
/// size and SHA-256 before it is moved into place. A file that is already there and correct is
/// kept, so "Try again" continues where the last attempt stopped.
enum StudioVoiceInstaller {
    static func install(
        files: [StudioVoiceFile],
        into folder: URL,
        baseURL: String,
        fetcher: StudioVoiceFetching,
        allowsCellular: Bool,
        progress: @escaping @Sendable (Double) -> Void
    ) async -> StudioVoiceInstallResult {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failed(StudioVoice.failedStorage)
        }
        let total = StudioVoiceManifest.totalBytes(files)
        var done: Int64 = 0

        for file in files {
            if Task.isCancelled { return .cancelled }
            let destination = folder.appendingPathComponent(file.path)
            if StudioVoiceChecksum.matches(fileAt: destination, size: file.size, sha256: file.sha256) {
                done += file.size
                progress(StudioVoiceManifest.progress(completedBytes: done, totalBytes: total))
                continue
            }
            try? fileManager.removeItem(at: destination)
            guard let url = URL(string: baseURL + file.path) else {
                return .failed(StudioVoice.failedDownload)
            }

            let doneBefore = done
            let fileSize = file.size
            let fetched: URL
            do {
                fetched = try await fetcher.fetch(url, allowsCellular: allowsCellular) { written in
                    let counted = min(max(0, written), fileSize)
                    progress(StudioVoiceManifest.progress(completedBytes: doneBefore + counted, totalBytes: total))
                }
            } catch {
                if Task.isCancelled || (error as? CancellationError) != nil { return .cancelled }
                if (error as NSError).domain == NSURLErrorDomain, (error as NSError).code == NSURLErrorCancelled {
                    return .cancelled
                }
                return .failed(StudioVoice.failedDownload)
            }

            guard StudioVoiceChecksum.matches(fileAt: fetched, size: file.size, sha256: file.sha256) else {
                try? fileManager.removeItem(at: fetched)
                return .failed(StudioVoice.failedChecksum)
            }
            do {
                try fileManager.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.moveItem(at: fetched, to: destination)
            } catch {
                try? fileManager.removeItem(at: fetched)
                return .failed(StudioVoice.failedStorage)
            }
            done += file.size
            progress(StudioVoiceManifest.progress(completedBytes: done, totalBytes: total))
        }
        return Task.isCancelled ? .cancelled : .installed
    }
}

/// Owns the optional studio voice files: where they live, whether they are there, the download
/// and the delete. Nothing is downloaded until the listener taps Download.
/// Files live in Application Support/StudioVoice (not in a cache the system may empty), marked
/// "do not back up" because they can be downloaded again.
@MainActor
final class StudioVoiceStore: ObservableObject {
    static let shared = StudioVoiceStore(
        root: StudioVoiceStore.defaultRoot(),
        fetcher: StudioVoiceDownloader(),
        watchesNetwork: true,
        isDisabled: ListenLaunch.usesFakes()
    )

    @Published private(set) var state: StudioVoiceState

    /// The folder handed to the voice engine. The model sits in `root/<folderName>`.
    let root: URL
    /// Called on the main actor when a download ends with every file verified.
    var onInstalled: (@MainActor () -> Void)?
    /// Called on the main actor after the files are removed.
    var onDeleted: (@MainActor () -> Void)?

    private let files: [StudioVoiceFile]
    private let baseURL: String
    private let fetcher: StudioVoiceFetching
    private let network: StudioVoiceNetwork?
    /// True under `-FSFakeListen`: screenshots and UI tests never download anything.
    private let isDisabled: Bool
    private var task: Task<Void, Never>?

    init(
        root: URL,
        files: [StudioVoiceFile] = StudioVoiceManifest.files,
        baseURL: String = StudioVoiceManifest.baseURL,
        fetcher: StudioVoiceFetching,
        watchesNetwork: Bool = false,
        isDisabled: Bool = false
    ) {
        self.root = root
        self.files = files
        self.baseURL = baseURL
        self.fetcher = fetcher
        self.isDisabled = isDisabled
        self.network = watchesNetwork ? StudioVoiceNetwork() : nil
        let folder = root.appendingPathComponent(StudioVoiceManifest.folderName)
        let installed = StudioVoiceManifest.isInstalled(files) { path in
            StudioVoiceChecksum.fileSize(at: folder.appendingPathComponent(path))
        }
        self.state = installed ? .ready : .notInstalled
    }

    static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("StudioVoice", isDirectory: true)
    }

    var isReady: Bool { state.isReady }

    var megabytes: Int { StudioVoiceManifest.megabytes(files) }

    var modelFolder: URL { root.appendingPathComponent(StudioVoiceManifest.folderName) }

    var voiceStyleURL: URL { modelFolder.appendingPathComponent(StudioVoiceManifest.voiceStylePath) }

    /// True when the iPhone is online without Wi-Fi or a cable, so the listener must be asked
    /// before about 200 MB goes over mobile data. False when the network is not being watched.
    var needsCellularConsent: Bool {
        network?.isOnMobileDataOnly ?? false
    }

    /// Starts (or continues) the download. Call only from a tap.
    func download(allowsCellular: Bool) {
        guard !isDisabled, task == nil else { return }
        let next = StudioVoiceMachine.next(state, .start)
        guard next != state else { return }
        state = next

        let files = self.files
        let baseURL = self.baseURL
        let fetcher = self.fetcher
        let root = self.root
        let folder = modelFolder
        let report: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor [weak self] in
                self?.apply(.progress(fraction))
            }
        }
        StudioVoiceStore.prepare(root)
        task = Task { [weak self] in
            let result = await StudioVoiceInstaller.install(
                files: files,
                into: folder,
                baseURL: baseURL,
                fetcher: fetcher,
                allowsCellular: allowsCellular,
                progress: report
            )
            self?.finished(result)
        }
    }

    /// Stops a download under way and removes what it had fetched.
    func cancel() {
        guard state.isDownloading else { return }
        task?.cancel()
    }

    /// Removes the files. Also clears what a failed download left behind.
    func delete() {
        if let task {
            // The download ends as cancelled and `finished` removes the files.
            task.cancel()
            return
        }
        removeFiles()
        apply(.deleted)
        onDeleted?()
    }

    /// Waits for a download started with `download` to end. For tests.
    func waitUntilIdle() async {
        await task?.value
    }

    private func finished(_ result: StudioVoiceInstallResult) {
        task = nil
        switch result {
        case .installed:
            apply(.verified)
            if state.isReady { onInstalled?() }
        case .cancelled:
            removeFiles()
            apply(.cancelled)
        case .failed(let message):
            apply(.failed(message))
        }
    }

    private func apply(_ event: StudioVoiceEvent) {
        let next = StudioVoiceMachine.next(state, event)
        if next != state { state = next }
    }

    private func removeFiles() {
        try? FileManager.default.removeItem(at: root)
    }

    /// Makes the folder and marks it "do not back up". Everything inside follows the folder.
    nonisolated private static func prepare(_ root: URL) {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var target = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    nonisolated static func isExcludedFromBackup(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) == true
    }
}

// MARK: - Network

/// Watches whether the iPhone is on Wi-Fi. Only used to decide whether to ask before a download.
final class StudioVoiceNetwork: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var mobileOnly = false

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let wired = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            self?.set(online && !wired)
        }
        monitor.start(queue: DispatchQueue(label: "app.fiveskies.studiovoice.network", qos: .utility))
    }

    deinit {
        monitor.cancel()
    }

    var isOnMobileDataOnly: Bool {
        lock.lock()
        defer { lock.unlock() }
        return mobileOnly
    }

    private func set(_ value: Bool) {
        lock.lock()
        mobileOnly = value
        lock.unlock()
    }
}

// MARK: - Download

/// Downloads with URLSession. Wi-Fi only unless `allowsCellular` is true.
final class StudioVoiceDownloader: StudioVoiceFetching, @unchecked Sendable {
    func fetch(_ url: URL, allowsCellular: Bool, onBytes: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = allowsCellular
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 60
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil

        let job = StudioVoiceDownloadJob(onBytes: onBytes)
        let session = URLSession(configuration: configuration, delegate: job, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                job.begin(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}

/// The delegate of one download. Resumes its continuation exactly once.
private final class StudioVoiceDownloadJob: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onBytes: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    init(onBytes: @escaping @Sendable (Int64) -> Void) {
        self.onBytes = onBytes
    }

    func begin(_ continuation: CheckedContinuation<URL, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // The system deletes `location` when this method returns, so the file is moved now.
        let outcome: Result<URL, Error>
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 {
            outcome = .failure(StudioVoiceInstallError.badStatus(status))
        } else {
            let kept = FileManager.default.temporaryDirectory
                .appendingPathComponent("studiovoice-" + UUID().uuidString)
            do {
                try FileManager.default.moveItem(at: location, to: kept)
                outcome = .success(kept)
            } catch {
                outcome = .failure(error)
            }
        }
        lock.lock()
        result = outcome
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        let outcome = result
        result = nil
        lock.unlock()
        guard let waiting else { return }
        if let error {
            if case .success(let kept)? = outcome {
                try? FileManager.default.removeItem(at: kept)
            }
            waiting.resume(throwing: error)
            return
        }
        switch outcome {
        case .success(let kept)?:
            waiting.resume(returning: kept)
        case .failure(let failure)?:
            waiting.resume(throwing: failure)
        case nil:
            waiting.resume(throwing: StudioVoiceInstallError.noFile)
        }
    }
}
