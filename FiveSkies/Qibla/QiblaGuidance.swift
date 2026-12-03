import Foundation

/// Pure angle logic for the Qibla compass. All angles are degrees clockwise from north.
struct QiblaGuidance {
    /// How close, in degrees, the device heading must be to the bearing to count as facing it.
    static let alignmentTolerance: Double = 5

    private static let abbreviations = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    private static let spokenNames = [
        "north", "north east", "east", "south east",
        "south", "south west", "west", "north west"
    ]

    /// `degrees` wrapped into 0..<360. Non-finite input returns 0.
    static func normalized(_ degrees: Double) -> Double {
        guard degrees.isFinite else { return 0 }
        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        let wrapped = remainder < 0 ? remainder + 360 : remainder
        return wrapped >= 360 ? 0 : wrapped
    }

    /// The shortest signed rotation from `heading` to `bearing`, in -180...180.
    /// Positive means turn clockwise (right), negative means turn counterclockwise (left).
    static func signedDifference(from heading: Double, to bearing: Double) -> Double {
        let difference = normalized(bearing - heading)
        return difference > 180 ? difference - 360 : difference
    }

    /// Whether `heading` is within `alignmentTolerance` of `bearing`.
    static func isAligned(heading: Double, bearing: Double) -> Bool {
        abs(signedDifference(from: heading, to: bearing)) <= alignmentTolerance
    }

    /// The bearing rounded to whole degrees in 0..<360.
    static func wholeDegrees(_ bearing: Double) -> Int {
        Int(normalized(bearing).rounded()) % 360
    }

    /// Index into the 8 compass points, each covering 45 degrees centred on its direction.
    static func compassPointIndex(_ bearing: Double) -> Int {
        Int((normalized(bearing) + 22.5) / 45) % 8
    }

    /// The 8 point compass abbreviation, such as "NE".
    static func compassAbbreviation(_ bearing: Double) -> String {
        abbreviations[compassPointIndex(bearing)]
    }

    /// The 8 point compass direction in words, such as "north east".
    static func compassName(_ bearing: Double) -> String {
        spokenNames[compassPointIndex(bearing)]
    }

    /// Display text for the bearing, such as "58° NE".
    static func bearingText(_ bearing: Double) -> String {
        "\(wholeDegrees(bearing))° \(compassAbbreviation(bearing))"
    }

    /// Rotation for the dial (ring, ticks and letters) so north on the dial points to real north.
    static func dialRotation(heading: Double?) -> Double {
        -(heading ?? 0)
    }

    /// The next value for an accumulated, unwrapped rotation that should show `target` degrees.
    /// It moves by the shortest signed difference, so an animation never spins the long way
    /// round when the angle crosses 0 or 360, and the result can grow past 360 or below 0.
    static func unwrappedRotation(from current: Double, to target: Double) -> Double {
        guard current.isFinite else { return normalized(target) }
        return current + signedDifference(from: current, to: target)
    }

    /// Rotation for the needle relative to the top of the screen.
    static func needleRotation(bearing: Double, heading: Double?) -> Double {
        normalized(bearing - (heading ?? 0))
    }

    /// What the guidance line should say.
    enum State: Equatable {
        case needsLocation
        case noCompass(bearing: Double)
        case aligned
        case turnRight
        case turnLeft

        var text: String {
            switch self {
            case .needsLocation:
                return "Qibla direction needs your location"
            case let .noCompass(bearing):
                return "Compass not available on this device. Face \(QiblaGuidance.wholeDegrees(bearing))° from north."
            case .aligned:
                return "You are facing the Qibla"
            case .turnRight:
                return "Turn right"
            case .turnLeft:
                return "Turn left"
            }
        }
    }

    /// The guidance for a bearing (nil when the location is unknown) and a heading (nil without a compass).
    static func state(bearing: Double?, heading: Double?) -> State {
        guard let bearing = bearing else { return .needsLocation }
        guard let heading = heading else { return .noCompass(bearing: bearing) }
        if isAligned(heading: heading, bearing: bearing) { return .aligned }
        return signedDifference(from: heading, to: bearing) > 0 ? .turnRight : .turnLeft
    }
}

// MARK: - Extras for the compass screen

extension QiblaGuidance {
    /// How far a heading reading can be trusted.
    enum HeadingQuality: Equatable {
        case good
        case low
    }

    /// A reported heading accuracy worse than this many degrees counts as low.
    static let lowAccuracyThreshold: Double = 20

    /// The quality for a reported heading accuracy in degrees. A negative value means the
    /// compass could not work out a heading. nil (no reading, or a fixed test heading) is good.
    static func headingQuality(accuracy: Double?) -> HeadingQuality {
        guard let accuracy = accuracy else { return .good }
        guard accuracy.isFinite, accuracy >= 0 else { return .low }
        return accuracy > lowAccuracyThreshold ? .low : .good
    }

    /// Whole degrees left to turn, 0...180, or nil without both a heading and a bearing.
    static func degreesToTurn(heading: Double?, bearing: Double?) -> Int? {
        guard let heading = heading, let bearing = bearing else { return nil }
        return Int(abs(signedDifference(from: heading, to: bearing)).rounded())
    }

    /// The short line under the guidance, such as "38° to go". nil when aligned or unknown.
    static func turnDetail(heading: Double?, bearing: Double?) -> String? {
        guard let heading = heading, let bearing = bearing, !isAligned(heading: heading, bearing: bearing),
              let degrees = degreesToTurn(heading: heading, bearing: bearing)
        else {
            return nil
        }
        return "\(degrees)° to go"
    }

    /// The same for VoiceOver, such as "38 degrees to go".
    static func spokenTurnDetail(heading: Double?, bearing: Double?) -> String? {
        guard let heading = heading, let bearing = bearing, !isAligned(heading: heading, bearing: bearing),
              let degrees = degreesToTurn(heading: heading, bearing: bearing)
        else {
            return nil
        }
        return degrees == 1 ? "1 degree to go" : "\(degrees) degrees to go"
    }

    /// The width in degrees of one haptic step, and how close the Qibla must be before steps are felt.
    static let tickStepDegrees: Double = 5
    static let tickRange: Double = 30

    /// A number that changes each time the turn left crosses a step while the Qibla is within
    /// `tickRange` degrees. nil further away or without a reading. Used as a haptic trigger.
    static func tickStep(heading: Double?, bearing: Double?) -> Int? {
        guard let heading = heading, let bearing = bearing else { return nil }
        let difference = signedDifference(from: heading, to: bearing)
        guard abs(difference) <= tickRange else { return nil }
        return Int((difference / tickStepDegrees).rounded(.towardZero))
    }

    /// The bearing in words, such as "58 degrees from north, north east".
    static func spokenBearing(_ bearing: Double) -> String {
        let degrees = wholeDegrees(bearing)
        let unit = degrees == 1 ? "degree" : "degrees"
        return "\(degrees) \(unit) from north, \(compassName(bearing))"
    }

    /// Great circle distance in metres between two points given in degrees.
    static func distanceMetres(fromLatitude lat1: Double, longitude lon1: Double, toLatitude lat2: Double, longitude lon2: Double) -> Double {
        let earthRadius: Double = 6_371_000
        let p1 = lat1 * Double.pi / 180
        let p2 = lat2 * Double.pi / 180
        let dLat = (lat2 - lat1) * Double.pi / 180
        let dLon = (lon2 - lon1) * Double.pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(p1) * cos(p2) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(h), sqrt(max(0, 1 - h)))
        return earthRadius * c
    }

    /// A rounded distance for display: nearest 10 km above 100 km, nearest km below.
    static func roundedKilometres(_ metres: Double) -> Int {
        guard metres.isFinite, metres > 0 else { return 0 }
        let km = metres / 1000
        return km >= 100 ? Int((km / 10).rounded()) * 10 : Int(km.rounded())
    }
}
