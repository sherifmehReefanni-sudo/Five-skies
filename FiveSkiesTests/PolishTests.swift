import XCTest
@testable import FiveSkies

// Polish round: the place the prayer settings use, the You grid rows, and the Draft content row.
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

    // MARK: - You grid: no tile alone on a row

    func testNoGroupLeavesOneTileAloneOnARow() {
        for group in MoreGroup.allCases {
            let columns = group.columnCount
            XCTAssertTrue(columns == 2 || columns == 3, group.rawValue)
            XCTAssertNotEqual(group.tiles.count % columns, 1, "\(group.rawValue) has a lone tile")
        }
    }

    func testColumnCountRule() {
        XCTAssertEqual(MoreGroup.columnCount(forTileCount: 3), 3)
        XCTAssertEqual(MoreGroup.columnCount(forTileCount: 4), 2)
        XCTAssertEqual(MoreGroup.columnCount(forTileCount: 5), 3)
        XCTAssertEqual(MoreGroup.columnCount(forTileCount: 6), 3)
        XCTAssertEqual(MoreGroup.columnCount(forTileCount: 10), 2)
    }

    // MARK: - Draft content row

    func testDraftContentRowKeepsItsIdentifierAndWords() {
        XCTAssertEqual(SettingsHomeDraftRow.identifier, "draftContentLink")
        XCTAssertEqual(SettingsHomeDraftRow.title, "Draft content")
        XCTAssertFalse(SettingsHomeDraftRow.caption.isEmpty)
        XCTAssertFalse(SettingsHomeDraftRow.symbol.isEmpty)
    }
}
