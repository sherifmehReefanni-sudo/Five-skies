import CoreLocation
import Foundation
import UIKit

/// Publishes the coordinate the prayer times are for.
///
/// In order: the city the person picked (`SavedPlaceStore.chosenCity`), a fresh location from
/// the phone, or the last location the phone reported (saved rounded, see `SavedPlace`).
/// The saved place is there from the first moment of a launch and stays when location is
/// denied or fails. `coordinate` is nil only when there has never been a place; screens then
/// show the labelled Makkah default (`showsMakkahDefault`).
///
/// Several screens own a provider each. They stay in step through the store: a city chosen in
/// settings reaches all of them (`SavedPlaceStore.chosenCityDidChange`).
/// In the testing modes (fixed phase, unit test host) nothing is read from or written to the
/// store, so screenshots and tests never depend on an earlier run.
///
/// The app can stay in memory for days, so coming back to it asks for a new location when the
/// last one is older than `staleAfter` or the phone's time zone has changed since: someone who
/// flew overnight gets the times of where they are, not of where the app was started.
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var coordinate: Coordinate?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    /// True while a permission prompt or a location request is outstanding.
    @Published private(set) var isRequesting = false
    /// Where `coordinate` came from.
    @Published private(set) var source: PlaceSource = .unknown
    /// "Edison, US" when the person picked a city, otherwise nil.
    @Published private(set) var chosenCityName: String?
    /// The time zone the times are shown in: a chosen city's own, or the one the phone was in when
    /// it was found (now or in an earlier launch). Nil means the phone's time zone.
    @Published private(set) var placeTimeZoneIdentifier: String?
    /// True when a city is chosen but its own time zone is not known yet, so its times are
    /// on the phone's clock. Screens then show `PlaceStatusText.zoneNote`.
    @Published private(set) var cityZoneIsUnknown = false

    private let manager = CLLocationManager()
    private let store: SavedPlaceStore?
    private var isStarted = false
    /// The newest location from the phone in this launch. Not rounded; never stored as is.
    private var deviceFix: Coordinate?
    /// When and in which time zone `deviceFix` came in.
    private var fixDate: Date?
    private var fixZone: String?
    private var observers: [NSObjectProtocol] = []
    /// A location older than this is asked for again when the app comes back to the front.
    static let staleAfter: TimeInterval = 30 * 60
    /// The chosen city a time zone lookup was last started for, so it is started once.
    private var zoneLookupKey: String?

    override init() {
        store = LaunchOptions().requestsLocation ? SavedPlaceStore.standard : nil
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorizationStatus = manager.authorizationStatus
        publishPlace()
        if store != nil {
            let center = NotificationCenter.default
            observers.append(center.addObserver(
                forName: SavedPlaceStore.chosenCityDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.chosenCityChanged()
            })
            observers.append(center.addObserver(
                forName: UIApplication.willEnterForegroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.refreshIfStale()
            })
            observers.append(center.addObserver(
                forName: .NSSystemTimeZoneDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                // On screen while the clock changes, for example at landing. In the background a
                // request would fail; coming back to the front asks then.
                let isOnScreen = MainActor.assumeIsolated { UIApplication.shared.applicationState == .active }
                guard isOnScreen else { return }
                self?.refreshIfStale()
            })
        }
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// True when the person picked a city, so the phone's location is not used.
    var usesChosenCity: Bool {
        source == .chosenCity
    }

    /// Permission was refused or is not allowed on this device, and it matters: with a chosen
    /// city the app does not need the phone's location, so this is false.
    var isDenied: Bool {
        guard !usesChosenCity else { return false }
        return permissionRefused
    }

    /// Permission was refused or is not allowed on this device, whatever place is in use.
    var permissionRefused: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Whether a fix may still arrive: permission is granted, or it is not decided yet and
    /// a request is in flight (or the provider has not started, so the request is about to go out).
    /// False as soon as any place is known, saved ones included.
    var isAwaitingFix: Bool {
        guard coordinate == nil else { return false }
        switch authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            return true
        case .notDetermined:
            return isRequesting || !isStarted
        default:
            return false
        }
    }

    /// True when there has never been a place and none is on its way, so the times on screen
    /// are for Makkah. Screens say so (`LocationPillText.fallback`, the place row in settings).
    var showsMakkahDefault: Bool {
        coordinate == nil && !isAwaitingFix
    }

    /// The place to compute for, or nil when there is none (see `showsMakkahDefault` and
    /// `isAwaitingFix`). A chosen city is shown in the city's own time zone (from the city
    /// list); a fresh location and the last known place keep the time zone the phone was in when
    /// it found them. Every screen and every alert takes its place from here.
    var knownPlace: Place? {
        guard let coordinate else { return nil }
        let zone = placeTimeZoneIdentifier.flatMap { TimeZone(identifier: $0) } ?? TimeZone.current
        return Place(coordinate: coordinate, timeZone: zone, isFallback: false)
    }

    /// True when the phone changed clocks since it was last found (`PlaceResolver.isOnAnotherClock`).
    /// Alerts wait for the new location then.
    var isOnAnotherClock: Bool {
        guard let knownPlace else { return false }
        return PlaceResolver.isOnAnotherClock(place: knownPlace, hasChosenCity: usesChosenCity, now: Date())
    }

    /// The line to show while a chosen city's times are on the phone's clock, or nil.
    var cityZoneNote: String? {
        cityZoneIsUnknown ? PlaceStatusText.zoneNote(deviceZone: TimeZone.current) : nil
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        handle(manager.authorizationStatus)
    }

    /// Asks for permission when it is not decided, or tries for a fresh fix when it is granted.
    /// When permission was refused the location pill opens iPhone Settings instead.
    /// Does nothing while a chosen city is in use.
    func requestAgain() {
        guard !usesChosenCity, !permissionRefused else { return }
        isStarted = true
        handle(manager.authorizationStatus)
    }

    /// Stores `city` as the place for prayer times. Every provider in the app switches to it.
    func chooseCity(_ city: CityRecord) {
        guard let store else { return }
        store.setChosenCity(city)
    }

    /// Whether to ask for a new location when the app comes to the front. Pure.
    static func isStale(fixDate: Date?, fixZone: String?, now: Date, zone: String) -> Bool {
        guard let fixDate, let fixZone else { return true }
        let age = now.timeIntervalSince(fixDate)
        return fixZone != zone || age < 0 || age > staleAfter
    }

    /// Asks for a new location when the one in use is stale. Never shows the permission prompt.
    private func refreshIfStale(now: Date = Date()) {
        guard isStarted, !usesChosenCity, !isRequesting else { return }
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways,
              Self.isStale(fixDate: fixDate, fixZone: fixZone, now: now, zone: TimeZone.current.identifier)
        else { return }
        handle(status)
    }

    /// Goes back to the phone's location: forgets the chosen city, then asks for permission
    /// or a fresh fix. Until one arrives the last known place is shown, if there is one.
    /// Does nothing while permission is refused: there is no location to go back to, and the
    /// chosen city must not be lost for it.
    func useDeviceLocation() {
        guard !permissionRefused else { return }
        let hadCity = store?.chosenCity() != nil
        isStarted = true
        if hadCity {
            // Clearing posts the change; `chosenCityChanged()` then publishes and asks for a fix.
            store?.clearChosenCity()
            return
        }
        handle(manager.authorizationStatus)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        guard isStarted else { return }
        handle(manager.authorizationStatus)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        isRequesting = false
        let fix = Coordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        deviceFix = fix
        fixDate = Date()
        fixZone = TimeZone.current.identifier
        store?.saveLastKnown(fix)
        publishPlace()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Required by requestLocation(). A failed fix keeps whatever was published before:
        // an earlier fix, the last known place, or nothing (the labelled Makkah default).
        isRequesting = false
    }

    private func handle(_ status: CLAuthorizationStatus) {
        authorizationStatus = status
        if store?.chosenCity() != nil {
            // The person picked a city: no prompt and no location request.
            isRequesting = false
            publishPlace()
            return
        }
        switch status {
        case .notDetermined:
            isRequesting = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isRequesting = true
            manager.requestLocation()
        case .denied, .restricted:
            isRequesting = false
            deviceFix = nil
            publishPlace()
        @unknown default:
            isRequesting = false
            deviceFix = nil
            publishPlace()
        }
    }

    /// Another screen set or cleared the chosen city.
    private func chosenCityChanged() {
        publishPlace()
        // Back on the phone's location: a provider that was already running asks for a fix.
        if isStarted, !usesChosenCity, !permissionRefused {
            handle(manager.authorizationStatus)
        }
    }

    /// Works out the place from the store and this launch's fix and publishes what changed.
    private func publishPlace() {
        let chosen = store?.chosenCity()
        let lastKnown = store?.lastKnown()
        let resolved = PlaceResolver.resolve(chosenCity: chosen, deviceFix: deviceFix, lastKnown: lastKnown)
        if coordinate != resolved.coordinate {
            coordinate = resolved.coordinate
        }
        if source != resolved.source {
            source = resolved.source
        }
        if chosenCityName != chosen?.cityName {
            chosenCityName = chosen?.cityName
        }
        // A fresh location keeps the time zone it was found in. The app can stay in memory through a
        // flight: the old coordinate must never pass for a place on the new clock.
        let zone = resolved.source == .device
            ? fixZone
            : PlaceResolver.ownZone(source: resolved.source, chosenCity: chosen, lastKnown: lastKnown)?.identifier
        if placeTimeZoneIdentifier != zone {
            placeTimeZoneIdentifier = zone
        }
        let unknownZone = PlaceResolver.usesDeviceZoneForCity(chosenCity: chosen)
        if cityZoneIsUnknown != unknownZone {
            cityZoneIsUnknown = unknownZone
        }
        if unknownZone, let chosen {
            findTimeZone(for: chosen)
        }
    }

    /// A city saved before the list carried time zones has only the phone's zone. Looks the
    /// city up in the bundled list (on the device, no network call) and saves its own zone.
    /// The store then tells every provider, and the times move to the city's clock.
    private func findTimeZone(for city: SavedPlace) {
        guard let store else { return }
        let key = PlaceNameProvider.cacheKey(for: city.coordinate)
        guard zoneLookupKey != key else { return }
        zoneLookupKey = key
        let coordinate = city.coordinate
        Task {
            guard let identifier = await PlaceNameProvider.shared.timeZoneIdentifier(near: coordinate) else {
                return
            }
            DispatchQueue.main.async {
                // Only if the same city is still the chosen one.
                guard let current = store.chosenCity(), current.coordinate == coordinate else { return }
                store.setChosenCityTimeZone(identifier)
            }
        }
    }
}
