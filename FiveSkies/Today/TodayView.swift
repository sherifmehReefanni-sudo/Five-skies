import SwiftUI
import UIKit

/// The Today tab: the day as five horizons, one for each prayer, with the present one open. Below the
/// fifth the page goes on to the ground with the rest of the day (`TodayGround`).
struct TodayView: View {
    @ObservedObject var location: LocationProvider
    let service: PrayerTimesService
    let requestsLocation: Bool

    @Environment(\.appClock) private var clock
    @EnvironmentObject private var settings: AppSettings
    @State private var locatingTimedOut = false

    /// How long to wait for the first fix before showing the Makkah fallback (4 seconds).
    private static let locatingTimeout: UInt64 = 4_000_000_000

    // Written out because the private @State above would make the memberwise init private.
    init(location: LocationProvider, service: PrayerTimesService, requestsLocation: Bool) {
        _location = ObservedObject(wrappedValue: location)
        self.service = service
        self.requestsLocation = requestsLocation
    }

    var body: some View {
        let configured = service
            .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
            .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
            .applying(hijriAdjustment: settings.hijriAdjustment)
        return TimelineView(.periodic(from: clock.now(), by: 30)) { _ in
            TodayScreen(
                now: clock.now(),
                place: place,
                service: configured,
                placeText: placeText,
                placeNote: placeNote,
                isDenied: requestsLocation && location.isDenied,
                requestLocation: requestLocation
            )
        }
        .onAppear {
            if requestsLocation {
                location.start()
            }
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

    /// Where the times are for, or nil while the first device fix is still expected.
    private var place: Place? {
        if let known = location.knownPlace {
            return known
        }
        if requestsLocation && !locatingTimedOut && location.isAwaitingFix {
            return nil
        }
        return Place.makkahFallback
    }

    /// What to know about the place, above all when alerts are waiting for a location. Without this
    /// line they would run out with only Settings saying why.
    private var placeNote: String? {
        if let note = location.cityZoneNote { return note }
        guard requestsLocation else { return nil }
        if location.isOnAnotherClock { return PlaceStatusText.movedNote }
        if location.knownPlace == nil, locatingTimedOut, location.isAwaitingFix { return PlaceStatusText.noAlertsYetNote }
        return nil
    }

    private var placeText: String {
        guard let place = place else { return LocationPillText.locating }
        return place.isFallback ? LocationPillText.fallback : LocationPillText.current
    }

    private func requestLocation() {
        guard requestsLocation else { return }
        location.requestAgain()
    }
}

private struct TodayScreen: View {
    let now: Date
    /// nil while locating: the layout is shown with placeholder times.
    let place: Place?
    let service: PrayerTimesService
    let placeText: String
    /// Set while a chosen city's times are on the phone's clock, or alerts wait for a location.
    let placeNote: String?
    /// Location permission was refused, so only the city picker helps.
    let isDenied: Bool
    let requestLocation: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    /// The marks beside the names.
    @State private var prayed: Set<Prayer> = []
    /// The marks of the day the tile is about. The same, except between midnight and Fajr.
    @State private var tileMarks: Set<Prayer> = []
    /// What the tile shows: a marked prayer joins once its stars have arrived.
    @State private var tile: Set<Prayer> = []
    @State private var arrivals = 0
    /// The prayer opened by hand; nil follows the day.
    @State private var chosen: Prayer?
    @State private var spots = TodaySpots()
    @State private var headerHeight: Double = 44
    @State private var detailHeights: [Prayer: Double] = [:]
    @State private var buttonHeights: [Prayer: Double] = [:]
    @State private var showsSettings = false
    @State private var showsDay = false
    @State private var showsPicker = false
    @State private var celebrates = false
    @State private var openCount = 0
    @State private var markCount = 0
    @State private var unmarkCount = 0
    @AccessibilityFocusState private var focus: Prayer?
    @ScaledMetric(relativeTo: .largeTitle) private var namePercent: CGFloat = 100
    @ScaledMetric(relativeTo: .body) private var textLine: CGFloat = 24
    @AppStorage(FirstNameStore.storageKey) private var firstName: String = ""

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: NotificationScheduler
    /// Holds whether the Qibla screen is open over Today, so old Qibla links can open it too.
    @EnvironmentObject private var navigator: QuranNavigator
    @Environment(WorldCamera.self) private var camera
    @Environment(WorldSparks.self) private var sparks
    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    private let store = PrayedStore()

    private static let groundID = "todayGround"

    private var isLocating: Bool {
        place == nil
    }

    var body: some View {
        let shown = place ?? Place.makkahFallback
        let outcome = service.prayerDayOutcome(for: shown, on: now)
        let marked = outcome.day?.trackedDate(at: now) ?? now
        WorldTab {
            GeometryReader { proxy in
                if let day = outcome.day {
                    horizons(
                        day: day,
                        marked: marked,
                        timeZone: shown.timeZone,
                        notices: isLocating ? [] : Self.notices(for: outcome, placeNote: placeNote),
                        stage: stage(proxy)
                    )
                } else {
                    unavailable(outcome, timeZone: shown.timeZone, stage: stage(proxy))
                }
            }
        }
        .overlay {
            if celebrates {
                TodayCelebration {
                    withAnimation(motionEnabled ? .easeOut(duration: 0.25) : nil) { celebrates = false }
                }
                .transition(.opacity)
            }
        }
        // The sky rests while another screen covers it. The covers below are outside of this.
        .ambientMotionPaused(showsSettings || showsDay || showsPicker || navigator.showsQibla)
        .sensoryFeedback(.selection, trigger: openCount)
        .sensoryFeedback(.success, trigger: markCount)
        .sensoryFeedback(.impact(weight: .light), trigger: unmarkCount)
        // Also when coming back from You, where the tracker can change today.
        .onAppear { reload(outcome.day) }
        .task(id: [marked, outcome.day?.markDate(for: .fajr, at: now) ?? now].map(store.dayKey)) {
            reload(outcome.day)
        }
        .onBackupRestored { reload(outcome.day) }
        // Coming back later, the page opens at the present prayer again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { chosen = nil }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsHomeView(place: place, isSheet: true)
                .environmentObject(settings)
                .environmentObject(scheduler)
        }
        .sheet(isPresented: $showsDay) {
            DayView(service: service, place: place ?? Place.makkahFallback)
                .environmentObject(settings)
        }
        .sheet(isPresented: $showsPicker) {
            CityPickerSheet()
        }
        .fullScreenCover(isPresented: $navigator.showsQibla) {
            QiblaTabView(onDone: { navigator.showsQibla = false })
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

    private func look(on stage: WorldStage, open: Prayer) -> TodayLook {
        TodayLook(
            isStacked: typeSize.isAccessibilitySize,
            nameSize: TodayLook.nameSize(factor: Double(namePercent) / 100, width: stage.width, height: stage.height),
            textLine: Double(textLine),
            headerHeight: headerHeight,
            // Its own measure; one that was never open yet starts from the tallest known.
            detailHeight: detailHeights[open] ?? detailHeights.values.max() ?? 58,
            buttonsHeight: buttonHeights[open] ?? buttonHeights.values.max() ?? 52
        )
    }

    /// The lines at the top of the page, in the engine's own words: why the sun gives no times here
    /// and that the times are from the substitute latitude, then the note about the place. Empty on a
    /// normal day.
    static func notices(for outcome: PrayerDayOutcome, placeNote: String?) -> [String] {
        var lines: [String] = []
        if let substitute = outcome.substituteNote {
            if let reason = outcome.reason {
                lines.append(reason.message)
            }
            lines.append(substitute)
        }
        if let placeNote {
            lines.append(placeNote)
        }
        return lines
    }

    // MARK: - The five horizons

    /// What the picture is framed from. A change of any of it moves the camera.
    private struct Framing: Equatable {
        let look: TodayLook
        let open: Prayer
    }

    private func horizons(day: PrayerDay, marked: Date, timeZone: TimeZone, notices: [String], stage: WorldStage) -> some View {
        // Not the period of the sky, which turns to Maghrib a while before the prayer begins.
        let phase = day.currentPrayer(at: now) ?? .dhuhr
        let open = chosen ?? phase
        let look = look(on: stage, open: open)
        let layout = look.layout(on: stage, open: open)
        let isDayGround = stage.isDayGround
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        TodayBands(
                            bands: bands(for: day, timeZone: timeZone),
                            open: open,
                            look: look,
                            stage: stage,
                            layout: layout,
                            spots: spots,
                            focus: $focus,
                            actions: actions(phase: phase, day: day),
                            measured: note
                        )
                        header(timeZone: timeZone, marked: marked, notices: notices, ink: Color(hex: WorldSky.of(.fajr).ink))
                    }
                    .frame(height: TodayLook.groundTop(layout) - stage.topInset, alignment: .topLeading)
                    .contentShape(Rectangle())
                    // Sideways, because up and down scrolls the page.
                    .simultaneousGesture(swipe(from: open, phase: phase))
                    ground(timeZone: timeZone, marked: marked, peek: look.peek) {
                        withAnimation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.9) : nil) {
                            reader.scrollTo(Self.groundID, anchor: .top)
                        }
                    }
                    .id(Self.groundID)
                }
            }
            .modifier(TodayPage(spots: spots) { scroll in
                TodayLook.clockIsLight(scroll: scroll, layout: layout, isDayGround: isDayGround)
            })
            .worldPage(.today, value: Framing(look: look, open: open), scroll: { spots.scroll }) { stage in
                look.shot(on: stage, open: open)
            }
        }
        .onChange(of: phase) { _, _ in
            chosen = nil
        }
    }

    private func bands(for day: PrayerDay, timeZone: TimeZone) -> [TodayBand] {
        let format = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)
        let current = day.currentPrayer(at: now)
        let next = day.nextPrayer(after: now).prayer
        return Prayer.allCases.map { prayer in
            let time = day.time(of: prayer).formatted(format)
            let isPrayed = prayed.contains(prayer)
            let label = prayer.plainLabel.prefix(1).uppercased() + prayer.plainLabel.dropFirst()
            return TodayBand(
                prayer: prayer,
                time: isLocating ? "--:--" : time,
                line: isLocating ? PlaceStatusText.finding : TodayWords.line(for: prayer, day: day, now: now),
                plainLabel: settings.newToIslam && !isLocating ? label : nil,
                spokenState: TodayWords.spokenState(
                    time: isLocating ? "Not known yet" : time,
                    isNow: !isLocating && prayer == current,
                    isNext: !isLocating && prayer == next,
                    isPrayed: isPrayed
                ),
                isPrayed: isPrayed
            )
        }
    }

    private func actions(phase: Prayer, day: PrayerDay) -> TodayBandActions {
        TodayBandActions(
            open: { show($0, phase: phase) },
            openSpoken: { prayer in
                show(prayer, phase: phase)
                Task { @MainActor in
                    // The closed horizon that had the focus is gone; the open name takes it.
                    try? await Task.sleep(for: .seconds(0.1))
                    focus = prayer
                }
            },
            toggle: { toggle($0, in: day) },
            qibla: { navigator.openQibla() }
        )
    }

    private func show(_ prayer: Prayer, phase: Prayer) {
        guard prayer != (chosen ?? phase) else { return }
        chosen = prayer == phase ? nil : prayer
        openCount += 1
    }

    private func swipe(from open: Prayer, phase: Prayer) -> some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { drag in
                let across = Double(drag.translation.width), down = Double(drag.translation.height)
                if let next = TodayLook.swiped(from: open, across: across, down: down) {
                    show(next, phase: phase)
                }
            }
    }

    /// Text sizes and long lines change how tall the open horizon has to be.
    private func note(_ prayer: Prayer, _ measure: TodayMeasure) {
        switch measure {
        case .detail(let height):
            detailHeights[prayer] = height.rounded(.up)
        case .buttons(let height):
            buttonHeights[prayer] = height.rounded(.up)
        }
    }

    // MARK: - Marking

    private func reload(_ day: PrayerDay?) {
        readMarks(day)
        tile = tileMarks
    }

    private func readMarks(_ day: PrayerDay?) {
        tileMarks = store.prayers(on: day?.trackedDate(at: now) ?? now)
        prayed = Set(Prayer.allCases.filter { prayer in
            store.prayers(on: day?.markDate(for: prayer, at: now) ?? now).contains(prayer)
        })
    }

    private func toggle(_ prayer: Prayer, in day: PrayerDay) {
        let marking = !prayed.contains(prayer)
        let date = day.markDate(for: prayer, at: now)
        store.setPrayed(marking, prayer, on: date)
        readMarks(day)
        let isOnTile = store.dayKey(for: date) == store.dayKey(for: day.trackedDate(at: now))
        let spoken = prayer.displayName + (marking ? " marked as prayed" : " not marked")
        UIAccessibility.post(notification: .announcement, argument: spoken)
        guard marking else {
            unmarkCount += 1
            withAnimation(motionEnabled ? .easeOut(duration: 0.25) : nil) {
                tile = tileMarks
            }
            return
        }
        markCount += 1
        let isLast = tileMarks.count == Prayer.allCases.count
        let color = Color(hex: WorldSky.of(prayer).tile)
        var wait: Double = 0
        if let star = spots.stars[prayer] {
            sparks.burst(at: star, colors: [color, .white], count: 16)
            if isOnTile, let goal = spots.tile {
                wait = sparks.fly(from: star, to: goal, color: color)
            }
        }
        // Marked for the day that has begun, while the tile still shows last evening's.
        guard isOnTile else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            await arrive(prayer, color: color, isLast: isLast)
        }
    }

    /// The stars have reached the tile: its fifth fills, and after the fifth prayer the tile is shown.
    private func arrive(_ prayer: Prayer, color: Color, isLast: Bool) async {
        // Taken back, or the day changed, while they flew.
        guard tileMarks.contains(prayer) else { return }
        withAnimation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.7) : nil) {
            _ = tile.insert(prayer)
        }
        // Another tab may be in front by now, and never a spark over Quran text.
        guard camera.page == .today else { return }
        if motionEnabled {
            arrivals += 1
            if let goal = spots.tile {
                sparks.burst(at: goal, colors: [color, .white], count: 12, speed: 110, radius: 4)
            }
        }
        guard isLast else { return }
        try? await Task.sleep(for: .seconds(motionEnabled ? 0.5 : 0))
        guard tileMarks.count == Prayer.allCases.count, camera.page == .today else { return }
        withAnimation(motionEnabled ? .easeOut(duration: 0.35) : nil) {
            celebrates = true
        }
    }

    // MARK: - Header and ground

    private func header(timeZone: TimeZone, marked: Date? = nil, notices: [String], ink: Color) -> some View {
        let date = TodayWords.date(now, adjustment: settings.hijriAdjustment, timeZone: timeZone)
        var plainStyle = Date.FormatStyle.dateTime.month(.wide).day()
        plainStyle.calendar = Calendar(identifier: .gregorian)
        plainStyle.timeZone = timeZone
        return TodayHeader(
            greeting: GreetingText.make(firstName: firstName, now: now, timeZone: timeZone),
            date: date,
            spokenDate: "\(date), \(now.formatted(plainStyle))",
            place: needsPlace ? placeText : nil,
            placeHint: placeHint,
            notices: notices,
            ink: ink,
            tile: tile,
            tileIsLastNight: marked.map { store.dayKey(for: $0) != store.dayKey(for: now) } ?? false,
            arrivals: arrivals,
            spots: spots,
            openDay: { showsDay = true },
            openSettings: { showsSettings = true },
            openPlace: openPlace,
            openYou: { navigator.show(AppRoute(tab: .you)) }
        )
        .onGeometryChange(for: Double.self) { proxy in
            Double(proxy.size.height)
        } action: { height in
            headerHeight = height.rounded(.up)
        }
    }

    /// The place stands on the sky while the times are not for a real place yet; otherwise on the ground.
    private var needsPlace: Bool {
        place?.isFallback ?? true
    }

    private var opensPicker: Bool {
        isDenied || LocationPillText.hasChosenCity
    }

    private var placeHint: String {
        opensPicker ? LocationPillText.changePlaceHint : LocationPillText.useLocationHint
    }

    private func openPlace() {
        if opensPicker {
            showsPicker = true
        } else {
            requestLocation()
        }
    }

    private func ground(timeZone: TimeZone, marked: Date, peek: Double, reveal: (() -> Void)?) -> some View {
        TodayGround(
            now: now,
            marked: marked,
            timeZone: timeZone,
            peek: peek,
            markedToday: tileMarks.count,
            place: needsPlace ? nil : placeText,
            placeHint: placeHint,
            reveal: reveal,
            openPlace: openPlace
        )
    }

    // MARK: - No times

    /// Shown in place of blank times when they cannot be worked out: the engine's reason on the ground,
    /// with the way to the settings where the high latitude choices are, then the rest of the day.
    private func unavailable(_ outcome: PrayerDayOutcome, timeZone: TimeZone, stage: WorldStage) -> some View {
        let reason = outcome.reason ?? PrayerTimesUnavailable.notCalculable
        let top = stage.topInset + headerHeight + 40
        let isLight = camera.sky.ink == 0xFFFFFF
        let isDayGround = stage.isDayGround
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(timeZone: timeZone, notices: placeNote.map { [$0] } ?? [], ink: Color(hex: camera.sky.ink))
                VStack(alignment: .leading, spacing: 16) {
                    TodayNotice(lines: [reason.message])
                        .foregroundStyle(FSColor.text)
                        .accessibilityIdentifier("todayTimesUnavailable")
                    Button("Settings") {
                        showsSettings = true
                    }
                    .buttonStyle(FSAccentButtonStyle())
                    .accessibilityIdentifier("todayTimesUnavailableSettings")
                }
                .padding(.horizontal, TodayLook.margin)
                .padding(.top, 72)
                .padding(.bottom, 20)
                ground(timeZone: timeZone, marked: now, peek: 0, reveal: nil)
            }
        }
        .modifier(TodayPage(spots: spots) { scroll in
            scroll + 33 < top ? isLight : !isDayGround
        })
        .worldPage(.today, value: top, scroll: { spots.scroll }) { stage in
            WorldShot.page(stage, sunY: 0, radius: 0, groundTop: top)
        }
    }
}

/// What both forms of the page need from their scroll view: the background travels with it, the place
/// is kept for coming back, and the clock stays readable over whatever is behind it.
private struct TodayPage: ViewModifier {
    let spots: TodaySpots
    let clockIsLight: (Double) -> Bool

    @Environment(WorldCamera.self) private var camera

    init(spots: TodaySpots, clockIsLight: @escaping (Double) -> Bool) {
        self.spots = spots
        self.clockIsLight = clockIsLight
    }

    func body(content: Content) -> some View {
        content
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .worldScroll(.today)
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                spots.scroll = offset
            }
            .fsLightStatusBar(clockIsLight(camera.page == .today ? camera.scroll : spots.scroll))
    }
}
