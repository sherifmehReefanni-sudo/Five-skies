import XCTest
@testable import FiveSkies

final class MemorizeTests: XCTestCase {
    // MARK: - Progress store

    private func makeDefaults(file: StaticString = #filePath, line: UInt = #line) throws -> (UserDefaults, String) {
        let suite = "MemorizeTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite), file: file, line: line)
        return (defaults, suite)
    }

    @MainActor
    func testProgressRoundTrip() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = MemorizeProgressStore(defaults: defaults)
        XCTAssertNil(store.status(for: AyahRef(sura: 2, aya: 255)))
        store.mark(AyahRef(sura: 2, aya: 255), as: .known)
        store.mark(AyahRef(sura: 1, aya: 1), as: .learning)
        store.mark(AyahRef(sura: 1, aya: 2), as: .known)

        let reloaded = MemorizeProgressStore(defaults: defaults)
        XCTAssertEqual(reloaded.status(for: AyahRef(sura: 2, aya: 255)), .known)
        XCTAssertEqual(reloaded.status(for: AyahRef(sura: 1, aya: 1)), .learning)
        XCTAssertEqual(reloaded.status(for: AyahRef(sura: 1, aya: 2)), .known)
        XCTAssertNil(reloaded.status(for: AyahRef(sura: 1, aya: 3)))
    }

    @MainActor
    func testMarkingAgainReplacesAndClearRemoves() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = MemorizeProgressStore(defaults: defaults)
        let ref = AyahRef(sura: 112, aya: 1)
        store.mark(ref, as: .learning)
        store.mark(ref, as: .known)
        XCTAssertEqual(MemorizeProgressStore(defaults: defaults).status(for: ref), .known)
        store.clear(ref)
        XCTAssertNil(MemorizeProgressStore(defaults: defaults).status(for: ref))
    }

    @MainActor
    func testKnownCountOnlyCountsKnownInRange() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = MemorizeProgressStore(defaults: defaults)
        store.mark(AyahRef(sura: 1, aya: 1), as: .known)
        store.mark(AyahRef(sura: 1, aya: 2), as: .learning)
        store.mark(AyahRef(sura: 1, aya: 3), as: .known)
        store.mark(AyahRef(sura: 2, aya: 1), as: .known)
        let refs = MemorizeText.refs(sura: 1, range: 1...7)
        XCTAssertEqual(refs.count, 7)
        XCTAssertEqual(store.knownCount(in: refs), 2)
    }

    @MainActor
    func testStoredJSONHoldsOnlyNumbersStatusAndDates() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = MemorizeProgressStore(defaults: defaults)
        store.mark(AyahRef(sura: 3, aya: 4), as: .learning)
        store.mark(AyahRef(sura: 3, aya: 5), as: .known)
        let data = try XCTUnwrap(defaults.data(forKey: MemorizeProgressStore.storageKey))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(json.count, 2)
        let first = try XCTUnwrap(json.first)
        XCTAssertEqual(first["sura"] as? Int, 3)
        XCTAssertEqual(first["aya"] as? Int, 4)
        XCTAssertEqual(first["status"] as? String, "learning")
        // A learning entry keeps the original format exactly.
        XCTAssertEqual(Set(first.keys), ["sura", "aya", "status"])
        // A known entry adds its review schedule, as numbers and dates only.
        let second = try XCTUnwrap(json.last)
        XCTAssertEqual(second["aya"] as? Int, 5)
        XCTAssertEqual(second["status"] as? String, "known")
        XCTAssertEqual(Set(second.keys), ["sura", "aya", "status", "knownSince", "reviewStage", "nextReview"])
        XCTAssertEqual(second["reviewStage"] as? Int, 0)
    }

    @MainActor
    func testCorruptDataLoadsEmpty() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("not json".utf8), forKey: MemorizeProgressStore.storageKey)
        XCTAssertTrue(MemorizeProgressStore(defaults: defaults).statuses.isEmpty)
    }
}
