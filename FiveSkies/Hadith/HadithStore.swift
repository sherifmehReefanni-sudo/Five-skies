import CryptoKit
import Foundation

/// The device copy of hadith answers (H10, H11) and the saved hadith.
///
/// Cache: raw relay answers in Caches/Hadith, one file per relative path (hashed name), dated by the
/// file's modification date. Older than 30 days is ignored and removed. Total capped at 20 MB, oldest
/// out first. Nothing is prefetched: only pages the person opens are stored.
///
/// Saved hadith: kept in Application Support/HadithBookmarks until removed, with a small index in
/// UserDefaults (`hadith.bookmarks`). Never touched by cache expiry or the size cap.
final class HadithStore: @unchecked Sendable {
    static let bookmarksKey = "hadith.bookmarks"
    static let defaultMaxBytes = 20 * 1024 * 1024
    static let defaultMaxAge: TimeInterval = 30 * 24 * 60 * 60

    let cacheDirectory: URL
    let bookmarksDirectory: URL
    let maxBytes: Int
    let maxAge: TimeInterval

    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let fileManager = FileManager.default
    private let lock = NSLock()

    init(
        cacheDirectory: URL,
        bookmarksDirectory: URL,
        defaults: UserDefaults,
        maxBytes: Int = HadithStore.defaultMaxBytes,
        maxAge: TimeInterval = HadithStore.defaultMaxAge,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.cacheDirectory = cacheDirectory
        self.bookmarksDirectory = bookmarksDirectory
        self.defaults = defaults
        self.maxBytes = maxBytes
        self.maxAge = maxAge
        self.now = now
    }

    /// Caches/Hadith and Application Support/HadithBookmarks, with the standard defaults.
    static func live() -> HadithStore {
        let fileManager = FileManager.default
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return HadithStore(
            cacheDirectory: caches.appendingPathComponent("Hadith", isDirectory: true),
            bookmarksDirectory: support.appendingPathComponent("HadithBookmarks", isDirectory: true),
            defaults: .standard
        )
    }

    /// A stable file name for a key: the SHA-256 of its UTF-8 bytes, in hex.
    static func fileName(for key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined() + ".json"
    }

    // MARK: - Cache

    /// The stored answer for a relative path when it is younger than 30 days. An older one is removed.
    func cachedData(for path: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        let url = cacheDirectory.appendingPathComponent(Self.fileName(for: path))
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        guard let date = modificationDate(of: url), now().timeIntervalSince(date) < maxAge else {
            try? fileManager.removeItem(at: url)
            return nil
        }
        return try? Data(contentsOf: url)
    }

    /// Stores an answer dated now, then drops expired entries and the oldest ones over the cap.
    func save(_ data: Data, for path: String) {
        lock.lock()
        defer { lock.unlock() }
        guard ensureDirectory(cacheDirectory) else { return }
        let url = cacheDirectory.appendingPathComponent(Self.fileName(for: path))
        do {
            try data.write(to: url, options: .atomic)
            try fileManager.setAttributes([.modificationDate: now()], ofItemAtPath: url.path)
        } catch {
            try? fileManager.removeItem(at: url)
            return
        }
        prune(keeping: url)
    }

    /// Drops expired entries and the oldest ones over the cap.
    func prune() {
        lock.lock()
        defer { lock.unlock() }
        prune(keeping: nil)
    }

    /// Total bytes in the cache folder.
    func cacheSize() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return entries().reduce(0) { $0 + $1.size }
    }

    private struct Entry {
        let url: URL
        let date: Date
        let size: Int
    }

    private func entries() -> [Entry] {
        let urls = (try? fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)) ?? []
        return urls.compactMap { url in
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else { return nil }
            let date = attributes[.modificationDate] as? Date ?? .distantPast
            let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
            return Entry(url: url, date: date, size: size)
        }
    }

    private func prune(keeping kept: URL?) {
        let current = now()
        var live: [Entry] = []
        for entry in entries() {
            if current.timeIntervalSince(entry.date) >= maxAge {
                try? fileManager.removeItem(at: entry.url)
            } else {
                live.append(entry)
            }
        }
        var total = live.reduce(0) { $0 + $1.size }
        guard total > maxBytes else { return }
        let keptPath = kept?.standardizedFileURL.path
        for entry in live.sorted(by: { $0.date < $1.date }) where total > maxBytes {
            if entry.url.standardizedFileURL.path == keptPath { continue }
            try? fileManager.removeItem(at: entry.url)
            total -= entry.size
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func ensureDirectory(_ url: URL) -> Bool {
        if fileManager.fileExists(atPath: url.path) { return true }
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Saved hadith

    /// Saved hadith, newest first.
    func bookmarks() -> [HadithBookmark] {
        lock.lock()
        defer { lock.unlock() }
        return loadIndex().sorted { $0.savedAt > $1.savedAt }
    }

    func isBookmarked(collection: String, number: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let key = HadithBookmark.key(collection: collection, number: number)
        return loadIndex().contains { $0.id == key }
    }

    /// Keeps the hadith on the device until removed. Replaces an earlier copy of the same reference.
    @discardableResult
    func addBookmark(_ hadith: Hadith, collection: String, number: String, collectionTitle: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard ensureDirectory(bookmarksDirectory),
              let data = try? JSONEncoder().encode(hadith)
        else { return false }
        let key = HadithBookmark.key(collection: collection, number: number)
        let url = bookmarksDirectory.appendingPathComponent(Self.fileName(for: key))
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return false
        }
        var index = loadIndex().filter { $0.id != key }
        index.append(HadithBookmark(collection: collection, number: number, collectionTitle: collectionTitle, savedAt: now()))
        saveIndex(index)
        return true
    }

    func removeBookmark(collection: String, number: String) {
        lock.lock()
        defer { lock.unlock() }
        let key = HadithBookmark.key(collection: collection, number: number)
        try? fileManager.removeItem(at: bookmarksDirectory.appendingPathComponent(Self.fileName(for: key)))
        saveIndex(loadIndex().filter { $0.id != key })
    }

    /// The saved copy of a hadith, readable offline.
    func bookmarkedHadith(collection: String, number: String) -> Hadith? {
        lock.lock()
        defer { lock.unlock() }
        let key = HadithBookmark.key(collection: collection, number: number)
        guard loadIndex().contains(where: { $0.id == key }) else { return nil }
        let url = bookmarksDirectory.appendingPathComponent(Self.fileName(for: key))
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Hadith.self, from: data)
    }

    private func loadIndex() -> [HadithBookmark] {
        guard let data = defaults.data(forKey: Self.bookmarksKey),
              let index = try? JSONDecoder().decode([HadithBookmark].self, from: data)
        else { return [] }
        return index
    }

    private func saveIndex(_ index: [HadithBookmark]) {
        guard let data = try? JSONEncoder().encode(index) else { return }
        defaults.set(data, forKey: Self.bookmarksKey)
    }
}
