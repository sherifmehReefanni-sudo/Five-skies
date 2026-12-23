import SwiftUI

/// The Today tab: the living sky with the next prayer and a live countdown, then the five
/// prayers as one list. Drawn in the current skin (Mihrab or Iznik).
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
                pillText: pillText,
                zoneNote: location.cityZoneNote,
                pillOpensSettings: requestsLocation && location.isDenied,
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

    private var pillText: String {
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
    let pillText: String
    /// Set while a chosen city's times are on the phone's clock; names the zone in use.
    let zoneNote: String?
    let pillOpensSettings: Bool
    let requestLocation: () -> Void

    @State private var prayed: Set<Prayer> = []
    @State private var showsSettings = false
    @State private var showsDay = false
    /// Turns true on first appearance to play the entrance. With motion off everything is in place anyway.
    @State private var revealed = false
    /// Where the clear band for the top of the Iznik day arc sits in the hero. 0 until measured.
    @State private var arcBandY: CGFloat = 0
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: NotificationScheduler
    @EnvironmentObject private var signatureStar: SignatureStarController
    /// Holds whether the Qibla screen is open over Today, so old Qibla links can open it too.
    @EnvironmentObject private var navigator: QuranNavigator
    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    private let store = PrayedStore()

    private var isLocating: Bool {
        place == nil
    }

    var body: some View {
        let shown = place ?? Place.makkahFallback
        let outcome = service.prayerDayOutcome(for: shown, on: now)
        if let day = outcome.day {
            content(for: day, timeZone: shown.timeZone, notices: Self.notices(for: outcome, zoneNote: zoneNote))
        } else {
            unavailable(outcome)
        }
    }

    /// The lines shown in a card above the prayer list, in the engine's own words: why the sun
    /// gives no times here and that the times are from the substitute latitude, then the time
    /// zone note for a chosen city. Empty on a normal day.
    static func notices(for outcome: PrayerDayOutcome, zoneNote: String?) -> [String] {
        var lines: [String] = []
        if let substitute = outcome.substituteNote {
            if let reason = outcome.reason {
                lines.append(reason.message)
            }
            lines.append(substitute)
        }
        if let zoneNote {
            lines.append(zoneNote)
        }
        return lines
    }

    /// Shown in place of blank times when they cannot be worked out: the engine's reason in a
    /// calm card, with the way to the settings where the high latitude choices are.
    private func unavailable(_ outcome: PrayerDayOutcome) -> some View {
        let reason = outcome.reason ?? PrayerTimesUnavailable.notCalculable
        return ZStack {
            FSColor.ground.ignoresSafeArea()
            VStack(spacing: 14) {
                TodayNoticeCard(lines: [reason.message], identifier: "todayTimesUnavailable")
                Button {
                    showsSettings = true
                } label: {
                    Text("Settings")
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                }
                .buttonStyle(FSAccentButtonStyle())
                .accessibilityIdentifier("todayTimesUnavailableSettings")
            }
            .padding(.horizontal, 16)
        }
        .sheet(isPresented: $showsSettings) {
            SettingsHomeView(place: place, isSheet: true)
                .environmentObject(settings)
                .environmentObject(scheduler)
        }
    }

    private func content(for day: PrayerDay, timeZone: TimeZone, notices: [String]) -> some View {
        let next = day.nextPrayer(after: now)
        let format = TileTimeFormat(timeZone: timeZone)
        let phase = day.skyPhase(at: now)
        return GeometryReader { proxy in
            ZStack {
                skin.ground.ignoresSafeArea()
                if skin == .mihrab {
                    FSStarPattern(color: skin.accent.opacity(0.07))
                        .ignoresSafeArea()
                } else {
                    // Very faint, and off with Reduce Transparency or Increase Contrast.
                    FSTexture()
                        .ignoresSafeArea()
                }
                ScrollView {
                    VStack(spacing: 0) {
                        hero(day: day, next: next, phase: phase, timeZone: timeZone, topInset: proxy.safeAreaInsets.top, screenWidth: proxy.size.width)
                            .ambientMotionWhileOnScreen(inScrollView: true)
                        // On the ground below the hero, so nothing sits on the skyline.
                        TodayDayCards(now: now, timeZone: timeZone)
                            .fsRise(revealed: revealed, delay: 0.16)
                        if !isLocating, !notices.isEmpty {
                            // Says plainly when the times below are not this place's own.
                            TodayNoticeCard(lines: notices, identifier: "todayTimesNotice")
                                .padding(.horizontal, 16)
                                .padding(.top, 14)
                                .fsRise(revealed: revealed, delay: 0.18)
                        }
                        prayerList(for: day, next: next.prayer, format: format, timeZone: timeZone)
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 12)
                            .fsRise(revealed: revealed, delay: 0.2)
                        DailyPortionCard(now: now)
                            .fsRise(revealed: revealed, delay: 0.24)
                        ContinueCard(now: now)
                            .fsRise(revealed: revealed, delay: 0.28)
                    }
                    .padding(.bottom, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
                // In Iznik the sky panel runs up behind the status bar.
                .ignoresSafeArea(edges: skin == .iznik ? Edge.Set.top : Edge.Set())
            }
        }
        // The sky rests while another screen covers it. The covers below are outside of this.
        .ambientMotionPaused(showsSettings || showsDay || navigator.showsQibla)
        .onAppear {
            revealed = true
        }
        .onChange(of: phaseSample(phase), initial: true) { _, sample in
            if let sample = sample {
                signatureStar.observe(sample)
            }
        }
        .task(id: store.dayKey(for: now)) {
            prayed = store.prayers(on: now)
        }
        .onBackupRestored {
            prayed = store.prayers(on: now)
        }
        .task(id: scheduleKey(for: day)) {
            // Nothing is scheduled for the fallback's times while the real location may still arrive.
            guard let place = place else { return }
            scheduler.reschedule(
                service: service,
                place: place,
                preferences: settings.alertPreferences,
                now: now,
                isPrivate: settings.privateReminders
            )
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
        .fullScreenCover(isPresented: $navigator.showsQibla) {
            QiblaTabView(onDone: { navigator.showsQibla = false })
        }
    }

    /// The sky phase with what it was worked out for, or nil while locating.
    private func phaseSample(_ phase: Prayer) -> SkyPhaseSample? {
        guard let place = place else { return nil }
        let location = place.isFallback
            ? "fallback"
            : String(format: "%.2f,%.2f", place.coordinate.latitude, place.coordinate.longitude)
        let context = [location, String(describing: settings.calculationMethod), String(describing: settings.asrRule)]
            .joined(separator: "|")
        return SkyPhaseSample(phase: phase, context: context)
    }

    /// Changes when a new day's times are computed (new day, location, method or Asr rule)
    /// and when locating ends.
    private func scheduleKey(for day: PrayerDay) -> String {
        let times = [day.fajr, day.asr, day.isha].map { String(Int($0.timeIntervalSince1970)) }
        let state: String
        if let place = place {
            state = place.isFallback ? "fallback" : "device"
        } else {
            state = "locating"
        }
        return ([store.dayKey(for: now), state] + times).joined(separator: "|")
    }

    // MARK: - Hero: the living sky with the next prayer

    /// The sky block at the top. Same parts in both skins, framed differently:
    /// Mihrab puts the sky inside a pointed arch with a thin gold frame and corner rosettes;
    /// Iznik runs the sky edge to edge and ends it in a tile strip and a row of arches.
    @ViewBuilder
    private func hero(day: PrayerDay, next: UpcomingPrayer, phase: Prayer, timeZone: TimeZone, topInset: CGFloat, screenWidth: CGFloat) -> some View {
        let nextPrayer = NextPrayerView(
            next: next,
            now: now,
            currentName: day.currentPeriodName(at: now),
            timeZone: timeZone,
            isLocating: isLocating,
            revealed: revealed
        )
        switch skin {
        case .mihrab:
            VStack(spacing: 0) {
                header(timeZone: timeZone)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                GreetingLine(now: now, timeZone: timeZone)
                    .padding(.top, 6)
                VStack(spacing: 0) {
                    nextPrayer
                    qiblaButton
                        .padding(.top, 8)
                        .riseIn(revealed: revealed, delay: 0.26)
                    TrackerChipsView(now: now)
                        .padding(.top, 8)
                        .riseIn(revealed: revealed, delay: 0.28)
                }
                .foregroundStyle(FSColor.onSky)
                .padding(.horizontal, 22)
                .padding(.top, 66)
                // The skyline keeps to this strip, under the words.
                .padding(.bottom, TodayHeroLayout.skylineFoot(for: .mihrab))
                .frame(maxWidth: .infinity)
                .background {
                    heroSky(
                        phase: phase,
                        showsCelestial: TodayHeroLayout.showsArchCelestial(at: typeSize, screenWidth: screenWidth),
                        celestialCenter: TodayHeroLayout.archCelestialCenter
                    )
                    .clipShape(FSPointedArch())
                }
                .overlay {
                    ZStack {
                        FSPointedArch()
                            .stroke(skin.accent, lineWidth: 1.2)
                        FSPointedArch()
                            .stroke(skin.accent.opacity(0.4), lineWidth: 1)
                            .padding(.horizontal, 9)
                            .padding(.top, 12)
                        if !isLocating {
                            // How far the time to the next prayer has run, along the inside of the arch.
                            TodayArchArc(
                                progress: TodayArcMath.periodProgress(now: now, day: day),
                                revealed: revealed
                            )
                            .padding(.horizontal, 21)
                            .padding(.top, 25)
                        }
                        TodayArchCrescent()
                            .frame(maxHeight: .infinity, alignment: .top)
                            .padding(.top, 40)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .padding(7)
                .overlay {
                    FSDoubleFrame(gap: 4)
                        .stroke(skin.accent.opacity(0.8), lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .overlay(alignment: .topLeading) {
                    TodayCornerRosette(clockwise: true)
                        .padding(7)
                }
                .overlay(alignment: .topTrailing) {
                    TodayCornerRosette(clockwise: false)
                        .padding(7)
                }
                .padding(.horizontal, 28)
                .padding(.top, 12)
            }
        case .iznik:
            VStack(spacing: 0) {
                header(timeZone: timeZone)
                    .padding(.horizontal, 20)
                    .padding(.top, topInset + 8)
                GreetingLine(now: now, timeZone: timeZone)
                    .padding(.top, 6)
                // A clear band where the day arc peaks, so the sun never sits behind the words.
                Color.clear
                    .frame(height: Self.arcBandHeight)
                    .background(
                        GeometryReader { band in
                            let middle = band.frame(in: CoordinateSpace.named(Self.heroSpace)).midY
                            Color.clear
                                .onAppear {
                                    arcBandY = middle
                                }
                                .onChange(of: middle) { _, value in
                                    arcBandY = value
                                }
                        }
                    )
                    .accessibilityHidden(true)
                nextPrayer
                    .padding(.top, 4)
                    .padding(.horizontal, 16)
                qiblaButton
                    .padding(.top, 8)
                    .riseIn(revealed: revealed, delay: 0.26)
                TrackerChipsView(now: now)
                    .padding(.top, 8)
                    .riseIn(revealed: revealed, delay: 0.28)
            }
            .foregroundStyle(FSColor.onSky)
            // Room for the skyline, and for the tile strip and the arch row drawn over its foot.
            .padding(.bottom, TodayHeroLayout.skylineFoot(for: .iznik))
            .frame(maxWidth: .infinity)
            .coordinateSpace(name: Self.heroSpace)
            .background {
                ZStack {
                    // The sun and moon ride the day arc in this skin, so the sky leaves them out.
                    heroSky(phase: phase, showsCelestial: false)
                    TodayClouds(phase: phase)
                    if !isLocating, TodayHeroLayout.showsDayArc(at: typeSize) {
                        TodayDayArc(
                            day: day,
                            now: now,
                            next: next.prayer,
                            phase: phase,
                            topClear: arcBandY > 0 ? arcBandY : topInset + 70,
                            skylineFoot: TodayHeroLayout.skylineFoot(for: .iznik),
                            revealed: revealed
                        )
                    }
                }
                .clipped()
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    FSTileStrip(height: TodayHeroLayout.tileStripHeight)
                    ZStack {
                        FSArchRow(closed: true)
                            .fill(skin.ground)
                        FSArchRow(closed: false)
                            .stroke(skin.accent, lineWidth: 1.2)
                    }
                    .frame(height: TodayHeroLayout.archRowHeight)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private static let arcBandHeight: CGFloat = 34
    private static let heroSpace = "todayHero"

    /// The living sky for the hero, with the scrims that keep white text readable on the bright
    /// day skies, and the signature star. It keeps to the frame it is given.
    private func heroSky(phase: Prayer, showsCelestial: Bool, celestialCenter: UnitPoint? = nil) -> some View {
        ZStack {
            SkyView(
                phase: phase,
                showsCelestial: showsCelestial,
                fillsScreen: false,
                skylineFoot: TodayHeroLayout.skylineFoot(for: skin),
                celestialCenter: celestialCenter
            )
            SkyLegibilityScrim(phase: phase)
            // The hero is shorter than the full screen sky the scrim was tuned for, so the words
            // reach lower into it. A light even tint keeps them at full contrast.
            LinearGradient(
                colors: [Color(hex: 0x0F1B3D, opacity: 0.24), Color(hex: 0x0F1B3D, opacity: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Keeps the name and time readable on the warm bands of the afternoon and sunset skies.
            TodayHeroShade()
            // In the sky, behind the words.
            SignatureStarOverlay()
        }
    }

    /// Opens the Qibla screen over Today. Sits on the sky under the countdown, so it stays light.
    private var qiblaButton: some View {
        Button {
            navigator.openQibla()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "safari")
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
                Text("Qibla")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(FSColor.onSky)
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .background(Capsule().fill(Color(hex: 0x0A0F24, opacity: 0.6)))
            .overlay(Capsule().strokeBorder(FSColor.onSky.opacity(0.35), lineWidth: 1))
            // The capsule is 36 points tall; the padding makes the tap target 44.
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
        .accessibilityLabel(Text("Qibla"))
        .accessibilityHint(Text("Shows the direction of prayer"))
        .accessibilityIdentifier("todayQiblaButton")
    }

    private func header(timeZone: TimeZone) -> some View {
        var dateStyle = Self.dateStyle
        dateStyle.timeZone = timeZone
        // The header sits on the night ground in Mihrab and on the sky in Iznik: light text in both.
        let ink: Color = skin == .mihrab ? skin.text : FSColor.onSky
        let day = dateButton(text: now.formatted(dateStyle), ink: ink)
        let pill = LocationPill(
            text: pillText,
            opensSettings: pillOpensSettings,
            identifier: "locationPill",
            request: requestLocation
        )
        // The pill never wraps, so it stops growing where its longest text still fits the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 10) {
                        day
                        Spacer(minLength: 4)
                        settingsButton(ink: ink)
                    }
                    pill
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    day
                        .layoutPriority(0)
                    Spacer(minLength: 4)
                    pill
                    settingsButton(ink: ink)
                }
            }
        }
    }

    private func dateButton(text: String, ink: Color) -> some View {
        Button {
            showsDay = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(text)
                    .font(.headline.weight(.semibold))
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.heavy))
                    .opacity(0.7)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
        .accessibilityHint(Text("Shows the full day"))
        .accessibilityIdentifier("openDayView")
    }

    private func settingsButton(ink: Color) -> some View {
        Button {
            showsSettings = true
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(FSColor.onSky.opacity(0.16)))
                .overlay(Circle().strokeBorder(FSColor.onSky.opacity(0.3), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .sensoryFeedback(trigger: showsSettings) { _, opened in
            opened ? .impact(weight: .light) : nil
        }
        .accessibilityLabel("Settings")
    }

    // MARK: - The five prayers, one list

    private func prayerList(for day: PrayerDay, next: Prayer, format: TileTimeFormat, timeZone: TimeZone) -> some View {
        let spoken = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)
        let prayers = Array(Prayer.allCases.enumerated())
        let share = CGFloat(prayed.count) / CGFloat(max(1, Prayer.allCases.count))
        return VStack(spacing: 0) {
            // How much of today is marked, as a thin line along the top of the card.
            Rectangle()
                .fill(skin.emphasisFill)
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(skin.accentBright)
                        .scaleEffect(x: share, y: 1, anchor: .leading)
                        .animation(motionEnabled ? .easeOut(duration: 0.5) : nil, value: share)
                }
                .accessibilityHidden(true)
            ForEach(prayers, id: \.element) { index, prayer in
                let time = day.time(of: prayer)
                PrayerRow(
                    prayer: prayer,
                    timeText: isLocating ? "--:--" : format.time(time),
                    periodText: isLocating ? nil : format.period(time),
                    spokenTime: isLocating ? "Not known yet" : time.formatted(spoken),
                    isNext: !isLocating && prayer == next,
                    isPrayed: prayed.contains(prayer),
                    toggle: { toggle(prayer) }
                )
                if index < prayers.count - 1 {
                    FSHairline()
                }
            }
        }
        .fsCard(padding: 0, cornerRadius: FSRadius.medium)
    }

    private func toggle(_ prayer: Prayer) {
        let marking = !prayed.contains(prayer)
        store.setPrayed(marking, prayer, on: now)
        prayed = store.prayers(on: now)
        if marking {
            signatureStar.prayerMarked()
        }
    }

    private static let dateStyle: Date.FormatStyle = {
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }()
}

/// A calm card for a plain notice about the times: no times today, substitute times, or the
/// time zone in use. The words come from the prayer engine and the place store.
private struct TodayNoticeCard: View {
    let lines: [String]
    let identifier: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(verbatim: line)
                        .font(index == 0 ? Font.subheadline.weight(.semibold) : Font.subheadline)
                        .foregroundStyle(index == 0 ? FSColor.text : FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .fsCard(cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

private struct NextPrayerView: View {
    @EnvironmentObject private var settings: AppSettings
    let next: UpcomingPrayer
    let now: Date
    /// The current period, such as "Fajr" or "Morning", for the "Now:" line.
    let currentName: String
    let timeZone: TimeZone
    let isLocating: Bool
    /// Drives the staggered entrance of the headline block.
    let revealed: Bool

    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.fsSkin) private var skin

    /// The display size of the prayer name before Dynamic Type scaling. Cormorant runs small.
    private var nameSize: CGFloat {
        skin == .mihrab ? 80 : 66
    }

    /// Small labels over the sky: pale gold in Mihrab, white in Iznik.
    private var labelColor: Color {
        skin == .mihrab ? skin.accentBright : FSColor.onSky
    }

    /// Entrance delay for the headline element at `step`, about 0.08 seconds apart.
    private func delay(_ step: Int) -> Double {
        0.08 * Double(step)
    }

    var body: some View {
        let name = isLocating ? "--" : next.prayer.displayName
        let countdown = isLocating ? "--" : Self.countdown(from: now, to: next.time)
        return VStack(spacing: 2) {
            Text("Now: \(currentName)")
                .font(.caption.weight(.semibold))
                .fsSkyText(labelColor, shadow: 0.45, radius: 4, y: 1)
                .padding(.bottom, 6)
                .opacity(isLocating ? 0 : 1)
                .accessibilityHidden(isLocating)
                .accessibilityIdentifier("currentPeriod")
                .riseIn(revealed: revealed, delay: delay(0))
            Text("NEXT PRAYER")
                .font(.caption.weight(.heavy))
                .tracking(3)
                .fsSkyText(labelColor, shadow: 0.45, radius: 4, y: 1)
                .accessibilityLabel(Text("Next prayer"))
                .riseIn(revealed: revealed, delay: delay(1))
            Text(name)
                .font(FSFont.display(skin, size: nameSize, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .contentTransition(.opacity)
                .animation(motionEnabled ? .easeInOut(duration: 0.6) : nil, value: name)
                .fsSkyText(shadow: 0.5, radius: 20, y: 10)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("nextPrayerName")
                .explainsTerm(settings.newToIslam && !isLocating ? GlossaryTerm(next.prayer) : nil)
                .riseIn(revealed: revealed, delay: delay(2))
            if settings.newToIslam && !isLocating {
                // Plan N2: the plain label under the name.
                Text(verbatim: next.prayer.plainLabel.prefix(1).uppercased() + next.prayer.plainLabel.dropFirst())
                    .font(.headline.weight(.bold))
                    .fsSkyText(shadow: 0.5, radius: 6, y: 2)
                    .accessibilityIdentifier("nextPrayerPlainLabel")
            }
            Text(isLocating ? "--:--" : next.time.formatted(timeStyle))
                .font(.title2.weight(.bold))
                .fsSkyText(shadow: 0.6, radius: 7, y: 2)
                .riseIn(revealed: revealed, delay: delay(3))
            Text(countdown)
                .font(FSFont.display(skin, size: 20, relativeTo: .subheadline))
                .monospacedDigit()
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(countsDown: true))
                .animation(motionEnabled ? .easeInOut(duration: 0.4) : nil, value: countdown)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .background(Capsule().fill(Color(hex: 0x0A0F24, opacity: 0.6)))
                .overlay(
                    Capsule().strokeBorder(
                        skin == .mihrab ? skin.accent.opacity(0.45) : FSColor.onSky.opacity(0.35),
                        lineWidth: 1
                    )
                )
                .padding(.top, 10)
                .accessibilityLabel(Text(isLocating ? "Not known yet" : TodayCountdown.spoken(from: now, to: next.time)))
                .riseIn(revealed: revealed, delay: delay(4))
        }
        .multilineTextAlignment(.center)
    }

    /// The headline time with AM or PM where the locale uses them, in the place's time zone.
    private var timeStyle: Date.FormatStyle {
        Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)
    }

    /// "in 1h 12m" style countdown, rounded up to the next whole minute.
    static func countdown(from now: Date, to target: Date) -> String {
        let (hours, remainder) = TodayCountdown.parts(from: now, to: target)
        return hours > 0 ? "in \(hours)h \(remainder)m" : "in \(remainder)m"
    }
}

/// The countdown to the next prayer, kept apart so it can be unit tested.
enum TodayCountdown {
    /// Whole hours and minutes left, rounded up to the next minute and never less than one.
    static func parts(from now: Date, to target: Date) -> (hours: Int, minutes: Int) {
        let minutes = max(1, Int((target.timeIntervalSince(now) / 60).rounded(.up)))
        return (minutes / 60, minutes % 60)
    }

    /// "in 1 hour 12 minutes".
    static func spoken(from now: Date, to target: Date) -> String {
        let (hours, minutes) = parts(from: now, to: target)
        var words: [String] = []
        if hours > 0 {
            words.append(hours == 1 ? "1 hour" : "\(hours) hours")
        }
        if minutes > 0 {
            words.append(minutes == 1 ? "1 minute" : "\(minutes) minutes")
        }
        return "in " + words.joined(separator: " ")
    }
}

/// One row of the prayer list: name, a "Next" mark on the coming prayer, the time, and the
/// circle that shows whether it is marked as prayed. The whole row is the button.
private struct PrayerRow: View {
    let prayer: Prayer
    let timeText: String
    /// "AM" or "PM" after the time in 12-hour locales, nil otherwise.
    let periodText: String?
    let spokenTime: String
    let isNext: Bool
    let isPrayed: Bool
    let toggle: () -> Void

    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.fsSkin) private var skin
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ink = isNext ? skin.accent : skin.text
        return Button(action: toggle) {
            HStack(spacing: 10) {
                // The name over the time at the accessibility sizes, so neither is cut off.
                FSAdaptiveStack(spacing: 10, stackedSpacing: 0) {
                    FSAdaptiveStack(spacing: 10, stackedSpacing: 0) {
                        Text(prayer.displayName)
                            .font(.headline.weight(isNext ? .bold : .semibold))
                        if isNext {
                            HStack(spacing: 5) {
                                NextDot(color: skin.accent)
                                Text("Next")
                                    .font(.caption.weight(.bold))
                            }
                            .accessibilityHidden(true)
                        }
                    }
                    Spacer(minLength: typeSize.isAccessibilitySize ? 0 : 8)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(timeText)
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                        if let periodText = periodText {
                            Text(periodText)
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
                if typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                checkCircle
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(ink)
            .padding(.leading, FSCardPadding.regular)
            .padding(.trailing, FSCardPadding.compact)
            .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isNext ? skin.emphasisFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
        .sensoryFeedback(trigger: isPrayed) { _, prayed in
            prayed ? .success : .selection
        }
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityValue(Text(isNext ? "\(spokenTime), next prayer" : spokenTime))
        .accessibilityIdentifier("tile-\(prayer.rawValue)")
    }

    private var accessibilityText: String {
        let verb = isPrayed ? "Unmark" : "Mark"
        return "\(verb) \(prayer.displayName) as prayed"
    }

    private var checkCircle: some View {
        ZStack {
            Circle()
                .fill(isPrayed ? skin.success : Color.clear)
            Circle()
                .strokeBorder(isPrayed ? skin.success : skin.accent, lineWidth: 1.5)
            if isPrayed {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(skin.onSuccess)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .frame(width: 24, height: 24)
        // The row is the tap target; this keeps the circle clear of the card edge.
        .frame(width: 44, height: 44)
        .animation(motionEnabled ? .spring(response: 0.3, dampingFraction: 0.7) : nil, value: isPrayed)
    }
}

/// The small dot beside "Next". When the row appears a soft ring grows out of it and fades,
/// once. With motion off it is a plain dot.
private struct NextDot: View {
    let color: Color

    @Environment(\.motionEnabled) private var motionEnabled
    /// 0 before the pulse, 1 after it. The ring is invisible at both.
    @State private var pulse: Double = 0

    // Written out because the private @State above would make the memberwise init private.
    init(color: Color) {
        self.color = color
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .background(
                Circle()
                    .stroke(color.opacity(0.6), lineWidth: 2)
                    .frame(width: 7, height: 7)
                    .modifier(PulseEffect(progress: pulse, growth: 1.7))
            )
            .frame(width: 14, height: 14)
            .onAppear {
                guard motionEnabled, pulse == 0 else { return }
                // After the list has risen into place.
                withAnimation(.easeOut(duration: 1.6).delay(0.9)) {
                    pulse = 1
                }
            }
    }
}
