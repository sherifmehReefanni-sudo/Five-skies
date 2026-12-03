import SwiftUI
import XCTest
@testable import FiveSkies

/// Pure logic behind the welcome question, the Today arcs, the new ornament and the skin cards.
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

    func testGentleStartForNewAndReturningPeople() {
        XCTAssertTrue(WelcomeIntent.exploring.prefersGentleStart)
        XCTAssertTrue(WelcomeIntent.returning.prefersGentleStart)
        XCTAssertFalse(WelcomeIntent.regular.prefersGentleStart)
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
        texts += FSSkin.allCases.flatMap { [SkinPreviewChoice.title(for: $0), SkinPreviewChoice.caption(for: $0)] }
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
        XCTAssertEqual(OnboardingPage.done.title, "You are set")
        XCTAssertEqual(OnboardingPage.location.secondaryTitle, "Not now")
        XCTAssertEqual(OnboardingPage.alerts.secondaryTitle, "Not now")
    }

    // MARK: - Today arcs

    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let components = DateComponents(year: 2026, month: 12, day: 3, hour: hour, minute: minute)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private var day: PrayerDay {
        PrayerDay(
            fajr: date(5),
            sunrise: date(6, 30),
            dhuhr: date(12),
            asr: date(15),
            maghrib: date(17),
            isha: date(19),
            tomorrowFajr: date(5).addingTimeInterval(86_400)
        )
    }

    func testPeriodStartIsTheLatestPrayerTimeAtOrBeforeNow() {
        XCTAssertEqual(TodayArcMath.periodStart(now: date(5), day: day), date(5))
        XCTAssertEqual(TodayArcMath.periodStart(now: date(9), day: day), date(5))
        XCTAssertEqual(TodayArcMath.periodStart(now: date(13), day: day), date(12))
        XCTAssertEqual(TodayArcMath.periodStart(now: date(18), day: day), date(17))
        XCTAssertEqual(TodayArcMath.periodStart(now: date(23), day: day), date(19))
        // Before Fajr: last night's Isha.
        XCTAssertEqual(TodayArcMath.periodStart(now: date(2), day: day), date(19).addingTimeInterval(-86_400))
    }

    func testPeriodProgressRunsFromZeroToOne() {
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(12), day: day), 0, accuracy: 0.0001)
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(13, 30), day: day), 0.5, accuracy: 0.0001)
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(8, 30), day: day), 0.5, accuracy: 0.0001)
        // After Isha it counts towards tomorrow's Fajr: 19:00 to 05:00, at midnight.
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(19).addingTimeInterval(5 * 3600), day: day), 0.5, accuracy: 0.0001)
        // Before Fajr it counts from last night's Isha.
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(0), day: day), 0.5, accuracy: 0.0001)
        for hour in 0..<24 {
            let value = TodayArcMath.periodProgress(now: date(hour, 17), day: day)
            XCTAssertGreaterThanOrEqual(value, 0)
            XCTAssertLessThanOrEqual(value, 1)
        }
    }

    func testPeriodProgressIsZeroForABrokenDay() {
        let flat = PrayerDay(
            fajr: date(5), sunrise: date(5), dhuhr: date(5), asr: date(5),
            maghrib: date(5), isha: date(5), tomorrowFajr: date(5)
        )
        XCTAssertEqual(TodayArcMath.periodProgress(now: date(5), day: flat), 0)
        XCTAssertEqual(TodayArcMath.dayShare(of: date(5), day: flat), 0.5)
    }

    func testPrayerTicksRiseInOrderAlongTheDayArc() {
        let shares = Prayer.allCases.map { TodayArcMath.dayShare(of: day.time(of: $0), day: day) }
        XCTAssertEqual(shares, shares.sorted())
        XCTAssertEqual(Set(shares).count, shares.count)
        XCTAssertEqual(shares.first ?? -1, TodayArcMath.firstTick, accuracy: 0.0001)
        XCTAssertEqual(shares.last ?? -1, TodayArcMath.lastTick, accuracy: 0.0001)
        XCTAssertEqual(TodayArcMath.dayShare(of: date(12), day: day), 0.5, accuracy: 0.0001)
    }

    func testMarkerRestsAtAFootAtNight() {
        XCTAssertEqual(TodayArcMath.nowShare(now: date(3), day: day), 0)
        XCTAssertEqual(TodayArcMath.nowShare(now: date(22), day: day), 1)
        XCTAssertEqual(TodayArcMath.nowShare(now: date(12), day: day), 0.5, accuracy: 0.0001)
        XCTAssertEqual(TodayArcMath.nowShare(now: date(5), day: day), TodayArcMath.firstTick, accuracy: 0.0001)
    }

    func testArcPointsStandOnTheBaseAndPeakInTheMiddle() {
        let left = TodayArcMath.arcPoint(share: 0, left: 20, right: 320, base: 300, peak: 100)
        let middle = TodayArcMath.arcPoint(share: 0.5, left: 20, right: 320, base: 300, peak: 100)
        let right = TodayArcMath.arcPoint(share: 1, left: 20, right: 320, base: 300, peak: 100)
        XCTAssertEqual(left.x, 20, accuracy: 0.001)
        XCTAssertEqual(left.y, 300, accuracy: 0.001)
        XCTAssertEqual(middle.x, 170, accuracy: 0.001)
        XCTAssertEqual(middle.y, 100, accuracy: 0.001)
        XCTAssertEqual(right.x, 320, accuracy: 0.001)
        XCTAssertEqual(right.y, 300, accuracy: 0.001)
        // Out of range shares are held at the feet.
        XCTAssertEqual(TodayArcMath.arcPoint(share: -2, left: 20, right: 320, base: 300, peak: 100).x, 20, accuracy: 0.001)
        XCTAssertEqual(TodayArcMath.arcPoint(share: 7, left: 20, right: 320, base: 300, peak: 100).x, 320, accuracy: 0.001)
    }

    func testDayArcShapeEndsAtTheMarker() {
        let rect = CGRect(x: 0, y: 0, width: 390, height: 440)
        let shape = TodayDayArcShape(upTo: 0.4, topClear: 120, bottomClear: 150)
        let marker = TodayDayArcShape.point(share: 0.4, in: rect, topClear: 120, bottomClear: 150)
        let end = shape.path(in: rect).currentPoint
        XCTAssertEqual(end?.x ?? -1, marker.x, accuracy: 0.01)
        XCTAssertEqual(end?.y ?? -1, marker.y, accuracy: 0.01)
        XCTAssertTrue(TodayDayArcShape(upTo: 0, topClear: 120, bottomClear: 150).path(in: rect).isEmpty)
        let full = TodayDayArcShape(upTo: 1, topClear: 120, bottomClear: 150).path(in: rect).boundingRect
        XCTAssertEqual(full.minY, 120, accuracy: 0.5)
        XCTAssertEqual(full.maxY, 290, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(full.minX, 21.9)
        XCTAssertLessThanOrEqual(full.maxX, 368.1)
    }

    func testSunByDayCrescentAtNightAndOnFixedThemes() {
        XCTAssertTrue(TodayArcMath.showsSun(phase: .dhuhr, isFixedTheme: false))
        XCTAssertTrue(TodayArcMath.showsSun(phase: .asr, isFixedTheme: false))
        XCTAssertTrue(TodayArcMath.showsSun(phase: .maghrib, isFixedTheme: false))
        XCTAssertFalse(TodayArcMath.showsSun(phase: .fajr, isFixedTheme: false))
        XCTAssertFalse(TodayArcMath.showsSun(phase: .isha, isFixedTheme: false))
        for phase in Prayer.allCases {
            XCTAssertFalse(TodayArcMath.showsSun(phase: phase, isFixedTheme: true))
            XCTAssertFalse(TodayClouds.isShown(phase: phase, isFixedTheme: true))
        }
        XCTAssertTrue(TodayClouds.isShown(phase: .dhuhr, isFixedTheme: false))
        XCTAssertTrue(TodayClouds.isShown(phase: .asr, isFixedTheme: false))
        XCTAssertFalse(TodayClouds.isShown(phase: .isha, isFixedTheme: false))
        XCTAssertFalse(TodayClouds.isShown(phase: .maghrib, isFixedTheme: false))
    }

    func testHeroShadeKeepsWhiteLargeTextReadableOnTheWarmestSkyBand() {
        // The sunset sky's orange band, under the hero's 12 percent tint and the shade at half strength.
        func mix(_ top: UInt32, over bottom: UInt32, _ alpha: Double) -> UInt32 {
            func channel(_ shift: UInt32) -> UInt32 {
                let a = Double((top >> shift) & 0xFF)
                let b = Double((bottom >> shift) & 0xFF)
                return UInt32((a * alpha + b * (1 - alpha)).rounded()) << shift
            }
            return channel(16) | channel(8) | channel(0)
        }
        let tinted = mix(0x0F1B3D, over: 0xF39A5B, 0.12)
        let shaded = mix(0x0A0F24, over: tinted, TodayHeroShade.strength * 0.6)
        XCTAssertGreaterThanOrEqual(FSContrast.ratio(0xFFFFFF, shaded), 2.4)
        XCTAssertGreaterThan(FSContrast.ratio(0xFFFFFF, shaded), FSContrast.ratio(0xFFFFFF, tinted))
        // The dusk band where the headline sits clears the large text level.
        let dusk = mix(0x0A0F24, over: mix(0x0F1B3D, over: 0xC66B7A, 0.18), TodayHeroShade.strength)
        XCTAssertGreaterThanOrEqual(FSContrast.ratio(0xFFFFFF, dusk), 4.5)
    }

    // MARK: - Ornament

    func testStarAndRosetteGeometry() {
        XCTAssertEqual(FSOrnamentGeometry.squareCount(folds: 8), 2)
        XCTAssertEqual(FSOrnamentGeometry.squareCount(folds: 12), 3)
        XCTAssertEqual(FSOrnamentGeometry.squareCount(folds: 16), 4)
        XCTAssertEqual(FSOrnamentGeometry.squareCount(folds: 10), 0)
        XCTAssertEqual(FSOrnamentGeometry.squareCount(folds: 4), 0)
        // The eight point star made by joining every third corner.
        XCTAssertEqual(
            Double(FSOrnamentGeometry.starInnerRatio(points: 8, skip: 3)),
            cos(3 * Double.pi / 8) / cos(2 * Double.pi / 8),
            accuracy: 0.0001
        )
        XCTAssertEqual(FSOrnamentGeometry.starInnerRatio(points: 4, skip: 2), 0.5)
        XCTAssertEqual(FSOrnamentGeometry.starInnerRatio(points: 8, skip: 4), 0.5)
        for points in [8, 10, 12, 16] {
            let ratio = FSOrnamentGeometry.starInnerRatio(points: points, skip: max(2, points * 3 / 8))
            XCTAssertGreaterThan(ratio, 0.2)
            XCTAssertLessThan(ratio, 1)
        }
    }

    func testEveryOrnamentDrawsInsideItsFrame() {
        let rect = CGRect(x: 10, y: 20, width: 200, height: 60)
        let square = CGRect(x: 10, y: 20, width: 80, height: 80)
        let paths: [(String, Path, CGRect)] = [
            ("rosette 12", FSRosette12().path(in: square), square),
            ("rosette 16", FSRosette16().path(in: square), square),
            ("rosette 10", FSFoldRosette(folds: 10).path(in: square), square),
            ("girih", FSGirihBand().path(in: rect), rect),
            ("girih 12", FSGirihBand(points: 12).path(in: rect), rect),
            ("scallop lines", FSScallopEdge(tiers: 3).path(in: rect), rect),
            ("scallop fill", FSScallopEdge(closed: true).path(in: rect), rect),
            ("floral lines", FSFloralStripLines().path(in: rect), rect),
            ("floral blooms", FSFloralStripBlooms().path(in: rect), rect),
            ("crescent", FSCrescent().path(in: square), square),
            ("lantern glass", FSLanternGlass().path(in: square), square),
            ("arch top", TodayArchTop().path(in: rect), rect)
        ]
        for (name, path, frame) in paths {
            XCTAssertFalse(path.isEmpty, "\(name) drew nothing")
            let bounds = path.boundingRect
            XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(bounds), "\(name) leaves its frame: \(bounds)")
        }
        for variant in FSSkylineVariant.allCases {
            let path = FSSkyline(variant: variant, seed: 3).path(in: rect)
            XCTAssertFalse(path.isEmpty)
            let bounds = path.boundingRect
            XCTAssertEqual(bounds.maxY, rect.maxY, accuracy: 0.5, "\(variant) stands on the foot")
            XCTAssertEqual(bounds.minX, rect.minX, accuracy: 0.5)
            XCTAssertEqual(bounds.maxX, rect.maxX, accuracy: 0.5)
            XCTAssertGreaterThanOrEqual(bounds.minY, rect.minY - 0.5, "\(variant) is taller than its frame")
        }
        XCTAssertFalse(FSLantern().path(in: square).isEmpty)
    }

    func testSkylineIsStableForASeedAndCached() {
        let rect = CGRect(x: 0, y: 0, width: 300, height: 100)
        let first = FSSkyline(variant: .city, seed: 5).path(in: rect).boundingRect
        let again = FSSkyline(variant: .city, seed: 5).path(in: rect).boundingRect
        XCTAssertEqual(first, again)
        let before = FSPathCache.shared.count
        _ = FSSkyline(variant: .city, seed: 5).path(in: rect)
        _ = FSRosette16().path(in: rect)
        _ = FSRosette16().path(in: rect.insetBy(dx: 10, dy: 10))
        XCTAssertLessThanOrEqual(FSPathCache.shared.count, before + 1)
        var built = 0
        for _ in 0..<3 {
            _ = FSPathCache.shared.unitPath("WelcomeTests-probe") {
                built += 1
                return Path(CGRect(x: 0, y: 0, width: 1, height: 1))
            }
        }
        XCTAssertEqual(built, 1)
    }

    func testCrescentIsThinnerThanItsDisc() {
        let square = CGRect(x: 0, y: 0, width: 100, height: 100)
        let crescent = FSCrescent(turn: 0).path(in: square)
        // The middle of the disc is cut away; the back of the crescent is kept.
        XCTAssertFalse(crescent.contains(CGPoint(x: 60, y: 50)))
        XCTAssertTrue(crescent.contains(CGPoint(x: 6, y: 50)))
        // A cut that cannot cross the disc falls back to the whole disc.
        let disc = FSCrescent(thickness: 0.01, cut: 0.5).path(in: square)
        XCTAssertTrue(disc.contains(CGPoint(x: 50, y: 50)))
    }

    func testGlowAndTextureRules() {
        XCTAssertEqual(FSGlow.opacity(skin: .mihrab, increasedContrast: true), 0)
        XCTAssertEqual(FSGlow.opacity(skin: .iznik, increasedContrast: true), 0)
        XCTAssertGreaterThan(
            FSGlow.opacity(skin: .mihrab, increasedContrast: false),
            FSGlow.opacity(skin: .iznik, increasedContrast: false)
        )
        XCTAssertLessThan(FSGlow.radius(skin: .iznik, base: 10), FSGlow.radius(skin: .mihrab, base: 10))
        XCTAssertTrue(FSTextureRule.isShown(reduceTransparency: false, increasedContrast: false))
        XCTAssertFalse(FSTextureRule.isShown(reduceTransparency: true, increasedContrast: false))
        XCTAssertFalse(FSTextureRule.isShown(reduceTransparency: false, increasedContrast: true))
        XCTAssertEqual(FSTextureRule.speckCount(width: 0, height: 800), 0)
        XCTAssertLessThanOrEqual(FSTextureRule.speckCount(width: 4000, height: 4000), 420)
        XCTAssertGreaterThan(FSTextureRule.speckCount(width: 390, height: 844), 100)
    }

    // MARK: - Themes

    func testSkinCardsPickTheFixedAppearance() {
        XCTAssertEqual(SkinPreviewChoice.appearance(for: .mihrab), .dark)
        XCTAssertEqual(SkinPreviewChoice.appearance(for: .iznik), .light)
        for skin in FSSkin.allCases {
            let appearance = SkinPreviewChoice.appearance(for: skin)
            XCTAssertEqual(appearance.skin(systemIsDark: true), skin)
            XCTAssertEqual(appearance.skin(systemIsDark: false), skin)
            XCTAssertTrue(SkinPreviewChoice.isChosen(skin, appearance: appearance))
            XCTAssertFalse(SkinPreviewChoice.isChosen(skin, appearance: .auto))
        }
        XCTAssertFalse(SkinPreviewChoice.isChosen(.mihrab, appearance: .light))
        XCTAssertFalse(SkinPreviewChoice.isChosen(.iznik, appearance: .dark))
    }
}
