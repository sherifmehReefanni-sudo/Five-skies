import XCTest
@testable import FiveSkies

/// Round D1: the notice for reading aids that are switched on but not downloaded, and the
/// rule that opening a Learn screen never changes the Reading sheet switches.
final class AyahAidsGapTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "AyahAidsGapTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func notice(
        connected: Bool = true,
        meaningOn: Bool = true,
        meaningReady: Bool = false,
        transliterationOn: Bool = true,
        transliterationReady: Bool = false,
        downloading: Bool = false,
        failed: Bool = false
    ) -> ReadingAidsGap.Notice {
        ReadingAidsGap.notice(
            connected: connected,
            meaningOn: meaningOn,
            meaningReady: meaningReady,
            transliterationOn: transliterationOn,
            transliterationReady: transliterationReady,
            downloading: downloading,
            failed: failed
        )
    }

    // MARK: - Notice

    func testBothMissing() {
        XCTAssertEqual(notice(), .missing(meaning: true, transliteration: true))
    }

    func testNothingWithoutRelay() {
        XCTAssertEqual(notice(connected: false), ReadingAidsGap.Notice.none)
    }

    func testNothingWhenBothAreReady() {
        XCTAssertEqual(notice(meaningReady: true, transliterationReady: true), ReadingAidsGap.Notice.none)
        XCTAssertEqual(notice(meaningReady: true, transliterationReady: true, failed: true), ReadingAidsGap.Notice.none)
    }

    func testAnAidTurnedOffIsNeverMissing() {
        XCTAssertEqual(notice(meaningOn: false, transliterationOn: false), ReadingAidsGap.Notice.none)
        XCTAssertEqual(notice(transliterationOn: false), .missing(meaning: true, transliteration: false))
        XCTAssertEqual(notice(meaningOn: false), .missing(meaning: false, transliteration: true))
        XCTAssertEqual(notice(meaningOn: false, transliterationReady: true), ReadingAidsGap.Notice.none)
    }

    func testDownloadingComesBeforeFailed() {
        XCTAssertEqual(notice(downloading: true), .downloading)
        XCTAssertEqual(notice(downloading: true, failed: true), .downloading)
        XCTAssertEqual(notice(failed: true), .failed)
    }

    func testMessages() {
        XCTAssertEqual(
            ReadingAidsGap.message(meaning: true, transliteration: true),
            "Meaning and transliteration are not downloaded yet."
        )
        XCTAssertEqual(ReadingAidsGap.message(meaning: true, transliteration: false), "The meaning is not downloaded yet.")
        XCTAssertEqual(
            ReadingAidsGap.message(meaning: false, transliteration: true),
            "The transliteration is not downloaded yet."
        )
    }

    // MARK: - Steps

    func testFirstRunDoesTheFullSetup() {
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: false, meaningOn: false, transliterationOn: false), [.fullSetup])
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: false, meaningOn: true, transliterationOn: true), [.fullSetup])
    }

    func testAfterSetupOnlyAidsThatAreOn() {
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: true, meaningOn: true, transliterationOn: true), [.meaning, .transliteration])
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: true, meaningOn: true, transliterationOn: false), [.meaning])
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: true, meaningOn: false, transliterationOn: true), [.transliteration])
        XCTAssertEqual(ReadingAidsGap.steps(setupDone: true, meaningOn: false, transliterationOn: false), [])
    }

    // MARK: - Store

    @MainActor
    func testFillKeepsSwitchesOffAfterSetup() async {
        defaults.set(true, forKey: TranslationStore.readingAidsSetupKey)
        defaults.set(false, forKey: ReadingPreferences.showsTranslationKey)
        let store = TranslationStore(client: nil, engine: nil, defaults: defaults, autostart: false)
        XCTAssertFalse(store.showsTransliteration)

        await store.fillMissingReadingAids(defaults: defaults)

        XCTAssertFalse(store.showsTransliteration)
        XCTAssertFalse(defaults.bool(forKey: TranslationStore.transliterationOnKey))
        XCTAssertEqual(defaults.object(forKey: ReadingPreferences.showsTranslationKey) as? Bool, false)
    }

    @MainActor
    func testFillDoesTheSetupWhenItNeverRan() async {
        let store = TranslationStore(client: nil, engine: nil, defaults: defaults, autostart: false)

        await store.fillMissingReadingAids(defaults: defaults)

        XCTAssertTrue(store.showsTransliteration)
        XCTAssertEqual(defaults.object(forKey: ReadingPreferences.showsTranslationKey) as? Bool, true)
        // Without a relay the setup has not run online, so it is tried again later.
        XCTAssertFalse(defaults.bool(forKey: TranslationStore.readingAidsSetupKey))
    }
}
