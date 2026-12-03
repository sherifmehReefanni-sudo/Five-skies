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
        let configured = service.applying(method: settings.calculationMethod, asrRule: settings.asrRule)
        return TimelineView(.periodic(from: clock.now(), by: 30)) { _ in
            TodayScreen(
                now: clock.now(),
                place: place,
                service: configured,
                pillText: pillText,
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
        if let coordinate = location.coordinate {
            return Place.device(coordinate)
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
    let pillOpensSettings: Bool
    let requestLocation: () -> Void

    @State private var prayed: Set<Prayer> = []
    @State private var showsSettings = false
    @State private var showsDay = false
    /// Turns true on first appearance to play the entrance. With motion off everything is in place anyway.
    @State private var revealed = false
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: NotificationScheduler
    @EnvironmentObject private var signatureStar: SignatureStarController
    /// Holds whether the Qibla screen is open over Today, so old Qibla links can open it too.
    @EnvironmentObject private var navigator: QuranNavigator
    @Environment(\.fsSkin) private var skin
    @Environment(\.motionEnabled) private var motionEnabled
    private let store = PrayedStore()

    private var isLocating: Bool {
        place == nil
    }

    var body: some View {
        let shown = place ?? Place.makkahFallback
        if let day = service.prayerDay(for: shown, on: now) {
            content(for: day, timeZone: shown.timeZone)
        } else {
            ZStack {
                skin.ground.ignoresSafeArea()
                Text("Prayer times are not available for this location.")
                    .font(.headline)
                    .foregroundStyle(skin.text)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
    }

    private func content(for day: PrayerDay, timeZone: TimeZone) -> some View {
        let next = day.nextPrayer(after: now)
        let format = TileTimeFormat(timeZone: timeZone)
        let phase = day.skyPhase(at: now)
        return GeometryReader { proxy in
            ZStack {
                skin.ground.ignoresSafeArea()
                if skin == .mihrab {
                    FSStarPattern(color: skin.accent.opacity(0.07))
                        .ignoresSafeArea()
                }
                ScrollView {
                    VStack(spacing: 0) {
                        hero(day: day, next: next, phase: phase, timeZone: timeZone, topInset: proxy.safeAreaInsets.top)
                        // On the ground below the hero, so nothing sits on the skyline.
                        TodayDayCards(now: now, timeZone: timeZone)
                            .fsRise(revealed: revealed, delay: 0.16)
                        prayerList(for: day, next: next.prayer, format: format, timeZone: timeZone)
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 12)
                            .fsRise(revealed: revealed, delay: 0.2)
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
    private func hero(day: PrayerDay, next: UpcomingPrayer, phase: Prayer, timeZone: TimeZone, topInset: CGFloat) -> some View {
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
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity)
                .background {
                    heroSky(phase: phase, skylineFraction: 0.7)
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
                    cornerRosette
                }
                .overlay(alignment: .topTrailing) {
                    cornerRosette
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
                nextPrayer
                    .padding(.top, 12)
                    .padding(.horizontal, 16)
                qiblaButton
                    .padding(.top, 8)
                    .riseIn(revealed: revealed, delay: 0.26)
                TrackerChipsView(now: now)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                    .riseIn(revealed: revealed, delay: 0.28)
            }
            .foregroundStyle(FSColor.onSky)
            // Room for the tile strip and the arch row drawn over the foot of the sky.
            .padding(.bottom, Self.tileStripHeight + Self.archRowHeight + 6)
            .frame(maxWidth: .infinity)
            .background {
                heroSky(phase: phase, skylineFraction: 0.62)
                    .clipped()
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    FSTileStrip(height: Self.tileStripHeight)
                    ZStack {
                        FSArchRow(closed: true)
                            .fill(skin.ground)
                        FSArchRow(closed: false)
                            .stroke(skin.accent, lineWidth: 1.2)
                    }
                    .frame(height: Self.archRowHeight)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private static let tileStripHeight: CGFloat = 24
    private static let archRowHeight: CGFloat = 34

    /// The living sky for the hero, with the scrims that keep white text readable on the bright
    /// day skies, and the signature star. It keeps to the frame it is given.
    private func heroSky(phase: Prayer, skylineFraction: CGFloat) -> some View {
        ZStack {
            SkyView(phase: phase, fillsScreen: false, skylineFraction: skylineFraction)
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

    private var cornerRosette: some View {
        FSRosette()
            .stroke(skin.accent.opacity(0.7), lineWidth: 1)
            .frame(width: 34, height: 34)
            .padding(9)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func header(timeZone: TimeZone) -> some View {
        var dateStyle = Self.dateStyle
        dateStyle.timeZone = timeZone
        // The header sits on the night ground in Mihrab and on the sky in Iznik: light text in both.
        let ink: Color = skin == .mihrab ? skin.text : FSColor.onSky
        return HStack(alignment: .center, spacing: 10) {
            Button {
                showsDay = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(now.formatted(dateStyle))
                        .font(.headline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.heavy))
                        .opacity(0.7)
                }
                .foregroundStyle(ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
            .accessibilityHint(Text("Shows the full day"))
            .accessibilityIdentifier("openDayView")
            .layoutPriority(0)
            Spacer(minLength: 4)
            LocationPill(
                text: pillText,
                opensSettings: pillOpensSettings,
                identifier: "locationPill",
                request: requestLocation
            )
            Button {
                showsSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(FSColor.onSky.opacity(0.16)))
                    .overlay(Circle().strokeBorder(FSColor.onSky.opacity(0.3), lineWidth: 1))
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
            .sensoryFeedback(trigger: showsSettings) { _, opened in
                opened ? .impact(weight: .light) : nil
            }
            .accessibilityLabel("Settings")
        }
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
                .foregroundStyle(labelColor)
                .shadow(color: Color(hex: 0x071433, opacity: 0.45), radius: 4, y: 1)
                .padding(.bottom, 6)
                .opacity(isLocating ? 0 : 1)
                .accessibilityHidden(isLocating)
                .accessibilityIdentifier("currentPeriod")
                .riseIn(revealed: revealed, delay: delay(0))
            Text("NEXT PRAYER")
                .font(.caption.weight(.heavy))
                .tracking(3)
                .foregroundStyle(labelColor)
                .shadow(color: Color(hex: 0x071433, opacity: 0.45), radius: 4, y: 1)
                .riseIn(revealed: revealed, delay: delay(1))
            Text(name)
                .font(FSFont.display(skin, size: nameSize, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .contentTransition(.opacity)
                .animation(motionEnabled ? .easeInOut(duration: 0.6) : nil, value: name)
                .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 20, y: 10)
                .accessibilityIdentifier("nextPrayerName")
                .explainsTerm(settings.newToIslam && !isLocating ? GlossaryTerm(next.prayer) : nil)
                .riseIn(revealed: revealed, delay: delay(2))
            if settings.newToIslam && !isLocating {
                // Plan N2: the plain label under the name.
                Text(verbatim: next.prayer.plainLabel.prefix(1).uppercased() + next.prayer.plainLabel.dropFirst())
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.onSky.opacity(0.92))
                    .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 6, y: 2)
                    .accessibilityIdentifier("nextPrayerPlainLabel")
            }
            Text(isLocating ? "--:--" : next.time.formatted(timeStyle))
                .font(.title2.weight(.bold))
                .shadow(color: Color(hex: 0x071433, opacity: 0.6), radius: 7, y: 2)
                .riseIn(revealed: revealed, delay: delay(3))
            Text(countdown)
                .font(FSFont.display(skin, size: 20, relativeTo: .subheadline))
                .monospacedDigit()
                .foregroundStyle(labelColor)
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
        let minutes = max(1, Int((target.timeIntervalSince(now) / 60).rounded(.up)))
        let hours = minutes / 60
        let remainder = minutes % 60
        return hours > 0 ? "in \(hours)h \(remainder)m" : "in \(remainder)m"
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

    var body: some View {
        let ink = isNext ? skin.accent : skin.text
        return Button(action: toggle) {
            HStack(spacing: 10) {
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
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(timeText)
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                    if let periodText = periodText {
                        Text(periodText)
                            .font(.caption.weight(.semibold))
                    }
                }
                checkCircle
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(ink)
            .padding(.leading, FSCardPadding.regular)
            .padding(.trailing, FSCardPadding.compact)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isNext ? skin.emphasisFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
        .sensoryFeedback(trigger: isPrayed) { _, prayed in
            prayed ? .success : .selection
        }
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityValue(Text(spokenTime))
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

/// The small dot beside "Next". While ambient motion is on a soft ring grows out of it and
/// fades, once every 2.2 seconds; at rest it is a plain dot.
private struct NextDot: View {
    let color: Color

    @Environment(\.ambientMotionEnabled) private var animates

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !animates)) { context in
            let share = animates
                ? MotionWave.fraction(context.date.timeIntervalSinceReferenceDate / 2.2)
                : 0
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .background(
                    Circle()
                        .stroke(color.opacity(animates ? 0.5 * (1 - share) : 0), lineWidth: 2)
                        .frame(width: 7 + 12 * CGFloat(share), height: 7 + 12 * CGFloat(share))
                )
                .frame(width: 14, height: 14)
        }
    }
}
