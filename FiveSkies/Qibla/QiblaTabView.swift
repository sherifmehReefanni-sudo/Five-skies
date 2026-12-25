import SwiftUI
import UIKit

/// The Qibla screen: the sky of the hour with a compass on it. Turning the iPhone turns the sky, and
/// when it faces the Qibla the light comes to the middle and the horizon settles. What to do is said
/// on the ground below.
/// It opens over Today from the Qibla button there, with a Done button when `onDone` is given.
struct QiblaTabView: View {
    // TodayView receives its LocationProvider from FiveSkiesApp rather than the environment,
    // so this screen owns its own instance, started the same way.
    @StateObject private var location: LocationProvider
    @StateObject private var headingProvider: HeadingProvider
    @State private var locatingTimedOut = false
    /// The app's own background, behind the tab underneath. Read for the hour only, never moved from here.
    @Environment(WorldCamera.self) private var world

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
            phase: world.phase,
            place: place,
            isLocating: isLocating,
            heading: headingProvider.heading,
            headingAccuracy: headingProvider.accuracy,
            compassAvailable: headingProvider.isAvailable,
            isLocationDenied: requestsLocation && location.isDenied,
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
    /// The hour of the sky.
    let phase: Prayer
    let place: Place
    let isLocating: Bool
    let heading: Double?
    /// Reported compass accuracy in degrees; negative when the compass needs calibrating.
    let headingAccuracy: Double?
    /// False on a device with no compass.
    let compassAvailable: Bool
    let isLocationDenied: Bool
    let requestLocation: () -> Void
    let onDone: (() -> Void)?

    /// This screen covers a tab that still owns the shared background, so it has one of its own.
    @State private var camera: WorldCamera
    @State private var turn: QiblaTurn
    @State private var headerHeight: Double = 100
    @State private var showsPicker = false

    @Environment(\.openURL) private var openURL
    @Environment(\.fsSkin) private var skin

    private static let page = WorldPage.other("qibla")
    /// The same side margin as Today.
    private static let margin = CGFloat(TodayLook.margin)

    init(
        phase: Prayer,
        place: Place,
        isLocating: Bool,
        heading: Double?,
        headingAccuracy: Double?,
        compassAvailable: Bool,
        isLocationDenied: Bool,
        requestLocation: @escaping () -> Void,
        onDone: (() -> Void)?
    ) {
        self.phase = phase
        self.place = place
        self.isLocating = isLocating
        self.heading = heading
        self.headingAccuracy = headingAccuracy
        self.compassAvailable = compassAvailable
        self.isLocationDenied = isLocationDenied
        self.requestLocation = requestLocation
        self.onDone = onDone
        _camera = State(initialValue: WorldCamera(phase: phase, sunFeel: QiblaCompass.sunFeel))
        var turn = QiblaTurn()
        turn.follow(heading)
        _turn = State(initialValue: turn)
    }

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
            WorldBackdrop()
                .ambientMotionPaused(showsPicker)
            GeometryReader { proxy in
                // It can report no size first.
                if proxy.size.width > 1, proxy.size.height > 1 {
                    page(QiblaLayout(stage: stage(proxy), headerHeight: headerHeight))
                }
            }
        }
        .onChange(of: heading) { _, now in
            turn.follow(now)
        }
        .onChange(of: phase) { _, now in
            camera.phase = now
        }
        .environment(camera)
        .sheet(isPresented: $showsPicker) {
            CityPickerSheet()
        }
    }

    /// The same stage `worldPage` works out, for the words.
    private func stage(_ proxy: GeometryProxy) -> WorldStage {
        let insets = proxy.safeAreaInsets
        return WorldStage(
            width: proxy.size.width + insets.leading + insets.trailing,
            height: proxy.size.height + insets.top + insets.bottom,
            topInset: insets.top,
            bottomInset: insets.bottom,
            phase: camera.phase,
            isDayGround: !skin.isDark
        )
    }

    private func page(_ layout: QiblaLayout) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                    .onGeometryChange(for: Double.self) { proxy in
                        Double(proxy.size.height)
                    } action: { height in
                        headerHeight = height
                    }
                QiblaCompass(bearing: bearing, heading: heading, guidance: guidance, layout: layout, sky: camera.sky)
                    .padding(.top, CGFloat(QiblaLayout.markRoom))
                    .padding(.bottom, CGFloat(QiblaLayout.foot + QiblaLayout.wordsRoom))
                ground
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .worldScroll(Self.page)
        .worldPage(Self.page, value: QiblaPose(headerHeight: headerHeight, bearing: bearing, turn: turn)) { stage in
            QiblaLayout.shot(stage, pose: QiblaPose(headerHeight: headerHeight, bearing: bearing, turn: turn))
        }
        .modifier(QiblaStatusBar(groundTop: layout.groundTop))
    }

    // MARK: On the sky

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text("Qibla")
                    .fsDisplayFont(size: 38, relativeTo: .largeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("qiblaTitle")
                Spacer(minLength: 8)
                if let onDone {
                    doneButton(onDone)
                }
            }
            placeButton
        }
        .foregroundStyle(Color(hex: camera.sky.ink))
        .padding(.horizontal, Self.margin)
        .padding(.top, 8)
    }

    private func doneButton(_ action: @escaping () -> Void) -> some View {
        let quiet = TodayLook.quietButton(on: camera.sky)
        return Button(action: action) {
            Text("Done")
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Color(hex: quiet.color, opacity: quiet.opacity), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
        .accessibilityHint(Text("Goes back to Today"))
        .accessibilityIdentifier("qiblaDone")
    }

    /// Where the direction is for. With a chosen city, or with location refused, it opens the city
    /// picker, which can change either. Otherwise it asks for the location again.
    private var placeButton: some View {
        let opensPicker = isLocationDenied || LocationPillText.hasChosenCity
        return Button {
            if opensPicker {
                showsPicker = true
            } else {
                requestLocation()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "location")
                    .accessibilityHidden(true)
                Text(verbatim: placeText)
            }
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
        .accessibilityHint(Text(opensPicker ? LocationPillText.changePlaceHint : LocationPillText.useLocationHint))
        .accessibilityIdentifier("qiblaLocationPill")
    }

    /// Same rules as on Today.
    private var placeText: String {
        if isLocating {
            return LocationPillText.locating
        }
        return place.isFallback ? LocationPillText.fallback : LocationPillText.current
    }

    // MARK: On the ground

    private var ground: some View {
        VStack(spacing: 0) {
            Group {
                if isLocating {
                    locatingWords
                } else if let bearing {
                    guidanceWords(bearing: bearing)
                } else {
                    locationHelp
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Self.margin)
            if needsCalibration {
                calibrationHint
                    .padding(.top, 14)
                    .padding(.horizontal, Self.margin)
            }
            if let bearing {
                details(bearing: bearing)
                    .padding(.top, 14)
            }
        }
        .foregroundStyle(FSColor.text)
    }

    private func headline(_ text: String) -> some View {
        Text(verbatim: text)
            .fsDisplayFont(size: 34, relativeTo: .largeTitle)
            .fsOneLine(minimumScale: 0.6)
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.body)
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var locatingWords: some View {
        VStack(spacing: 8) {
            FSAdaptiveStack(spacing: 12, stackedAlignment: .center) {
                ProgressView()
                    .tint(FSColor.accent)
                headline("Finding your location")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("qiblaLocating")
            line("The direction appears as soon as your location is found")
        }
    }

    @ViewBuilder
    private func guidanceWords(bearing: Double) -> some View {
        VStack(spacing: 4) {
            switch guidance {
            case .aligned:
                HStack(spacing: 10) {
                    mark("checkmark")
                    headline(guidance.text)
                }
                .foregroundStyle(FSColor.done)
            case .turnRight:
                HStack(spacing: 12) {
                    headline(guidance.text)
                    mark("arrow.right")
                }
            case .turnLeft:
                HStack(spacing: 12) {
                    mark("arrow.left")
                    headline(guidance.text)
                }
            case .noCompass, .needsLocation:
                // Without a reading the direction itself is what one needs.
                headline(QiblaGuidance.bearingText(bearing))
                    .accessibilityLabel(Text(verbatim: QiblaGuidance.spokenBearing(bearing)))
                    .accessibilityIdentifier("qiblaBearing")
            }
            if heading == nil {
                // The compass exists but has not given its first reading yet, or there is none.
                line(compassAvailable ? "Starting the compass" : guidance.text)
            } else {
                turnDetail
            }
        }
    }

    /// Always as high as its text, so the rows below stay where they are when it goes away.
    private var turnDetail: some View {
        ZStack {
            Text(verbatim: " ")
                .accessibilityHidden(true)
            if let detail = QiblaGuidance.turnDetail(heading: heading, bearing: bearing) {
                Text(verbatim: detail)
                    .foregroundStyle(FSColor.secondary)
                    .monospacedDigit()
                    .accessibilityLabel(Text(QiblaGuidance.spokenTurnDetail(heading: heading, bearing: bearing) ?? detail))
                    .accessibilityIdentifier("qiblaTurnDetail")
            }
        }
        .font(.title3.weight(.medium))
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title2.weight(.semibold))
            .accessibilityHidden(true)
    }

    /// Shown when the compass reports poor accuracy.
    private var calibrationHint: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.error)
                .accessibilityHidden(true)
            Text("Compass accuracy is low. Move your iPhone in a figure of eight, away from metal and magnets.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("qiblaCalibration")
    }

    /// Shown when there is no location to work the direction out from.
    private var locationHelp: some View {
        VStack(spacing: 10) {
            headline("Set your location")
                .accessibilityIdentifier("qiblaBearing")
            Text(isLocationDenied ? "Location is off" : "No location yet")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            line("The Qibla direction is worked out from where you are. Your location stays on this iPhone.")
            Button {
                if isLocationDenied {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } else {
                    requestLocation()
                }
            } label: {
                Text(isLocationDenied ? "Open Settings" : "Use my location")
            }
            .buttonStyle(WorldButtonStyle(fill: FSColor.accent, ink: FSColor.onAccent))
            .padding(.top, 6)
            .accessibilityIdentifier("qiblaLocationHelpButton")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qiblaLocationHelp")
    }

    /// The direction in plain numbers, for use with or without the compass.
    private func details(bearing: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FSRowGroup(dividerInset: FSRow.sideInset) {
                if let heading {
                    detailRow(
                        title: "Direction",
                        value: QiblaGuidance.bearingText(bearing),
                        spoken: QiblaGuidance.spokenBearing(bearing),
                        identifier: "qiblaBearing"
                    )
                    detailRow(
                        title: "You are facing",
                        value: QiblaGuidance.bearingText(heading),
                        spoken: QiblaGuidance.spokenBearing(heading),
                        identifier: "qiblaDetailHeading"
                    )
                }
                if let metres = distanceToMakkah {
                    let rounded = Double(QiblaGuidance.roundedKilometres(metres)) * 1000
                    detailRow(
                        title: "Distance to Makkah",
                        value: "About \(PlaceFormatting.distanceText(rounded))",
                        spoken: nil,
                        identifier: "qiblaDistance"
                    )
                }
            }
            Text("The light marks the Qibla, not the real sun or moon.")
                .font(.footnote)
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, FSRow.sideInset)
                .accessibilityIdentifier("qiblaLightNote")
            if !compassAvailable && heading == nil {
                line("No compass here. Find north another way, then turn clockwise to the direction above.")
                    .padding(.horizontal, FSRow.sideInset)
                    .accessibilityIdentifier("qiblaNoCompassNote")
            }
        }
        // The rows bring their own room at the sides; their words start under the title.
        .padding(.horizontal, Self.margin - FSRow.sideInset)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qiblaDetails")
    }

    private func detailRow(title: String, value: String, spoken: String?, identifier: String) -> some View {
        FSRow(title, value: value, trailing: .none)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: spoken ?? value))
            .accessibilityIdentifier(identifier)
    }
}

/// The clock over the sky, until the ground has scrolled up to it. A modifier of its own: only this
/// follows the scrolling.
private struct QiblaStatusBar: ViewModifier {
    let groundTop: Double

    @Environment(WorldCamera.self) private var camera

    func body(content: Content) -> some View {
        let isOverSky = camera.scroll < groundTop - Double(FSStatusBarRule.clockLine)
        content.fsLightStatusBar(isOverSky && QuranSkyInk.isLight(camera.sky))
    }
}
