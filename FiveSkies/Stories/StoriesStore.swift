import Combine
import Foundation

/// One answer from the stories route. Only the status, body, ETag and reviewed flag are read.
struct StoriesResponse: Sendable {
    let status: Int
    let body: Data
    let etag: String?
    /// The relay's `X-Stories-Reviewed` header: true, false, or nil when absent.
    let reviewed: Bool?

    init(status: Int, body: Data = Data(), etag: String? = nil, reviewed: Bool? = nil) {
        self.status = status
        self.body = body
        self.etag = etag
        self.reviewed = reviewed
    }
}

/// The two calls the stories store makes. A protocol so tests can serve canned answers.
protocol StoriesFetching: Sendable {
    /// GET with `If-None-Match` when an ETag is given. Any HTTP status is returned, not thrown.
    func get(etag: String?) async throws -> StoriesResponse
    /// HEAD: headers only, never the text.
    func head() async throws -> StoriesResponse
}

/// The relay's stories route, called with the same base URL and app key as every other relay call.
struct RelayStoriesFetcher: StoriesFetching {
    static let path = "/app-content/v1/stories.json"
    static let reviewedHeader = "X-Stories-Reviewed"

    let config: RelayConfig
    let session: URLSession

    init(config: RelayConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    /// The full address of the stories route for a relay base URL.
    static func url(base: URL) -> URL? {
        var raw = base.absoluteString
        while raw.hasSuffix("/") {
            raw.removeLast()
        }
        return URL(string: raw + path)
    }

    static func reviewedFlag(_ header: String?) -> Bool? {
        switch header?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    func get(etag: String?) async throws -> StoriesResponse {
        try await send(method: "GET", etag: etag)
    }

    func head() async throws -> StoriesResponse {
        try await send(method: "HEAD", etag: nil)
    }

    private func send(method: String, etag: String?) async throws -> StoriesResponse {
        guard let url = Self.url(base: config.baseURL) else { throw RelayError.invalidPath }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30
        if let key = config.appKey {
            request.setValue(key, forHTTPHeaderField: RelayClient.appKeyHeader)
        }
        if let etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw RelayError.transport
        }
        guard let http = result.1 as? HTTPURLResponse else {
            throw RelayError.transport
        }
        return StoriesResponse(
            status: http.statusCode,
            body: result.0,
            etag: http.value(forHTTPHeaderField: "ETag"),
            reviewed: Self.reviewedFlag(http.value(forHTTPHeaderField: Self.reviewedHeader))
        )
    }
}

/// Where a story was left, kept on the device only.
struct StoryProgress: Equatable, Sendable {
    /// Index of the furthest section reached, or nil when the story was never opened.
    let furthestSection: Int?
    let isRead: Bool

    /// 0 to 1. A story marked as read is 1.
    func fraction(sectionCount: Int) -> Double {
        if isRead { return 1 }
        guard let furthestSection, sectionCount > 0 else { return 0 }
        return min(1, max(0, Double(furthestSection + 1) / Double(sectionCount)))
    }
}

/// Fetches the stories from the relay, keeps one copy in Application Support/Stories, and
/// remembers reading progress.
///
/// - Offline: the saved copy is loaded at start and shown as is.
/// - Revalidation: when the section is opened (and when Learn appears), at most once a day,
///   with `If-None-Match`. A forced refresh (pull down) skips the daily limit.
/// - Drafts off: only a HEAD is sent; the text is downloaded only when the relay says it is reviewed.
/// - A 404 or an error never removes the saved copy.
@MainActor
final class StoriesStore: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        /// Nothing saved and nothing to show; the message says why.
        case failed(String)
    }

    static let etagKey = "stories.etag"
    static let lastCheckedKey = "stories.lastChecked"
    static let relayReviewedKey = "stories.relayReviewed"
    static let furthestKey = "stories.progress"
    static let sectionField = "section"
    static let countField = "count"
    static let readKey = "stories.read"
    static let fileName = "stories.json"
    nonisolated static let revalidateInterval: TimeInterval = 24 * 60 * 60

    static let notConnectedMessage = "Stories need a connection. They will be here soon."
    static let noContentMessage = "No stories have been published yet."
    static let offlineMessage = "No connection. Try again when you are online."
    static let problemMessage = "Something went wrong. Try again."

    @Published private(set) var document: StoriesDocument?
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var showDrafts: Bool
    /// What the relay last said about the content, or nil when it was never asked. Tells "a draft we
    /// may not show" from "not downloaded yet".
    @Published private(set) var relayReviewed: Bool?
    /// Per story, the furthest section reached and how many sections the story had then.
    @Published private(set) var furthest: [String: [String: Int]]
    @Published private(set) var readKeys: Set<String>

    /// True when a relay is configured.
    var isConnected: Bool { fetcher != nil }
    /// True when `-FSShowDrafts` was given, so the switch cannot turn drafts off for this run.
    let launchedWithDrafts: Bool

    private let fetcher: (any StoriesFetching)?
    private let directory: URL
    private let defaults: UserDefaults
    private let now: () -> Date
    private var isRefreshing = false
    private var backupRestored: AnyCancellable?

    init(
        fetcher: (any StoriesFetching)?,
        directory: URL,
        defaults: UserDefaults,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        now: @escaping () -> Date = { Date() }
    ) {
        self.fetcher = fetcher
        self.directory = directory
        self.defaults = defaults
        self.now = now
        self.launchedWithDrafts = StoriesGate.launchedWithDrafts(arguments: arguments)
        self.showDrafts = StoriesGate.showDrafts(defaults: defaults, arguments: arguments)
        self.furthest = Self.savedFurthest(defaults)
        self.readKeys = Self.savedReadKeys(defaults)
        self.document = Self.loadSaved(from: directory)
        self.relayReviewed = defaults.object(forKey: Self.relayReviewedKey) as? Bool
        // A restored backup writes the reading progress straight to UserDefaults.
        backupRestored = RestoreObserver.observe { [weak self] in
            self?.reloadProgress()
        }
    }

    /// The one store the app uses, as the other Learn stores do.
    static let shared = StoriesStore.live()

    /// The app's store: the relay from Info.plist (nil in unit tests and `-FSFixedPhase` runs) and
    /// Application Support/Stories.
    static func live(processInfo: ProcessInfo = .processInfo, bundle: Bundle = .main) -> StoriesStore {
        let fileManager = FileManager.default
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let fetcher: (any StoriesFetching)? = RelayConfig.fromBundle(bundle, processInfo: processInfo)
            .map { RelayStoriesFetcher(config: $0) }
        return StoriesStore(
            fetcher: fetcher,
            directory: support.appendingPathComponent("Stories", isDirectory: true),
            defaults: .standard,
            arguments: processInfo.arguments
        )
    }

    // MARK: - Gate

    /// Whether Learn shows the Stories entry at all.
    var isVisible: Bool {
        StoriesGate.isVisible(showDrafts: showDrafts, reviewed: document?.reviewed)
    }

    /// The "Show draft content" switch. The launch argument keeps drafts on for the run.
    func setShowDrafts(_ on: Bool) {
        defaults.set(on, forKey: StoriesGate.showDraftsKey)
        showDrafts = on || launchedWithDrafts
    }

    // MARK: - Staleness

    /// True when the relay should be asked again: never asked, a day or more ago, or the clock went back.
    nonisolated static func isStale(lastChecked: Date?, now: Date, interval: TimeInterval = revalidateInterval) -> Bool {
        guard let lastChecked else { return true }
        let age = now.timeIntervalSince(lastChecked)
        return age < 0 || age >= interval
    }

    var lastChecked: Date? {
        defaults.object(forKey: Self.lastCheckedKey) as? Date
    }

    // MARK: - Loading

    /// Asks the relay when the daily check is due. Safe to call on every appearance.
    func refreshIfDue() async {
        await refresh(force: false)
    }

    /// `force` skips the once-a-day limit (pull to refresh, the Try again button, the switch).
    func refresh(force: Bool) async {
        guard let fetcher else {
            if document == nil { phase = .failed(Self.notConnectedMessage) }
            return
        }
        guard !isRefreshing else { return }
        guard force || Self.isStale(lastChecked: lastChecked, now: now()) else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        if document == nil { phase = .loading }

        do {
            if !showDrafts {
                // Drafts off: learn "reviewed" from the headers first. No text is downloaded unless it is.
                let probe = try await fetcher.head()
                if probe.status == 200 { note(relayReviewed: probe.reviewed) }
                guard probe.status == 200,
                      StoriesGate.mayDownload(showDrafts: false, remoteReviewed: probe.reviewed)
                else {
                    markChecked()
                    settle(emptyMessage: Self.noContentMessage)
                    return
                }
                if document != nil, let etag = probe.etag, etag == savedETag {
                    markChecked()
                    settle(emptyMessage: Self.noContentMessage)
                    return
                }
            }
            let answer = try await fetcher.get(etag: document == nil ? nil : savedETag)
            switch answer.status {
            case 200:
                let fresh = try StoriesDocument.decode(answer.body)
                note(relayReviewed: fresh.reviewed)
                guard StoriesGate.mayDownload(showDrafts: showDrafts, remoteReviewed: fresh.reviewed) else {
                    // The content changed to a draft between the two calls. Do not keep it.
                    markChecked()
                    settle(emptyMessage: Self.noContentMessage)
                    return
                }
                save(answer.body, etag: answer.etag)
                document = fresh
                markChecked()
                phase = .idle
            case 304:
                markChecked()
                settle(emptyMessage: Self.noContentMessage)
            case 404:
                markChecked()
                settle(emptyMessage: Self.noContentMessage)
            default:
                settle(emptyMessage: Self.problemMessage)
            }
        } catch is CancellationError {
            settle(emptyMessage: Self.problemMessage)
        } catch let error as RelayError {
            settle(emptyMessage: error == .transport ? Self.offlineMessage : Self.problemMessage)
        } catch {
            settle(emptyMessage: Self.problemMessage)
        }
    }

    /// With a saved copy the screen just shows it; without one it shows the message.
    private func settle(emptyMessage: String) {
        phase = document == nil ? .failed(emptyMessage) : .idle
    }

    private func note(relayReviewed reviewed: Bool?) {
        guard let reviewed, reviewed != relayReviewed else { return }
        relayReviewed = reviewed
        defaults.set(reviewed, forKey: Self.relayReviewedKey)
    }

    private func markChecked() {
        defaults.set(now(), forKey: Self.lastCheckedKey)
    }

    // MARK: - Saved copy

    private var savedETag: String? {
        defaults.string(forKey: Self.etagKey)
    }

    private static func fileURL(in directory: URL) -> URL {
        directory.appendingPathComponent(fileName)
    }

    static func loadSaved(from directory: URL) -> StoriesDocument? {
        guard let data = try? Data(contentsOf: fileURL(in: directory)) else { return nil }
        return try? StoriesDocument.decode(data)
    }

    private func save(_ data: Data, etag: String?) {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: Self.fileURL(in: directory), options: .atomic)
            if let etag, !etag.isEmpty {
                defaults.set(etag, forKey: Self.etagKey)
            } else {
                defaults.removeObject(forKey: Self.etagKey)
            }
        } catch {
            // Not saved: forget the ETag so the next check downloads the text again.
            defaults.removeObject(forKey: Self.etagKey)
        }
    }

    /// Removes the saved copy and its ETag (the draft settings screen offers this).
    func removeSavedCopy() {
        try? FileManager.default.removeItem(at: Self.fileURL(in: directory))
        defaults.removeObject(forKey: Self.etagKey)
        defaults.removeObject(forKey: Self.lastCheckedKey)
        document = nil
        phase = .idle
    }

    // MARK: - Reading progress

    /// A bare number was saved before the section count was kept. It is read as a place with no count.
    private static func savedFurthest(_ defaults: UserDefaults) -> [String: [String: Int]] {
        (defaults.dictionary(forKey: furthestKey) ?? [:]).compactMapValues { value in
            if let section = value as? Int { return [sectionField: section] }
            return value as? [String: Int]
        }
    }

    private static func savedReadKeys(_ defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: readKey) ?? [])
    }

    /// Takes the progress from UserDefaults again, in place of what this run remembers.
    func reloadProgress() {
        furthest = Self.savedFurthest(defaults)
        readKeys = Self.savedReadKeys(defaults)
    }

    /// `sectionCount` is how many sections the story has now.
    func progress(collection: String, story: String, sectionCount: Int) -> StoryProgress {
        let key = StoriesRules.storyKey(collection: collection, story: story)
        return StoryProgress(
            furthestSection: furthestSection(collection: collection, story: story, sectionCount: sectionCount),
            isRead: readKeys.contains(key)
        )
    }

    /// The saved section while the story still has as many sections as it had then, otherwise nil:
    /// the same number would be another section. Guides were reshaped before the count was kept,
    /// so a guide's place without a count is not used. A story's still is.
    private func furthestSection(collection: String, story: String, sectionCount: Int) -> Int? {
        guard let place = furthest[StoriesRules.storyKey(collection: collection, story: story)] else { return nil }
        if let count = place[Self.countField] {
            guard count == sectionCount else { return nil }
        } else if collection == StoryCollectionKind.howto.rawValue {
            return nil
        }
        return place[Self.sectionField]
    }

    /// Remembers the furthest section reached. Never moves backwards while the story keeps its shape.
    func noteReached(section: Int, sectionCount: Int, collection: String, story: String) {
        guard section >= 0 else { return }
        let key = StoriesRules.storyKey(collection: collection, story: story)
        var reached = section
        if let current = furthestSection(collection: collection, story: story, sectionCount: sectionCount),
           current >= section {
            // A place from before the count was kept gets it now, so a later change of shape shows.
            guard furthest[key]?[Self.countField] == nil else { return }
            reached = current
        }
        furthest[key] = [Self.sectionField: reached, Self.countField: sectionCount]
        defaults.set(furthest, forKey: Self.furthestKey)
    }

    func setRead(_ read: Bool, collection: String, story: String) {
        let key = StoriesRules.storyKey(collection: collection, story: story)
        if read {
            readKeys.insert(key)
        } else {
            readKeys.remove(key)
            // Marking as unread starts the story again from the top.
            furthest[key] = nil
            defaults.set(furthest, forKey: Self.furthestKey)
        }
        defaults.set(readKeys.sorted(), forKey: Self.readKey)
    }

    /// How many stories of a collection are marked as read.
    func readCount(in collection: StoryCollection) -> Int {
        collection.items.filter { readKeys.contains(StoriesRules.storyKey(collection: collection.id, story: $0.id)) }.count
    }
}
