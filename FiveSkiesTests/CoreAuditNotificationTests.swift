import XCTest
@testable import FiveSkies

/// Core audit, round D4: which alerts are planned, the 64 pending limit, clock changes.
final class CoreAuditNotificationTests: XCTestCase {
    private var utc = Calendar(identifier: .gregorian)

    override func setUpWithError() throws {
        utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
    }

    private func moment(_ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
        try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)))
    }

    private func syntheticDay(_ day: Int) throws -> PrayerDay {
        PrayerDay(
            fajr: try moment(day, 5, 30),
            sunrise: try moment(day, 6, 50),
            dhuhr: try moment(day, 12, 0),
            asr: try moment(day, 14, 40),
            maghrib: try moment(day, 16, 35),
            isha: try moment(day, 18, 0),
            tomorrowFajr: try moment(day + 1, 5, 30)
        )
    }

    private func allSound(reminder: Int = 0, endReminder: Int = 0) -> AlertPreferences {
        var modes: [Prayer: AlertMode] = [:]
        for prayer in Prayer.allCases {
            modes[prayer] = .sound
        }
        return AlertPreferences(modes: modes, reminderMinutesBefore: reminder, endReminderMinutes: endReminder)
    }

    func testThePendingLimitIsSixtyFour() {
        XCTAssertEqual(NotificationPlan.pendingLimit, 64)
    }

    /// Everything on for two days is 32 alerts, half of the limit.
    func testTwoDaysWithEverythingOnIsThirtyTwoAlerts() throws {
        let days = [try syntheticDay(10), try syntheticDay(11)]
        let schedules = try days.enumerated().map { index, day in
            DaySchedule.make(
                day: day,
                middleOfNight: try moment(10 + index, 23, 0),
                lastThirdOfNight: try moment(11 + index, 1, 30)
            )
        }
        let nights = [
            PlannedNightAlarm(id: NightAlarmPlan.idPrefix + "2026-11-11", fireDate: try moment(11, 1, 30)),
            PlannedNightAlarm(id: NightAlarmPlan.idPrefix + "2026-11-12", fireDate: try moment(12, 1, 30))
        ]
        let plan = NotificationPlan.full(
            days: days,
            schedules: schedules,
            preferences: allSound(reminder: 10, endReminder: 15),
            nightAlarms: nights,
            now: try moment(10, 0, 0),
            calendar: utc
        )
        XCTAssertEqual(plan.count, 32)
        XCTAssertEqual(Set(plan.map { $0.id }).count, 32)
        XCTAssertTrue(plan.allSatisfy { NotificationPlan.isOwned($0.id) })
        XCTAssertLessThanOrEqual(plan.count, NotificationPlan.pendingLimit)
    }

    /// With more than 64 candidates the earliest 64 are kept and whole later days fall off.
    func testTheCapKeepsTheEarliestSixtyFour() throws {
        var days: [PrayerDay] = []
        for day in 10...17 {
            days.append(try syntheticDay(day))
        }
        let now = try moment(10, 0, 0)
        let everything = NotificationPlan.make(days: days, preferences: allSound(reminder: 10), now: now, calendar: utc)
        XCTAssertEqual(everything.count, 80)
        let plan = NotificationPlan.full(
            days: days,
            schedules: [],
            preferences: allSound(reminder: 10),
            nightAlarms: [],
            now: now,
            calendar: utc
        )
        XCTAssertEqual(plan.count, 64)
        let kept = Set(plan.map { $0.id })
        let dropped = everything.filter { !kept.contains($0.id) }
        XCTAssertEqual(dropped.count, 16)
        let lastKept = try XCTUnwrap(plan.map { $0.fireDate }.max())
        let firstDropped = try XCTUnwrap(dropped.map { $0.fireDate }.min())
        XCTAssertLessThanOrEqual(lastKept, firstDropped)
        // Every alert of the first six days survives; the cap bites in day seven.
        for day in 10...15 {
            let key = "2026-11-\(day)"
            XCTAssertEqual(plan.filter { $0.id.contains(key) }.count, 10, key)
        }
        // Sorted by fire time.
        XCTAssertEqual(plan.map { $0.fireDate }, plan.map { $0.fireDate }.sorted())
    }

    /// A prayer that starts exactly now, or earlier, is never planned.
    func testNothingIsPlannedAtOrBeforeNow() throws {
        let day = try syntheticDay(10)
        let plan = NotificationPlan.make(days: [day], preferences: allSound(reminder: 10), now: day.dhuhr, calendar: utc)
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > day.dhuhr })
        XCTAssertFalse(plan.contains { $0.id == "prayer-2026-11-10-dhuhr" })
        XCTAssertFalse(plan.contains { $0.id == "reminder-2026-11-10-dhuhr" })
        XCTAssertTrue(plan.contains { $0.id == "prayer-2026-11-10-asr" })
    }

    /// The night the clocks go back in New York: the plan holds real instants, in order, with
    /// one id per prayer per local day.
    func testPlanAcrossTheAutumnClockChangeInNewYork() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let place = Place(coordinate: Coordinate(latitude: 40.7128, longitude: -74.0060), timeZone: zone, isFallback: false)
        let calendar = place.calendar
        let service = PrayerTimesService()
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12)))
        let nextDate = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        let today = try XCTUnwrap(service.prayerDay(for: place, on: now))
        let tomorrow = try XCTUnwrap(service.prayerDay(for: place, on: nextDate))

        let plan = NotificationPlan.make(days: [today, tomorrow], preferences: allSound(), now: now, calendar: calendar)
        XCTAssertEqual(plan.count, 9)
        XCTAssertEqual(Set(plan.map { $0.id }).count, plan.count)
        XCTAssertEqual(plan.map { $0.fireDate }, plan.map { $0.fireDate }.sorted())
        XCTAssertEqual(plan.first?.id, "prayer-2026-10-31-dhuhr")
        XCTAssertEqual(plan.last?.id, "prayer-2026-11-01-isha")
        let fajr = try XCTUnwrap(plan.first { $0.id == "prayer-2026-11-01-fajr" })
        XCTAssertEqual(fajr.fireDate, tomorrow.fajr)
        XCTAssertEqual(fajr.fireDate, today.tomorrowFajr)
        // The night is an hour longer by the clock: 25 hours between the two local noons.
        XCTAssertEqual(nextDate.timeIntervalSince(now), 25 * 3600, accuracy: 1)
        XCTAssertEqual(tomorrow.dhuhr.timeIntervalSince(today.dhuhr), 24 * 3600, accuracy: 120)
    }

    /// The same prayer gets a different id when the day is read in another zone. After a
    /// time zone change the old ids are no longer in the plan, so the scheduler removes them.
    func testIdsDependOnTheZoneTheDayIsReadIn() throws {
        let day = try syntheticDay(10)
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        var tokyoCalendar = Calendar(identifier: .gregorian)
        tokyoCalendar.timeZone = tokyo
        let honolulu = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        var honoluluCalendar = Calendar(identifier: .gregorian)
        honoluluCalendar.timeZone = honolulu
        XCTAssertEqual(NotificationPlan.dayKey(for: day.fajr, calendar: utc), "2026-11-10")
        XCTAssertEqual(NotificationPlan.dayKey(for: day.fajr, calendar: tokyoCalendar), "2026-11-10")
        XCTAssertEqual(NotificationPlan.dayKey(for: day.fajr, calendar: honoluluCalendar), "2026-11-09")
    }

    /// Known bug. In Reykjavik in June, Isha begins after local midnight. The scheduler plans
    /// "today and tomorrow" by the clock, so a refresh between midnight and Isha leaves that
    /// Isha out of the plan and its pending alert is removed as stale.
    func testKnownBugIshaAfterMidnightStaysInThePlan() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Atlantic/Reykjavik"))
        let place = Place(coordinate: Coordinate(latitude: 64.1466, longitude: -21.9426), timeZone: zone, isFallback: false)
        let calendar = place.calendar
        let service = PrayerTimesService()
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12)))
        let evening = try XCTUnwrap(service.prayerDay(for: place, on: noon))
        let now = evening.isha.addingTimeInterval(-5 * 60)

        // The same prayer days NotificationScheduler.horizon works out.
        let days = service.prayerDays(for: place, from: now, count: 2)
        let plan = NotificationPlan.make(days: days, preferences: allSound(), now: now, calendar: calendar)
        CoreAuditKnown.fixed("An Isha that starts after local midnight drops out of the plan") {
            XCTAssertTrue(plan.contains { $0.fireDate == evening.isha }, "the Isha five minutes away is not planned")
        }
    }
}
