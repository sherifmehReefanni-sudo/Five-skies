import SwiftUI
import XCTest
@testable import FiveSkies

/// Pure logic behind the welcome question.
final class WelcomeTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suiteName = "WelcomeTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    // MARK: - The welcome question

    func testThreeChoicesInOrderWithStableRawValues() {
        XCTAssertEqual(WelcomeIntent.allCases, [.exploring, .returning, .regular])
        XCTAssertEqual(WelcomeIntent.allCases.map(\.rawValue), ["exploring", "returning", "regular"])
        XCTAssertEqual(WelcomeIntent.question, "What brings you here?")
        XCTAssertEqual(WelcomeIntent.exploring.title, "I am new to Islam or exploring")
        XCTAssertEqual(WelcomeIntent.returning.title, "I am coming back to my practice")
        XCTAssertEqual(WelcomeIntent.regular.title, "I pray and read regularly")
    }

    func testKeyIsInTheBackedUpSettingsPrefix() {
        XCTAssertEqual(WelcomeIntent.storageKey, "settings.welcomeIntent")
        XCTAssertTrue(BackupService.isIncluded(WelcomeIntent.storageKey))
    }

    func testIdentifiersAreUniqueAndTheFirstKeepsTheOldOne() {
        XCTAssertEqual(WelcomeIntent.exploring.identifier, "firstRunNewToIslam")
        XCTAssertEqual(WelcomeIntent.returning.identifier, "welcomeChoice-returning")
        XCTAssertEqual(WelcomeIntent.regular.identifier, "welcomeChoice-regular")
        XCTAssertEqual(Set(WelcomeIntent.allCases.map(\.identifier)).count, 3)
        XCTAssertEqual(Set(WelcomeIntent.allCases.map(\.symbol)).count, 3)
    }

    func testOnlyExploringTurnsOnNewToIslam() {
        XCTAssertTrue(WelcomeIntent.exploring.turnsOnNewToIslam)
        XCTAssertFalse(WelcomeIntent.returning.turnsOnNewToIslam)
        XCTAssertFalse(WelcomeIntent.regular.turnsOnNewToIslam)
    }

    func testResolvedFollowsTheNewToIslamSetting() {
        // The setting on always means exploring.
        XCTAssertEqual(WelcomeIntent.resolved(storedRawValue: nil, newToIslam: true), .exploring)
        XCTAssertEqual(WelcomeIntent.resolved(storedRawValue: "regular", newToIslam: true), .exploring)
        XCTAssertEqual(WelcomeIntent.resolved(storedRawValue: "returning", newToIslam: true), .exploring)
        // The setting off: the stored answer, unless it was exploring (switched off later).
        XCTAssertNil(WelcomeIntent.resolved(storedRawValue: nil, newToIslam: false))
        XCTAssertNil(WelcomeIntent.resolved(storedRawValue: "exploring", newToIslam: false))
        XCTAssertEqual(WelcomeIntent.resolved(storedRawValue: "returning", newToIslam: false), .returning)
        XCTAssertEqual(WelcomeIntent.resolved(storedRawValue: "regular", newToIslam: false), .regular)
        // Unknown values are ignored.
        XCTAssertNil(WelcomeIntent.resolved(storedRawValue: "something", newToIslam: false))
        XCTAssertNil(WelcomeIntent.resolved(storedRawValue: "", newToIslam: false))
    }

    func testStoreRoundTripAndClear() {
        let store = WelcomeIntentStore(defaults: defaults)
        XCTAssertNil(store.storedIntent)
        XCTAssertNil(store.intent)
        store.setIntent(.returning)
        XCTAssertEqual(defaults.string(forKey: "settings.welcomeIntent"), "returning")
        XCTAssertEqual(WelcomeIntentStore(defaults: defaults).storedIntent, .returning)
        XCTAssertEqual(WelcomeIntentStore(defaults: defaults).intent, .returning)
        store.setIntent(nil)
        XCTAssertNil(defaults.object(forKey: "settings.welcomeIntent"))
        XCTAssertNil(store.intent)
    }

    func testStoreReadsTheExistingNewToIslamSetting() {
        let store = WelcomeIntentStore(defaults: defaults)
        let settings = AppSettings(defaults: defaults)
        // Someone who turned the switch on before this question existed counts as exploring.
        settings.newToIslam = true
        XCTAssertEqual(store.intent, .exploring)
        XCTAssertNil(store.storedIntent)
        // Choosing "regular" maps onto the same setting, as the first screen does.
        store.setIntent(.regular)
        settings.newToIslam = WelcomeIntent.regular.turnsOnNewToIslam
        XCTAssertEqual(store.intent, .regular)
        XCTAssertFalse(AppSettings(defaults: defaults).newToIslam)
        // Choosing "exploring" turns it on for the rest of the app.
        store.setIntent(.exploring)
        settings.newToIslam = WelcomeIntent.exploring.turnsOnNewToIslam
        XCTAssertTrue(AppSettings(defaults: defaults).newToIslam)
        XCTAssertEqual(store.intent, .exploring)
        // Switching it off in Settings later leaves the answer unknown, not "exploring".
        settings.newToIslam = false
        XCTAssertNil(store.intent)
    }

    func testWelcomeCopyIsPlainAndShort() {
        let banned = [
            "delve", "leverage", "robust", "seamless", "crucial", "pivotal", "elevate", "unlock",
            "journey", "showcase", "missed", "must", "should"
        ]
        var texts = WelcomeIntent.allCases.map(\.title) + [WelcomeIntent.question, WelcomeIntent.note]
        for page in OnboardingPage.allCases {
            texts += [page.title, page.message, page.primaryTitle, page.secondaryTitle ?? ""]
        }
        texts += [OnboardingPractice.before, OnboardingPractice.after, OnboardingPractice.markLabel, OnboardingPractice.unmarkLabel]
        for text in texts {
            XCTAssertFalse(text.contains("\u{2014}"), "No em dashes: \(text)")
            let words = text.lowercased().split { !$0.isLetter }.map(String.init)
            for word in banned {
                XCTAssertFalse(words.contains(word), "\"\(word)\" in: \(text)")
            }
        }
        for intent in WelcomeIntent.allCases {
            XCTAssertLessThanOrEqual(intent.title.count, 40, "Keep the choice short: \(intent.title)")
        }
        XCTAssertTrue(OnboardingPractice.before.contains("not saved"), "The practice star says that it stores nothing")
        XCTAssertEqual(OnboardingPage.done.title, "You are set")
        XCTAssertEqual(OnboardingPage.location.secondaryTitle, "Not now")
        XCTAssertEqual(OnboardingPage.alerts.secondaryTitle, "Not now")
    }
}
