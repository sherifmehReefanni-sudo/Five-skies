import Foundation

/// A place kept on this iPhone between launches: the last place the phone reported, or the
/// city the person picked from the bundled list.
///
/// Privacy: the coordinate is rounded to two decimals (about one kilometre, the same rounding
/// `PlaceNameProvider.cacheKey` and the timetable label use) before it is stored. It stays in
/// this app's own storage on the device. It is not in the iCloud backup and is never sent anywhere.
struct SavedPlace: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    /// For a chosen city whose own zone is known (`hasOwnTimeZone`), the city's time zone.
    /// Otherwise the time zone the phone was in when the place was saved.
    let timeZoneIdentifier: String
    /// "Edison, US" for a chosen city. Nil for a place the phone reported.
    let cityName: String?
    /// True when `timeZoneIdentifier` is the chosen city's own zone, taken from the city list.
    /// Nil in places saved before the list had time zones, which reads as not known.
    let hasOwnTimeZone: Bool?

    init(
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String,
        cityName: String? = nil,
        hasOwnTimeZone: Bool? = nil
    ) {
        self.latitude = SavedPlace.rounded(latitude)
        self.longitude = SavedPlace.rounded(longitude)
        self.timeZoneIdentifier = timeZoneIdentifier
        self.cityName = cityName
        self.hasOwnTimeZone = hasOwnTimeZone
    }

    /// The chosen city's own time zone, or nil while it is not known.
    var ownTimeZone: TimeZone? {
        guard hasOwnTimeZone == true else { return nil }
        return TimeZone(identifier: timeZoneIdentifier)
    }

    /// Two decimals, about one kilometre.
    static func rounded(_ degrees: Double) -> Double {
        (degrees * 100).rounded() / 100
    }

    var coordinate: Coordinate {
        Coordinate(latitude: latitude, longitude: longitude)
    }

    /// Whether the coordinate is a real place on Earth.
    var isValid: Bool {
        latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// Where the times on screen are for, in words a screen can show.
enum PlaceSource: Equatable {
    /// No place at all: the app shows the labelled Makkah default.
    case unknown
    /// The last place the phone reported, used until a new one arrives or while location is off.
    case lastKnown
    /// A fresh location from the phone.
    case device
    /// The city the person picked.
    case chosenCity
}

/// Reads and writes the two saved places in UserDefaults. Neither key is in the backup list.
struct SavedPlaceStore {
    static let lastKnownKey = "location.lastKnownPlace"
    static let chosenCityKey = "location.chosenCity"
    /// Posted on the main thread after the chosen city is set or cleared, so every
    /// `LocationProvider` in the app follows the change.
    static let chosenCityDidChange = Notification.Name("FiveSkies.location.chosenCityDidChange")

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    static var standard: SavedPlaceStore {
        SavedPlaceStore(defaults: .standard)
    }

    /// The last place the phone reported, if one was ever saved.
    func lastKnown() -> SavedPlace? {
        load(Self.lastKnownKey)
    }

    func saveLastKnown(_ coordinate: Coordinate, timeZone: TimeZone = .current) {
        let place = SavedPlace(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timeZoneIdentifier: timeZone.identifier
        )
        // A small move inside the same rounded square changes nothing, so nothing is written.
        guard place.isValid, place != lastKnown() else { return }
        save(place, key: Self.lastKnownKey)
    }

    /// The city the person picked, or nil when the app follows the phone's location.
    func chosenCity() -> SavedPlace? {
        load(Self.chosenCityKey)
    }

    /// Saves the city with its own time zone when the list has one. `timeZone` (the phone's)
    /// is kept only for a city whose zone is not known, and the place is then marked so.
    func setChosenCity(_ city: CityRecord, timeZone: TimeZone = .current) {
        let own = city.timeZone
        let place = SavedPlace(
            latitude: city.latitude,
            longitude: city.longitude,
            timeZoneIdentifier: (own ?? timeZone).identifier,
            cityName: city.displayName,
            hasOwnTimeZone: own != nil
        )
        guard place.isValid else { return }
        save(place, key: Self.chosenCityKey)
        NotificationCenter.default.post(name: Self.chosenCityDidChange, object: nil)
    }

    /// Gives a chosen city saved without its own time zone the zone found for it later.
    /// Returns true when the saved place changed. Does nothing for an unknown identifier.
    @discardableResult
    func setChosenCityTimeZone(_ identifier: String) -> Bool {
        guard let city = chosenCity(), city.ownTimeZone == nil,
              TimeZone(identifier: identifier) != nil
        else {
            return false
        }
        let place = SavedPlace(
            latitude: city.latitude,
            longitude: city.longitude,
            timeZoneIdentifier: identifier,
            cityName: city.cityName,
            hasOwnTimeZone: true
        )
        save(place, key: Self.chosenCityKey)
        NotificationCenter.default.post(name: Self.chosenCityDidChange, object: nil)
        return true
    }

    /// The time zone prayer times are shown in when a screen has no place at hand (the adhan
    /// screen): a chosen city's own zone, otherwise the phone's.
    func displayTimeZone(deviceZone: TimeZone = .current) -> TimeZone {
        chosenCity()?.ownTimeZone ?? deviceZone
    }

    func clearChosenCity() {
        guard defaults.object(forKey: Self.chosenCityKey) != nil else { return }
        defaults.removeObject(forKey: Self.chosenCityKey)
        NotificationCenter.default.post(name: Self.chosenCityDidChange, object: nil)
    }

    private func load(_ key: String) -> SavedPlace? {
        guard let data = defaults.data(forKey: key),
              let place = try? JSONDecoder().decode(SavedPlace.self, from: data),
              place.isValid
        else {
            return nil
        }
        return place
    }

    private func save(_ place: SavedPlace, key: String) {
        guard let data = try? JSONEncoder().encode(place) else { return }
        defaults.set(data, forKey: key)
    }
}

/// The one rule for which place to show. Pure, so it can be tested without a phone.
enum PlaceResolver {
    /// The chosen city wins. Then a fresh location from the phone, then the last one it
    /// reported. With none of those there is no place, and screens show the Makkah default.
    static func resolve(
        chosenCity: SavedPlace?,
        deviceFix: Coordinate?,
        lastKnown: SavedPlace?
    ) -> (coordinate: Coordinate?, source: PlaceSource) {
        if let chosenCity {
            return (chosenCity.coordinate, .chosenCity)
        }
        if let deviceFix {
            return (deviceFix, .device)
        }
        if let lastKnown {
            return (lastKnown.coordinate, .lastKnown)
        }
        return (nil, .unknown)
    }

    /// The place to compute for, with the time zone its times are shown in: a chosen city's
    /// own zone when it is known, the zone a last known place was saved with, and otherwise
    /// `deviceZone` (the phone's). Nil when there is no place.
    static func place(
        chosenCity: SavedPlace?,
        deviceFix: Coordinate?,
        lastKnown: SavedPlace?,
        deviceZone: TimeZone = .current
    ) -> Place? {
        let resolved = resolve(chosenCity: chosenCity, deviceFix: deviceFix, lastKnown: lastKnown)
        guard let coordinate = resolved.coordinate else { return nil }
        let zone = ownZone(source: resolved.source, chosenCity: chosenCity, lastKnown: lastKnown)
        return Place(coordinate: coordinate, timeZone: zone ?? deviceZone, isFallback: false)
    }

    /// The time zone that belongs to the place itself, or nil when its times go by the phone's.
    static func ownZone(source: PlaceSource, chosenCity: SavedPlace?, lastKnown: SavedPlace?) -> TimeZone? {
        switch source {
        case .chosenCity:
            return chosenCity?.ownTimeZone
        case .lastKnown:
            return lastKnown.flatMap { TimeZone(identifier: $0.timeZoneIdentifier) }
        case .device, .unknown:
            return nil
        }
    }

    /// True when the phone's clock differs from the clock where it was last found: it has moved and
    /// nobody knows where to. A chosen city and the Makkah default do not depend on where it is.
    /// Zones that show the same time now count as the same clock.
    static func isOnAnotherClock(place: Place, hasChosenCity: Bool, now: Date, phoneZone: TimeZone = .current) -> Bool {
        !hasChosenCity && !place.isFallback
            && place.timeZone.secondsFromGMT(for: now) != phoneZone.secondsFromGMT(for: now)
    }

    /// True when the times are for a chosen city whose own time zone is not known yet, so
    /// they are shown on the phone's clock and the screen must say which zone that is.
    static func usesDeviceZoneForCity(chosenCity: SavedPlace?) -> Bool {
        guard let chosenCity else { return false }
        return chosenCity.ownTimeZone == nil
    }
}
