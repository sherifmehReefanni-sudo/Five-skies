import XCTest
@testable import FiveSkies

// Polish round: the place the prayer settings use and the Draft content row.
// Pure logic only.

final class PolishTests: XCTestCase {
    // MARK: - One place source for "Match your mosque"

    private let home = Coordinate(latitude: 40.29, longitude: -74.05)

    func testARealPlaceFromTodayIsKept() {
        let zone = TimeZone(identifier: "America/New_York") ?? .current
        let passed = Place(coordinate: home, timeZone: zone, isFallback: false)
        let other = Coordinate(latitude: 51.5, longitude: -0.12)
        XCTAssertEqual(SettingsPlace.resolve(passed: passed, coordinate: other), passed)
        XCTAssertEqual(SettingsPlace.resolve(passed: passed, coordinate: nil), passed)
    }

    func testFromYouTheDeviceCoordinateIsUsed() {
        let place = SettingsPlace.resolve(passed: nil, coordinate: home)
        XCTAssertEqual(place.coordinate, home)
        XCTAssertFalse(place.isFallback)
        XCTAssertEqual(place, Place.device(home))
    }

    func testAFallbackFromTodayGivesWayToTheDeviceCoordinate() {
        let place = SettingsPlace.resolve(passed: Place.makkahFallback, coordinate: home)
        XCTAssertEqual(place, Place.device(home))
    }

    func testWithNothingKnownItIsTheMakkahFallback() {
        XCTAssertEqual(SettingsPlace.resolve(passed: nil, coordinate: nil), Place.makkahFallback)
        XCTAssertEqual(
            SettingsPlace.resolve(passed: Place.makkahFallback, coordinate: nil),
            Place.makkahFallback
        )
    }

    func testTodayAndYouAgreeOnceTheDeviceIsLocated() {
        let fromToday = SettingsPlace.resolve(passed: Place.device(home), coordinate: home)
        let fromYou = SettingsPlace.resolve(passed: nil, coordinate: home)
        XCTAssertEqual(fromToday, fromYou)
    }

    // MARK: - Draft content row

    func testDraftContentRowKeepsItsIdentifierAndWords() {
        XCTAssertEqual(SettingsHomeDraftRow.identifier, "draftContentLink")
        XCTAssertEqual(SettingsHomeDraftRow.title, "Draft content")
        XCTAssertFalse(SettingsHomeDraftRow.caption.isEmpty)
        XCTAssertFalse(SettingsHomeDraftRow.symbol.isEmpty)
    }
}
