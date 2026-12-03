import Foundation

/// What the widgets need from the app to compute prayer times: where, in which time zone,
/// and with which calculation method, Asr rule, high latitude choices and Hijri adjustment, so
/// the widgets work out the same times as the app. Compiled into the app and the widget extension.
struct SharedPrayerConfig: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var timeZoneIdentifier: String
    var isFallback: Bool
    var calculationMethod: PrayerCalculationMethod
    var asrRule: AsrRule
    var highLatitude: HighLatitudeSetting
    var polarFallback: PolarFallback
    /// The user's Hijri date adjustment in days (decides Ramadan for the Umm al-Qura Isha).
    var hijriAdjustment: Int

    /// The stored field names. The last three follow the settings' own storage keys.
    private enum CodingKeys: String, CodingKey {
        case latitude
        case longitude
        case timeZoneIdentifier
        case isFallback
        case calculationMethod
        case asrRule
        case highLatitude = "settings.highLatitudeRule"
        case polarFallback = "settings.polarFallback"
        case hijriAdjustment = "settings.hijriAdjustment"
    }

    init(
        place: Place,
        calculationMethod: PrayerCalculationMethod,
        asrRule: AsrRule,
        highLatitude: HighLatitudeSetting = HighLatitudeSetting.defaultSetting,
        polarFallback: PolarFallback = PolarFallback.defaultSetting,
        hijriAdjustment: Int = 0
    ) {
        latitude = place.coordinate.latitude
        longitude = place.coordinate.longitude
        timeZoneIdentifier = place.timeZone.identifier
        isFallback = place.isFallback
        self.calculationMethod = calculationMethod
        self.asrRule = asrRule
        self.highLatitude = highLatitude
        self.polarFallback = polarFallback
        self.hijriAdjustment = hijriAdjustment
    }

    /// A config stored before the high latitude settings existed has none of the three new
    /// fields; they then take their defaults. An unknown value also falls back to the default.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
        timeZoneIdentifier = try container.decode(String.self, forKey: .timeZoneIdentifier)
        isFallback = try container.decode(Bool.self, forKey: .isFallback)
        calculationMethod = try container.decode(PrayerCalculationMethod.self, forKey: .calculationMethod)
        asrRule = try container.decode(AsrRule.self, forKey: .asrRule)
        let rule = try? container.decodeIfPresent(String.self, forKey: .highLatitude)
        highLatitude = rule.flatMap { $0 }.flatMap(HighLatitudeSetting.init(rawValue:)) ?? HighLatitudeSetting.defaultSetting
        let polar = try? container.decodeIfPresent(String.self, forKey: .polarFallback)
        polarFallback = polar.flatMap { $0 }.flatMap(PolarFallback.init(rawValue:)) ?? PolarFallback.defaultSetting
        let days = try? container.decodeIfPresent(Int.self, forKey: .hijriAdjustment)
        hijriAdjustment = days.flatMap { $0 } ?? 0
    }

    /// `base` with every stored calculation choice applied. The widgets and the app both go
    /// through the same three steps, so they show the same times.
    func configured(_ base: PrayerTimesService) -> PrayerTimesService {
        base
            .applying(method: calculationMethod, asrRule: asrRule)
            .applying(highLatitude: highLatitude, polarFallback: polarFallback)
            .applying(hijriAdjustment: hijriAdjustment)
    }

    /// The labelled Makkah fallback with the default method and Asr rule.
    static var fallback: SharedPrayerConfig {
        SharedPrayerConfig(
            place: .makkahFallback,
            calculationMethod: AppSettings.defaultCalculationMethod,
            asrRule: AppSettings.defaultAsrRule
        )
    }

    /// The stored place. An unknown time zone identifier falls back to Makkah's zone.
    var place: Place {
        Place(
            coordinate: Coordinate(latitude: latitude, longitude: longitude),
            timeZone: TimeZone(identifier: timeZoneIdentifier) ?? Place.makkahFallback.timeZone,
            isFallback: isFallback
        )
    }

    /// Whether the coordinate is a real place on Earth.
    var isValid: Bool {
        latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// Reads and writes `SharedPrayerConfig` as JSON in the App Group's UserDefaults.
/// When the App Group container is missing (for example in unsigned simulator builds) the suite
/// can be nil; then nothing is stored and readers get the Makkah fallback.
struct SharedPrayerConfigStore {
    static let appGroupIdentifier = "group.app.fiveskies.ios"
    static let storageKey = "widgets.sharedPrayerConfig"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    /// The store in the shared App Group suite.
    static var shared: SharedPrayerConfigStore {
        SharedPrayerConfigStore(defaults: UserDefaults(suiteName: appGroupIdentifier))
    }

    /// The stored config, or nil when there is none or it cannot be read.
    func load() -> SharedPrayerConfig? {
        guard let data = defaults?.data(forKey: Self.storageKey),
              let config = try? JSONDecoder().decode(SharedPrayerConfig.self, from: data),
              config.isValid
        else {
            return nil
        }
        return config
    }

    /// The stored config, or the Makkah fallback.
    func loadOrFallback() -> SharedPrayerConfig {
        load() ?? .fallback
    }

    /// Stores `config`. Returns true only when the stored value changed, so callers
    /// reload widget timelines only when there is something new to show.
    @discardableResult
    func save(_ config: SharedPrayerConfig) -> Bool {
        guard let defaults = defaults, config != load(),
              let data = try? JSONEncoder().encode(config)
        else {
            return false
        }
        defaults.set(data, forKey: Self.storageKey)
        return true
    }
}
