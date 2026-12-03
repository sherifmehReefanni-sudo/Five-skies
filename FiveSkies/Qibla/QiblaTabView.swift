import SwiftUI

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
            pillOpensSettings: requestsLocation && location.isDenied,
            requestLocation: requestLocation,
            onDone: onDone
        )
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
        if let coordinate = location.coordinate {
            return Place.device(coordinate)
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
    let pillOpensSettings: Bool
    let requestLocation: () -> Void
    let onDone: (() -> Void)?

    @ScaledMetric(relativeTo: .largeTitle) private var bearingSize: CGFloat = 60
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34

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
                        .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .foregroundStyle(FSColor.onSky)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Qibla")
                .font(.system(size: titleSize, weight: .heavy))
                .kerning(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("qiblaTitle")
            Spacer(minLength: 8)
            LocationPill(
                text: locationText,
                opensSettings: pillOpensSettings,
                identifier: "qiblaLocationPill",
                request: requestLocation
            )
            if let onDone {
                Button(action: onDone) {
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
        }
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 17, y: 10)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("qiblaLocating")
        } else if let bearing = bearing {
            Text(QiblaGuidance.bearingText(bearing))
                .font(.system(size: bearingSize, weight: .black))
                .kerning(-2)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 17, y: 10)
                .accessibilityIdentifier("qiblaBearing")
        } else {
            Text("Set your location")
                .font(.largeTitle.weight(.black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 17, y: 10)
                .accessibilityIdentifier("qiblaBearing")
        }
    }

    private var guidancePill: some View {
        HStack(spacing: 8) {
            Image(systemName: isLocating ? "location.circle" : iconName)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(guidance == .aligned ? QiblaPalette.mint : QiblaPalette.gold)
                .accessibilityHidden(true)
            Text(isLocating ? "The direction appears as soon as your location is found" : guidance.text)
                .font(.subheadline.weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .background(Capsule().fill(Color(hex: 0x120B1F, opacity: 0.55)))
        .overlay(Capsule().strokeBorder(FSColor.onSky.opacity(0.3), lineWidth: 1))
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
