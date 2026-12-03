import XCTest
@testable import FiveSkies

/// Core audit, round D4: the Qibla bearing against an independent great circle computation
/// (unit vectors and the local north and east directions, Kaaba at 21.4225 N, 39.8262 E).
final class CoreAuditQiblaTests: XCTestCase {
    private static let cities: [(String, Double, Double, Double)] = [
        ("New York", 40.7128, -74.0060, 58.48),
        ("London", 51.5074, -0.1278, 118.99),
        ("Jakarta", -6.2088, 106.8456, 295.15),
        ("Sydney", -33.8688, 151.2093, 277.50),
        ("Cape Town", -33.9249, 18.4241, 23.35),
        ("Tokyo", 35.6762, 139.6503, 293.00),
        ("Los Angeles", 34.0522, -118.2437, 23.86),
        ("Istanbul", 41.0082, 28.9784, 151.62),
        ("Karachi", 24.8607, 67.0011, 267.74),
        ("Sao Paulo", -23.5505, -46.6333, 68.94),
        ("Anchorage", 61.2181, -149.9003, 350.88),
        ("Suva", -18.1416, 178.4419, 281.89),
        ("Madinah", 24.4672, 39.6112, 176.24)
    ]

    func testBearingMatchesIndependentGreatCircleForThirteenCities() {
        for city in Self.cities {
            let bearing = QiblaBearing.degrees(from: Coordinate(latitude: city.1, longitude: city.2))
            XCTAssertEqual(QiblaGuidance.signedDifference(from: city.3, to: bearing), 0, accuracy: 0.1, city.0)
        }
    }

    func testBearingIsAlwaysAFiniteAngle() {
        for latitude in stride(from: -85.0, through: 85.0, by: 17) {
            for longitude in stride(from: -180.0, through: 180.0, by: 15) {
                let bearing = QiblaBearing.degrees(from: Coordinate(latitude: latitude, longitude: longitude))
                XCTAssertTrue(bearing.isFinite, "\(latitude), \(longitude)")
                XCTAssertGreaterThanOrEqual(bearing, 0)
                XCTAssertLessThan(bearing, 360)
            }
        }
    }

    /// Crossing the date line does not flip the direction.
    func testBearingIsContinuousAcrossTheDateLine() {
        let west = QiblaBearing.degrees(from: Coordinate(latitude: -18, longitude: 179.99))
        let east = QiblaBearing.degrees(from: Coordinate(latitude: -18, longitude: -179.99))
        XCTAssertEqual(QiblaGuidance.signedDifference(from: west, to: east), 0, accuracy: 0.1)
    }

    /// Due north of the Kaaba the Qibla is south; due south of it the Qibla is north.
    func testBearingOnTheKaabaMeridian() {
        let north = QiblaBearing.degrees(from: Coordinate(latitude: 50, longitude: 39.8262))
        XCTAssertEqual(QiblaGuidance.signedDifference(from: 180, to: north), 0, accuracy: 0.1)
        let south = QiblaBearing.degrees(from: Coordinate(latitude: -10, longitude: 39.8262))
        XCTAssertEqual(QiblaGuidance.signedDifference(from: 0, to: south), 0, accuracy: 0.1)
    }

    func testShownTextForNewYork() {
        let bearing = QiblaBearing.degrees(from: Coordinate(latitude: 40.7128, longitude: -74.0060))
        XCTAssertEqual(QiblaGuidance.wholeDegrees(bearing), 58)
        XCTAssertEqual(QiblaGuidance.compassAbbreviation(bearing), "NE")
    }
}
