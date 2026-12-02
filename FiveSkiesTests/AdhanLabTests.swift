import XCTest
@testable import FiveSkies

final class AdhanLabTests: XCTestCase {
    // MARK: - Ids

    func testAlarmIDIsAValidUUIDWithTheLabPrefix() throws {
        let id = try XCTUnwrap(AdhanLabPlan.alarmID)
        XCTAssertTrue(AdhanLabPlan.isLabAlarm(id))
        XCTAssertTrue(id.uuidString.uppercased().hasPrefix(AdhanLabPlan.alarmIDPrefix))
    }

    func testLabAlarmPrefixIsNotTheNightAlarmPrefix() throws {
        // The night alarm ids start with this (NightAlarmKitScheduler.idPrefix, iOS 26 only).
        let nightPrefix = "5E7A1A40-0000-4000-8000-"
        XCTAssertFalse(AdhanLabPlan.alarmIDString.hasPrefix(nightPrefix))
        let night = try XCTUnwrap(UUID(uuidString: nightPrefix + "000020261202"))
        XCTAssertFalse(AdhanLabPlan.isLabAlarm(night))
    }

    func testNotificationIDIsNotOwnedByThePrayerPlan() {
        XCTAssertFalse(NotificationPlan.isOwned(AdhanLabPlan.notificationID))
    }

    func testFireDate() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(AdhanLabPlan.fireDate(minutes: 2, now: now), now.addingTimeInterval(120))
        XCTAssertEqual(AdhanLabPlan.fireDate(minutes: 0, now: now), now.addingTimeInterval(60))
        XCTAssertEqual(AdhanLabPlan.delayOptions, [1, 2, 5])
        XCTAssertTrue(AdhanLabPlan.delayOptions.contains(AdhanLabPlan.defaultDelay))
    }

    // MARK: - Segment maths

    func testLongSoundSegments() {
        let sound = AdhanLabSound.long
        XCTAssertEqual(sound.segmentSeconds, 30, accuracy: 0.0001)
        XCTAssertEqual(sound.segmentStart(group: 1), 0)
        XCTAssertEqual(sound.segmentStart(group: 6), 150)
        XCTAssertNil(sound.segmentStart(group: 0))
        XCTAssertNil(sound.segmentStart(group: 7))
        XCTAssertEqual(sound.group(at: 0), 1)
        XCTAssertEqual(sound.group(at: 29.9), 1)
        XCTAssertEqual(sound.group(at: 30), 2)
        XCTAssertEqual(sound.group(at: 179.9), 6)
        XCTAssertNil(sound.group(at: 180))
        XCTAssertNil(sound.group(at: -1))
    }

    func testBeepStarts() {
        let sound = AdhanLabSound.long
        XCTAssertEqual(sound.beepStarts(group: 1), [1.0])
        let fourth = sound.beepStarts(group: 4)
        XCTAssertEqual(fourth.count, 4)
        XCTAssertEqual(fourth.first ?? 0, 91.0, accuracy: 0.0001)
        XCTAssertEqual(fourth.last ?? 0, 92.8, accuracy: 0.0001)
        XCTAssertTrue(sound.beepStarts(group: 7).isEmpty)
    }

    func testShortSoundIsUnderThirtySecondsWithTwoGroups() {
        let sound = AdhanLabSound.short
        XCTAssertLessThan(sound.totalSeconds, 30)
        XCTAssertEqual(sound.groups, 2)
        XCTAssertEqual(sound.segmentSeconds, 14.5, accuracy: 0.0001)
        XCTAssertEqual(sound.beepStarts(group: 2).count, 2)
    }

    func testSecondsHeard() throws {
        let sound = AdhanLabSound.long
        let range = try XCTUnwrap(sound.secondsHeard(lastGroup: 4))
        XCTAssertEqual(range.lowerBound, 92.8, accuracy: 0.0001)
        XCTAssertEqual(range.upperBound, 121.0, accuracy: 0.0001)
        let last = try XCTUnwrap(sound.secondsHeard(lastGroup: 6))
        XCTAssertEqual(last.upperBound, 180, accuracy: 0.0001)
        XCTAssertNil(sound.secondsHeard(lastGroup: 0))
    }

    func testFileNames() {
        XCTAssertEqual(AdhanLabSound.long.fileName, "adhanlab-long.caf")
        XCTAssertEqual(AdhanLabSound.long.resourceName, "adhanlab-long")
        XCTAssertEqual(AdhanLabSound.long.resourceExtension, "caf")
        XCTAssertEqual(AdhanLabSound.short.resourceName, "adhanlab-short")
    }

    func testSoundFilesAreInTheAppBundle() {
        XCTAssertTrue(AdhanLabScheduler.isBundled(.long))
        XCTAssertTrue(AdhanLabScheduler.isBundled(.short))
    }

    // MARK: - Results

    func testOutcomeStorageRoundTrip() {
        let outcomes: [AdhanLabOutcome] = [
            .notTested, .playedAll, .stoppedEarly(lastGroup: 4), .noSound, .defaultTone
        ]
        for outcome in outcomes {
            XCTAssertEqual(AdhanLabOutcome(storageValue: outcome.storageValue), outcome)
        }
        XCTAssertEqual(AdhanLabOutcome(storageValue: "junk"), .notTested)
        XCTAssertEqual(AdhanLabOutcome(storageValue: "early-0"), .notTested)
        XCTAssertEqual(AdhanLabOutcome(storageValue: "early-x"), .notTested)
    }

    func testSummaryText() {
        XCTAssertEqual(
            AdhanLabPlan.summary(alarm: .notTested, notification: .notTested),
            "Alarm test (3 minute sound): not tested yet.\nNotification test (29 second sound): not tested yet."
        )
        XCTAssertEqual(
            AdhanLabPlan.summary(alarm: .playedAll, notification: .defaultTone),
            "Alarm test (3 minute sound): played all 6 beep groups.\nNotification test (29 second sound): only the default tone."
        )
        XCTAssertEqual(
            AdhanLabPlan.summary(alarm: .stoppedEarly(lastGroup: 1), notification: .noSound),
            "Alarm test (3 minute sound): stopped early, last heard group 1 of 6 (about 1 to 31 seconds).\nNotification test (29 second sound): no sound."
        )
    }

    func testStatusText() {
        XCTAssertEqual(
            AdhanLabView.statusText(.needsNewerSystem, what: "Alarm"),
            "The alarm test needs iOS 26 or later."
        )
        XCTAssertTrue(AdhanLabView.statusText(.notAllowed, what: "Notification").hasPrefix("Notification permission is off."))
        XCTAssertTrue(AdhanLabScheduleResult.scheduled(Date()).isScheduled)
        XCTAssertFalse(AdhanLabScheduleResult.failed.isScheduled)
    }
}
