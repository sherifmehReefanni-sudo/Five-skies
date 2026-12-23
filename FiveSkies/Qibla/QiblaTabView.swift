import SwiftUI
import UIKit

/// The Qibla screen: living sky, a compass whose needle points toward the Kaaba, and turn guidance.
/// It opens over Today from the Qibla button there, with a Done button when `onDone` is given.
/// It stays on a sky, so its text and icons stay light in both skins.
struct QiblaTabView: View {
    // TodayView receives its LocationProvider from FiveSkiesApp rather than the environment,
    // so this screen owns its own instance, started the same way.
    @StateObject private var location: LocationProvider
    @StateObject private var headingProvider: HeadingProvider
    @State private var locatingTimedOut = false

    /// How long to wait for the first fix before showing the Makkah fallback, as on Today.
    private static let locatingTimeout: UInt64 = 4_000_000_000

    private let launch: LaunchOptions
    private let qiblaLaunch: QiblaLaunchOptions
    /// Closes the screen. nil hides the Done button.
    private let onDone: (() -> Void)?

    init(onDone: (() -> Void)? = nil) {
        self.onDone = onDone
        let launch = LaunchOptions()
        let qiblaLaunch = QiblaLaunchOptions()
        self.launch = launch
        self.qiblaLaunch = qiblaLaunch
        _location = StateObject(wrappedValue: LocationProvider())
        _headingProvider = StateObject(wrappedValue: HeadingProvider(fixedHeading: qiblaLaunch.fixedHeading))
    }

    var body: some View {
        QiblaScreen(
            place: place,
            isLocating: isLocating,
            fixedPhase: launch.fixedPhase,
            heading: headingProvider.heading,
            headingAccuracy: headingProvider.accuracy,
            compassAvailable: headingProvider.isAvailable,
            pillOpensSettings: requestsLocation && location.isDenied,
            requestLocation: requestLocation,
            onDone: onDone
        )
            .fsLightStatusBar()
            .onAppear {
                if requestsLocation {
                    location.start()
                }
                headingProvider.start()
            }
            .onDisappear {
                headingProvider.stop()
            }
            .task {
                guard requestsLocation, !locatingTimedOut else { return }
                do {
                    try await Task.sleep(nanoseconds: Self.locatingTimeout)
                } catch {
                    return
                }
                locatingTimedOut = true
            }
    }

    /// True while the first device fix is still expected, so no fallback direction is shown yet.
    private var isLocating: Bool {
        if qiblaLaunch.forcesLocating {
            return true
        }
        return requestsLocation && location.coordinate == nil && !locatingTimedOut && location.isAwaitingFix
    }

    /// Where the tab is for. The `-FSFixedCoordinate` override uses the device time zone;
    /// with no location the labelled Makkah fallback is used, in Makkah's own time zone.
    private var place: Place {
        if let fixed = qiblaLaunch.fixedCoordinate {
            return Place.device(fixed)
        }
        if launch.fixedPhase != nil {
            return Place.makkahFallback
        }
        if let known = location.knownPlace {
            return known
        }
        return Place.makkahFallback
    }

    private func requestLocation() {
        guard requestsLocation else { return }
        location.requestAgain()
    }

    private var requestsLocation: Bool {
        qiblaLaunch.fixedCoordinate == nil && !qiblaLaunch.forcesLocating && launch.requestsLocation
    }
}

private struct QiblaScreen: View {
    let place: Place
    let isLocating: Bool
    let fixedPhase: Prayer?
    let heading: Double?
    /// Reported compass accuracy in degrees; negative when the compass needs calibrating.
    let headingAccuracy: Double?
    /// False on a device with no compass.
    let compassAvailable: Bool
    let pillOpensSettings: Bool
    let requestLocation: () -> Void
    let onDone: (() -> Void)?

    @ScaledMetric(relativeTo: .largeTitle) private var bearingSize: CGFloat = 60
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    private var resolved: Coordinate {
        place.coordinate
    }

    /// The Qibla direction is undefined at the Kaaba itself, so the fallback shows no number.
    private var bearing: Double? {
        guard !isLocating else { return nil }
        return resolved == .makkah ? nil : QiblaBearing.degrees(from: resolved)
    }

    private var guidance: QiblaGuidance.State {
        QiblaGuidance.state(bearing: bearing, heading: heading)
    }

    /// The compass exists but has not given its first reading yet.
    private var isStartingCompass: Bool {
        bearing != nil && heading == nil && compassAvailable
    }

    /// The compass is reading, but not well enough to trust.
    private var needsCalibration: Bool {
        bearing != nil && heading != nil && QiblaGuidance.headingQuality(accuracy: headingAccuracy) == .low
    }

    /// Great circle distance from the place to the Kaaba in metres, or nil when there is no direction.
    private var distanceToMakkah: Double? {
        guard bearing != nil else { return nil }
        return QiblaGuidance.distanceMetres(
            fromLatitude: resolved.latitude,
            longitude: resolved.longitude,
            toLatitude: Coordinate.makkah.latitude,
            longitude: Coordinate.makkah.longitude
        )
    }

    var body: some View {
        ZStack {
            QiblaSky(place: place, fixedPhase: fixedPhase)
            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    QiblaCompass(bearing: bearing, heading: heading, guidance: guidance)
                        .padding(.top, 24)
                    bearingLabel
                        .padding(.top, 20)
                        .padding(.horizontal, 20)
                    guidancePill
                        .padding(.top, 16)
                        .padding(.horizontal, 20)
                    if needsCalibration {
                        calibrationHint
                            .padding(.top, 10)
                            .padding(.horizontal, 20)
                    }
                    if !isLocating && bearing == nil {
                        locationHelp
                            .padding(.top, 16)
                            .padding(.horizontal, 20)
                    }
                    if let bearing = bearing {
                        detailsCard(bearing: bearing)
                            .padding(.top, 16)
                            .padding(.horizontal, 20)
                    }
                    Color.clear
                        .frame(height: 24)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .foregroundStyle(FSColor.onSky)
        }
    }

    private var header: some View {
        // At the accessibility sizes the title and Done share the first row and the pill gets its own.
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text("Qibla")
                    .fsDisplayFont(size: 38, relativeTo: .largeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("qiblaTitle")
                Spacer(minLength: 8)
                if !typeSize.isAccessibilitySize {
                    locationPill
                }
                if let onDone {
                    doneButton(onDone)
                }
            }
            if typeSize.isAccessibilitySize {
                locationPill
            }
        }
    }

    /// The pill never wraps, so it stops growing where its longest text still fits the screen.
    private var locationPill: some View {
        LocationPill(
            text: locationText,
            opensSettings: pillOpensSettings,
            identifier: "qiblaLocationPill",
            request: requestLocation
        )
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func doneButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("Done")
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.onSky)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(FSColor.onSky.opacity(0.16)))
                .overlay(Capsule().strokeBorder(FSColor.onSky.opacity(0.3), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Goes back to Today"))
        .accessibilityIdentifier("qiblaDone")
    }

    /// Same rules as the Today pill.
    private var locationText: String {
        if isLocating {
            return LocationPillText.locating
        }
        return place.isFallback ? LocationPillText.fallback : LocationPillText.current
    }

    @ViewBuilder
    private var bearingLabel: some View {
        if isLocating {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(FSColor.onSky)
                    .controlSize(.regular)
                Text("Finding your location")
                    .font(.title2.weight(.heavy))
                    .fsSkyText(shadow: 0.5, radius: 17, y: 10)
                    .fsOneLine(minimumScale: 0.6)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("qiblaLocating")
        } else if let bearing = bearing {
            Text(QiblaGuidance.bearingText(bearing))
                .font(.system(size: bearingSize, weight: .black))
                .kerning(-2)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .fsSkyText(shadow: 0.5, radius: 17, y: 10)
                .accessibilityIdentifier("qiblaBearing")
        } else {
            Text("Set your location")
                .font(.largeTitle.weight(.black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fsSkyText(shadow: 0.5, radius: 17, y: 10)
                .accessibilityIdentifier("qiblaBearing")
        }
    }

    private var guidancePill: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: isLocating ? "location.circle" : iconName)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(guidance == .aligned ? QiblaPalette.mint : QiblaPalette.gold)
                    .accessibilityHidden(true)
                Text(pillText)
                    .font(.subheadline.weight(.bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Capsule().fill(QiblaPalette.ink.opacity(0.55)))
            .overlay(
                Capsule().strokeBorder(
                    guidance == .aligned ? QiblaPalette.mint.opacity(0.8) : FSColor.onSky.opacity(0.3),
                    lineWidth: 1
                )
            )
            if !isLocating, let detail = QiblaGuidance.turnDetail(heading: heading, bearing: bearing) {
                // On its own dark capsule: small text straight on a day sky is too faint to read.
                Text(verbatim: detail)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(FSColor.onSky)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(QiblaPalette.ink.opacity(0.55)))
                    .accessibilityLabel(Text(QiblaGuidance.spokenTurnDetail(heading: heading, bearing: bearing) ?? detail))
                    .accessibilityIdentifier("qiblaTurnDetail")
            }
        }
    }

    private var pillText: String {
        if isLocating {
            return "The direction appears as soon as your location is found"
        }
        if isStartingCompass {
            return "Starting the compass"
        }
        return guidance.text
    }

    /// Shown when the compass reports poor accuracy.
    private var calibrationHint: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.footnote.weight(.bold))
                .foregroundStyle(QiblaPalette.gold)
                .accessibilityHidden(true)
            Text("Compass accuracy is low. Move your iPhone in a figure of eight, away from metal and magnets.")
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(skyPanel(MoreMetrics.controlRadius))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("qiblaCalibration")
    }

    /// Shown when there is no location to work the direction out from.
    private var locationHelp: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(pillOpensSettings ? "Location is off" : "No location yet")
                .font(.headline.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Text("The Qibla direction is worked out from where you are. Your location stays on this iPhone.")
                .font(.subheadline)
                .foregroundStyle(FSColor.onSkySecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if pillOpensSettings {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } else {
                    requestLocation()
                }
            } label: {
                Text(pillOpensSettings ? "Open Settings" : "Use my location")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(QiblaPalette.ink)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(QiblaPalette.gold))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("qiblaLocationHelpButton")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(skyPanel(MoreMetrics.cardRadius))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qiblaLocationHelp")
    }

    /// The direction in plain numbers, for use with or without the compass.
    private func detailsCard(bearing: Double) -> some View {
        VStack(spacing: 0) {
            detailRow(
                title: "Direction",
                value: "\(QiblaGuidance.wholeDegrees(bearing))° from north",
                spoken: QiblaGuidance.spokenBearing(bearing),
                identifier: "qiblaDetailDirection"
            )
            if let metres = distanceToMakkah {
                let rounded = Double(QiblaGuidance.roundedKilometres(metres)) * 1000
                Rectangle()
                    .fill(FSColor.onSky.opacity(0.16))
                    .frame(height: 1)
                    .accessibilityHidden(true)
                detailRow(
                    title: "Distance to Makkah",
                    value: "About \(PlaceFormatting.distanceText(rounded))",
                    spoken: nil,
                    identifier: "qiblaDistance"
                )
            }
            if let heading = heading {
                Rectangle()
                    .fill(FSColor.onSky.opacity(0.16))
                    .frame(height: 1)
                    .accessibilityHidden(true)
                detailRow(
                    title: "You are facing",
                    value: QiblaGuidance.bearingText(heading),
                    spoken: QiblaGuidance.spokenBearing(heading),
                    identifier: "qiblaDetailHeading"
                )
            }
            if !compassAvailable && heading == nil {
                Rectangle()
                    .fill(FSColor.onSky.opacity(0.16))
                    .frame(height: 1)
                    .accessibilityHidden(true)
                Text("No compass here. Find north another way, then turn clockwise to the direction above.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.onSkySecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("qiblaNoCompassNote")
            }
        }
        .padding(.horizontal, 16)
        .background(skyPanel(MoreMetrics.cardRadius))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qiblaDetails")
    }

    private func detailRow(title: String, value: String, spoken: String?, identifier: String) -> some View {
        FSAdaptiveStack(alignment: .firstTextBaseline, spacing: 12, stackedSpacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.onSkySecondary)
            Spacer(minLength: 0)
            Text(verbatim: value)
                .font(.subheadline.weight(.heavy))
                .monospacedDigit()
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, typeSize.isAccessibilitySize ? 6 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: spoken ?? value))
        .accessibilityIdentifier(identifier)
    }

    /// A dark see-through panel that keeps light text readable on any sky.
    private func skyPanel(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape
            .fill(QiblaPalette.ink.opacity(0.55))
            .overlay(shape.strokeBorder(FSColor.onSky.opacity(0.22), lineWidth: 1))
    }

    private var iconName: String {
        switch guidance {
        case .needsLocation: return "location.slash"
        case .noCompass: return "safari"
        case .aligned: return "checkmark.circle.fill"
        case .turnRight: return "arrow.right"
        case .turnLeft: return "arrow.left"
        }
    }
}

enum QiblaPalette {
    static let gold = Color(hex: 0xFBC56A)
    static let goldLight = Color(hex: 0xFFF1C9)
    static let mint = Color(hex: 0x8FF0C8)
    static let ink = Color(hex: 0x120B1F)
}

/// The app sky for the current prayer period at the place, or the forced phase.
/// The sun and moon are hidden so nothing bright sits behind the compass and bearing.
private struct QiblaSky: View {
    let place: Place
    let fixedPhase: Prayer?

    @Environment(\.appClock) private var clock
    private let service = PrayerTimesService()

    var body: some View {
        TimelineView(.periodic(from: clock.now(), by: 60)) { _ in
            let current = phase(at: clock.now())
            ZStack {
                SkyView(phase: current, showsCelestial: false)
                SkyLegibilityScrim(phase: current)
                // The compass, direction and cards sit below where the scrim has faded out.
                SkyReadingTint(phase: current)
            }
        }
    }

    private func phase(at now: Date) -> Prayer {
        if let fixed = fixedPhase {
            return fixed
        }
        return service.prayerDay(for: place, on: now)?.skyPhase(at: now) ?? .isha
    }
}
