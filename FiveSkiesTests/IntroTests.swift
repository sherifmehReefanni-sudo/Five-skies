import SwiftUI
import XCTest
@testable import FiveSkies

final class IntroTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A plain open from the app icon with nothing in the way: the moment plays.
    private func inputs(
        isColdLaunch: Bool = true,
        isEnabled: Bool = true,
        lastShown: Date? = nil,
        source: IntroLaunchSource = .icon,
        arguments: [String] = ["FiveSkies"],
        isUnitTestHost: Bool = false,
        isFirstRunPending: Bool = false,
        reduceMotion: Bool = false
    ) -> IntroPolicy.Inputs {
        IntroPolicy.Inputs(
            isColdLaunch: isColdLaunch,
            isEnabled: isEnabled,
            lastShown: lastShown,
            now: now,
            source: source,
            arguments: arguments,
            isUnitTestHost: isUnitTestHost,
            isFirstRunPending: isFirstRunPending,
            reduceMotion: reduceMotion
        )
    }

    // MARK: - Policy

    func testPlainColdLaunchPlays() {
        XCTAssertEqual(IntroPolicy.decide(inputs()), .animated)
        XCTAssertTrue(IntroPolicy.decide(inputs()).isShown)
    }

    func testReturningFromTheBackgroundNeverShows() {
        XCTAssertEqual(IntroPolicy.decide(inputs(isColdLaunch: false)), .skip(.notColdLaunch))
        XCTAssertEqual(
            IntroPolicy.decide(inputs(isColdLaunch: false, arguments: ["FiveSkies", IntroPolicy.showArgument])),
            .skip(.notColdLaunch)
        )
    }

    func testTheSettingTurnsItOff() {
        XCTAssertEqual(IntroPolicy.decide(inputs(isEnabled: false)), .skip(.turnedOff))
    }

    func testFirstRunWelcomeComesInstead() {
        XCTAssertEqual(IntroPolicy.decide(inputs(isFirstRunPending: true)), .skip(.firstRun))
    }

    func testOnlyAPlainOpenShowsIt() {
        for source in IntroLaunchSource.allCases where source != .icon {
            XCTAssertEqual(
                IntroPolicy.decide(inputs(source: source)),
                .skip(.openedFromElsewhere),
                "source \(source.rawValue)"
            )
        }
    }

    func testAtMostOnceEveryFourHours() {
        let justUnder = now.addingTimeInterval(-(IntroPolicy.minimumGap - 1))
        let exactly = now.addingTimeInterval(-IntroPolicy.minimumGap)
        let minuteAgo = now.addingTimeInterval(-60)
        XCTAssertEqual(IntroPolicy.minimumGap, 14_400)
        XCTAssertEqual(IntroPolicy.decide(inputs(lastShown: minuteAgo)), .skip(.shownRecently))
        XCTAssertEqual(IntroPolicy.decide(inputs(lastShown: justUnder)), .skip(.shownRecently))
        XCTAssertEqual(IntroPolicy.decide(inputs(lastShown: exactly)), .animated)
        XCTAssertEqual(IntroPolicy.decide(inputs(lastShown: now.addingTimeInterval(-86_400))), .animated)
    }

    func testAClockSetBackCannotLockItOut() {
        let future = now.addingTimeInterval(3_600)
        XCTAssertTrue(IntroPolicy.gapHasPassed(lastShown: future, now: now))
        XCTAssertEqual(IntroPolicy.decide(inputs(lastShown: future)), .animated)
        XCTAssertTrue(IntroPolicy.gapHasPassed(lastShown: nil, now: now))
        XCTAssertFalse(IntroPolicy.gapHasPassed(lastShown: now, now: now))
    }

    func testUnitTestHostNeverShowsEvenWhenForced() {
        XCTAssertEqual(IntroPolicy.decide(inputs(isUnitTestHost: true)), .skip(.unitTestHost))
        XCTAssertEqual(
            IntroPolicy.decide(inputs(arguments: ["FiveSkies", IntroPolicy.showArgument], isUnitTestHost: true)),
            .skip(.unitTestHost)
        )
    }

    func testEveryUITestLaunchSkipsIt() {
        let launches: [[String]] = [
            ["FiveSkies", "-FSSkin", "iznik", "-FSFixedPhase", "isha"],
            ["FiveSkies", "-FSSkin", "mihrab", "-FSFixedPhase", "isha"],
            ["FiveSkies", "-FSSkin", "iznik", "-FSFixedPhase", "dhuhr", "-FSAnimate"],
            ["FiveSkies", "-FSSkin", "iznik", "-FSFixedPhase", "isha", "-FSShowOnboarding"],
            ["FiveSkies", "-FSOpenTab", "qibla"],
            ["FiveSkies", "-FSSkin", "iznik"]
        ]
        for arguments in launches {
            XCTAssertEqual(IntroPolicy.decide(inputs(arguments: arguments)), .skip(.testLaunch), "\(arguments)")
        }
        // Arguments the system adds itself are not test hooks.
        XCTAssertFalse(IntroPolicy.isTestLaunch(arguments: ["FiveSkies", "-NSDocumentRevisionsDebugMode", "YES"]))
        XCTAssertEqual(
            IntroPolicy.decide(inputs(arguments: ["FiveSkies", "-AppleLanguages", "(en)"])),
            .animated
        )
    }

    func testShowArgumentForcesItPastSettingSourceAndGap() {
        let forced = ["FiveSkies", "-FSSkin", "iznik", IntroPolicy.showArgument, MotionPolicy.animateArgument]
        let decision = IntroPolicy.decide(inputs(
            isEnabled: false,
            lastShown: now.addingTimeInterval(-10),
            source: .notification,
            arguments: forced,
            isFirstRunPending: true
        ))
        XCTAssertEqual(decision, .animated)
        XCTAssertFalse(IntroPolicy.recordsShowing(arguments: forced))
        XCTAssertTrue(IntroPolicy.recordsShowing(arguments: ["FiveSkies"]))
    }

    func testReduceMotionGivesTheStillFrame() {
        XCTAssertEqual(IntroPolicy.decide(inputs(reduceMotion: true)), .still)
        XCTAssertTrue(IntroPolicy.decide(inputs(reduceMotion: true)).isShown)
    }

    func testScreenshotModeGivesTheStillFrameUnlessAnimateIsPassed() {
        let fixed = ["FiveSkies", LaunchOptions.fixedPhaseArgument, "isha", IntroPolicy.showArgument]
        XCTAssertEqual(IntroPolicy.decide(inputs(arguments: fixed)), .still)
        XCTAssertEqual(
            IntroPolicy.decide(inputs(arguments: fixed + [MotionPolicy.animateArgument])),
            .animated
        )
        XCTAssertEqual(
            IntroPolicy.decide(inputs(arguments: fixed + [MotionPolicy.animateArgument], reduceMotion: true)),
            .still
        )
    }

    func testHoldNeedsTheShowArgument() {
        XCTAssertTrue(IntroPolicy.holdsUntilTapped(arguments: [IntroPolicy.showArgument, IntroPolicy.holdArgument]))
        XCTAssertFalse(IntroPolicy.holdsUntilTapped(arguments: [IntroPolicy.holdArgument]))
        XCTAssertFalse(IntroPolicy.holdsUntilTapped(arguments: [IntroPolicy.showArgument]))
    }

    func testDurationsFromTheBrief() {
        XCTAssertEqual(IntroPolicy.animatedDuration, 1.6, accuracy: 0.0001)
        XCTAssertEqual(IntroPolicy.stillDuration, 0.6, accuracy: 0.0001)
        XCTAssertLessThan(IntroPolicy.handoverDuration, IntroPolicy.animatedDuration / 2)
        XCTAssertLessThanOrEqual(IntroPolicy.skipFadeDuration, 0.2)
    }

    // MARK: - Launch source

    func testClassifyPicksTheMostSpecificSource() {
        func classify(_ notification: Bool, _ url: Bool, _ shortcut: Bool, _ activity: Bool) -> IntroLaunchSource {
            IntroLaunchSource.classify(
                hasNotification: notification,
                hasURL: url,
                hasShortcut: shortcut,
                hasActivity: activity
            )
        }
        XCTAssertEqual(classify(false, false, false, false), .icon)
        XCTAssertEqual(classify(true, false, false, false), .notification)
        XCTAssertEqual(classify(false, true, false, false), .deepLink)
        XCTAssertEqual(classify(false, false, true, false), .shortcut)
        XCTAssertEqual(classify(false, false, false, true), .activity)
        XCTAssertEqual(classify(true, true, true, true), .notification)
        XCTAssertEqual(classify(false, true, true, true), .deepLink)
    }

    func testRecorderKeepsTheFirstOutsideSource() {
        let recorder = IntroLaunchRecorder()
        XCTAssertEqual(recorder.source, .icon)
        recorder.note(.icon)
        XCTAssertEqual(recorder.source, .icon)
        recorder.note(.notification)
        recorder.note(.icon)
        recorder.note(.deepLink)
        XCTAssertEqual(recorder.source, .notification)
    }

    // MARK: - Greeting

    func testGreetingByHour() {
        XCTAssertEqual(IntroGreeting.text(hour: 5), "Good morning")
        XCTAssertEqual(IntroGreeting.text(hour: 11), "Good morning")
        XCTAssertEqual(IntroGreeting.text(hour: 12), "Good afternoon")
        XCTAssertEqual(IntroGreeting.text(hour: 16), "Good afternoon")
        XCTAssertEqual(IntroGreeting.text(hour: 17), "Good evening")
        XCTAssertEqual(IntroGreeting.text(hour: 23), "Good evening")
        XCTAssertEqual(IntroGreeting.text(hour: 0), "Good evening")
        XCTAssertEqual(IntroGreeting.text(hour: 4), "Good evening")
    }

    func testGreetingUsesTheCalendarsTimeZone() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 3
        parts.hour = 9
        guard let nine = calendar.date(from: parts) else {
            XCTFail("no date")
            return
        }
        XCTAssertEqual(IntroGreeting.text(at: nine, calendar: calendar), "Good morning")
        var later = calendar
        later.timeZone = TimeZone(secondsFromGMT: 9 * 3_600) ?? calendar.timeZone
        XCTAssertEqual(IntroGreeting.text(at: nine, calendar: later), "Good evening")
    }

    // MARK: - Store

    func testStoreDefaultsAndRoundTrip() {
        let suite = "IntroTests.store"
        guard let defaults = UserDefaults(suiteName: suite) else {
            XCTFail("no suite")
            return
        }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = IntroStore(defaults: defaults)
        XCTAssertTrue(store.isEnabled)
        XCTAssertNil(store.lastShown)

        store.setEnabled(false)
        XCTAssertFalse(store.isEnabled)
        store.setEnabled(true)
        XCTAssertTrue(store.isEnabled)

        store.noteShown(at: now)
        XCTAssertEqual(store.lastShown?.timeIntervalSince1970 ?? 0, now.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(IntroStore.enabledKey, "intro.enabled")
        XCTAssertEqual(IntroStore.lastShownKey, "intro.lastShown")
    }

    // MARK: - Timeline

    func testSpansStayInsideTheBuildAndRunForwards() {
        for span in IntroTimeline.all {
            XCTAssertGreaterThanOrEqual(span.start, 0)
            XCTAssertLessThanOrEqual(span.end, 1)
            XCTAssertLessThan(span.start, span.end)
        }
        // The picture is drawn before the words arrive, and the greeting follows the name.
        XCTAssertLessThan(IntroTimeline.line.start, IntroTimeline.name.start)
        XCTAssertLessThan(IntroTimeline.rosette.start, IntroTimeline.celestial.start)
        XCTAssertLessThan(IntroTimeline.name.start, IntroTimeline.greeting.start)
    }

    func testEverythingIsFinishedAtTheStillFrame() {
        for span in IntroTimeline.all {
            XCTAssertEqual(IntroTimeline.eased(1, in: span), 1, accuracy: 0.0001)
        }
        for index in 0..<IntroLayout.starCount {
            let shown = IntroTimeline.staggered(1, in: IntroTimeline.stars, index: index, count: IntroLayout.starCount)
            XCTAssertEqual(shown, 1, accuracy: 0.0001)
        }
        XCTAssertEqual(IntroTimeline.eased(0, in: IntroTimeline.name), 0, accuracy: 0.0001)
    }

    func testShareAndEasing() {
        let span = IntroTimeline.Span(start: 0.2, end: 0.6)
        XCTAssertEqual(IntroTimeline.share(0.1, in: span), 0, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.share(0.4, in: span), 0.5, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.share(0.9, in: span), 1, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.easeOut(0), 0, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.easeOut(1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(IntroTimeline.easeOut(0.5), 0.5)
        XCTAssertEqual(IntroTimeline.easeInOut(0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.easeInOut(-1), 0, accuracy: 0.0001)
        XCTAssertEqual(IntroTimeline.easeInOut(2), 1, accuracy: 0.0001)
    }

    func testStaggeredItemsAppearInOrder() {
        let span = IntroTimeline.bands
        let middle = (span.start + span.end) / 2
        var previous = 2.0
        for index in 0..<5 {
            let shown = IntroTimeline.staggered(middle, in: span, index: index, count: 5)
            XCTAssertLessThanOrEqual(shown, previous)
            previous = shown
        }
        XCTAssertGreaterThan(IntroTimeline.staggered(middle, in: span, index: 0, count: 5), 0.9)
        XCTAssertEqual(IntroTimeline.staggered(middle, in: span, index: 4, count: 5), 0, accuracy: 0.0001)
        XCTAssertEqual(
            IntroTimeline.staggered(0.5, in: span, index: 0, count: 1),
            IntroTimeline.eased(0.5, in: span),
            accuracy: 0.0001
        )
    }

    // MARK: - Layout

    func testArchIsCentredAndCapped() {
        let phone = CGSize(width: 393, height: 852)
        let arch = IntroLayout.archRect(in: phone)
        XCTAssertEqual(arch.midX, phone.width / 2, accuracy: 0.001)
        XCTAssertEqual(arch.midY, phone.height * 0.4, accuracy: 0.001)
        XCTAssertEqual(arch.width, 393 * 0.6, accuracy: 0.001)
        XCTAssertGreaterThan(arch.minY, 0)

        let wide = IntroLayout.archRect(in: CGSize(width: 1_000, height: 1_400))
        XCTAssertEqual(wide.width, 280, accuracy: 0.001)

        let empty = IntroLayout.archRect(in: .zero)
        XCTAssertGreaterThan(empty.width, 0)
    }

    func testDoorStartsAtTheArchAndOutgrowsTheScreen() {
        let phone = CGSize(width: 393, height: 852)
        let arch = IntroLayout.archRect(in: phone)
        let closed = IntroLayout.doorRect(arch: arch, exit: 0)
        XCTAssertEqual(closed.width, arch.width, accuracy: 0.001)
        XCTAssertEqual(closed.midY, arch.midY, accuracy: 0.001)

        let open = IntroLayout.doorRect(arch: arch, exit: 1)
        XCTAssertEqual(open.midX, arch.midX, accuracy: 0.001)
        XCTAssertGreaterThan(open.width, phone.width * 3)
        XCTAssertGreaterThan(open.height, phone.height * 2)
    }

    func testStarsSitInsideTheArch() {
        let arch = IntroLayout.archRect(in: CGSize(width: 393, height: 852))
        for index in 0..<IntroLayout.starCount {
            let point = IntroLayout.starPoint(index, in: arch)
            XCTAssertTrue(arch.insetBy(dx: arch.width * 0.15, dy: 0).contains(point), "star \(index)")
            XCTAssertGreaterThan(IntroLayout.starSize(index), 1)
        }
    }

    func testSunClimbsToTheTopOfItsArc() {
        let arch = IntroLayout.archRect(in: CGSize(width: 393, height: 852))
        let center = IntroLayout.sunArcCenter(in: arch)
        let radius = IntroLayout.sunArcRadius(in: arch)
        let start = IntroLayout.sunPoint(in: arch, share: 0)
        let end = IntroLayout.sunPoint(in: arch, share: 1)
        XCTAssertLessThan(start.x, center.x)
        XCTAssertLessThan(start.y, center.y)
        XCTAssertLessThan(end.y, start.y)
        XCTAssertEqual(end.x, center.x, accuracy: 0.01)
        XCTAssertEqual(end.y, center.y - radius, accuracy: 0.01)
        XCTAssertEqual(IntroLayout.sunAngle(share: 5), 270, accuracy: 0.0001)
    }

    func testArchDoorCoversTheScreenAndHoldsTheArch() {
        let screen = CGRect(x: 0, y: 0, width: 393, height: 852)
        let arch = IntroLayout.archRect(in: screen.size)
        let path = IntroArchDoor(arch: arch).path(in: screen)
        XCTAssertEqual(path.boundingRect.width, screen.width, accuracy: 0.5)
        XCTAssertEqual(path.boundingRect.height, screen.height, accuracy: 0.5)
        // Even-odd: a corner of the screen is filled, the middle of the arch is the opening.
        XCTAssertTrue(path.contains(CGPoint(x: 4, y: 4), eoFill: true))
        XCTAssertFalse(path.contains(CGPoint(x: arch.midX, y: arch.midY), eoFill: true))
    }
}
