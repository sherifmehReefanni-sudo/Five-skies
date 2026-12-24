import SwiftUI
import UIKit

/// Ramadan: today's Suhoor and Iftar times with a countdown, the Hijri day, a fasting log
/// and a Taraweeh mark for tonight. The Hijri date follows the user's Hijri adjustment,
/// like the day cards on Today.
struct RamadanView: View {
    // The Today tab's LocationProvider is not shared, so this screen owns its own instance,
    // started the same way as the Qibla tab's.
    @StateObject private var location: LocationProvider

    @Environment(\.appClock) private var clock
    @EnvironmentObject private var settings: AppSettings

    private let launch: LaunchOptions
    private let service: PrayerTimesService
    private let store: FastingLogStore

    init() {
        self.init(store: FastingLogStore())
    }

    init(store: FastingLogStore) {
        launch = LaunchOptions()
        service = PrayerTimesService()
        self.store = store
        _location = StateObject(wrappedValue: LocationProvider())
    }

    var body: some View {
        let configured = service
            .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
            .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
            .applying(hijriAdjustment: settings.hijriAdjustment)
        return TimelineView(.periodic(from: clock.now(), by: 30)) { _ in
            RamadanScreen(
                now: clock.now(),
                place: place,
                service: configured,
                store: store,
                hijriAdjustment: settings.hijriAdjustment,
                methodLine: "\(settings.calculationMethod.displayName). Asr: \(settings.asrRule.displayName).",
                pillOpensSettings: launch.requestsLocation && location.isDenied,
                requestLocation: requestLocation
            )
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if launch.requestsLocation {
                location.start()
            }
        }
    }

    /// Same rules as the Qibla tab: the fixed phase mode always uses the Makkah fallback,
    /// and with no location the labelled fallback is used, in Makkah's own time zone.
    private var place: Place {
        if launch.fixedPhase != nil {
            return Place.makkahFallback
        }
        if let known = location.knownPlace {
            return known
        }
        return Place.makkahFallback
    }

    private func requestLocation() {
        guard launch.requestsLocation else { return }
        location.requestAgain()
    }
}

/// The page behind the Ramadan screen: the night tones in Mihrab, the light ground in Iznik.
enum RamadanPalette {
    static let sky = LinearGradient(
        stops: [
            Gradient.Stop(color: MoreTone.color(dark: 0x071433, light: FSSkin.iznik.palette.ground), location: 0),
            Gradient.Stop(color: MoreTone.color(dark: 0x2B2A7A, light: FSSkin.iznik.palette.panel), location: 0.35),
            Gradient.Stop(color: MoreTone.color(dark: 0x7A4E8F, light: FSSkin.iznik.palette.emphasisFill), location: 0.72),
            Gradient.Stop(color: MoreTone.color(dark: 0x2A1638, light: FSSkin.iznik.palette.ground), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

private struct RamadanScreen: View {
    let now: Date
    let place: Place
    let service: PrayerTimesService
    let store: FastingLogStore
    /// The user's Hijri adjustment in days, already inside its allowed range.
    let hijriAdjustment: Int
    /// The calculation method and Asr rule, named under the times.
    let methodLine: String
    let pillOpensSettings: Bool
    let requestLocation: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var fastedDays: Set<Int> = []
    @State private var voluntaryCount = 0
    @State private var loggedToday = false
    @State private var taraweeh = false
    @State private var revealed = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    private var ramadan: RamadanCalendar {
        RamadanCalendar(timeZone: place.timeZone)
    }

    /// `now` moved by the user's Hijri adjustment. Used only to read the Hijri date,
    /// never for prayer times.
    private var hijriNow: Date {
        guard hijriAdjustment != 0 else { return now }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = place.timeZone
        return gregorian.date(byAdding: .day, value: hijriAdjustment, to: now) ?? now
    }

    private var today: HijriDay? {
        ramadan.hijriDay(for: hijriNow)
    }

    var body: some View {
        let calendar = ramadan
        let dayOfRamadan = calendar.dayOfRamadan(on: hijriNow)
        let logYear = calendar.logYear(for: hijriNow)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                statusCard(calendar: calendar, dayOfRamadan: dayOfRamadan)
                    .riseIn(revealed: revealed, delay: 0)
                timesSection
                    .riseIn(revealed: revealed, delay: 0.06)
                if let logYear {
                    fastingLog(year: logYear, today: dayOfRamadan)
                        .riseIn(revealed: revealed, delay: 0.12)
                }
                if dayOfRamadan == nil {
                    voluntaryCard
                        .riseIn(revealed: revealed, delay: 0.16)
                }
                taraweehCard
                    .riseIn(revealed: revealed, delay: 0.2)
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(RamadanPalette.sky.ignoresSafeArea())
        .onAppear {
            revealed = true
            reload()
        }
        .onChange(of: today?.key) { _, _ in
            reload()
        }
        .onBackupRestored {
            reload()
        }
    }

    private var header: some View {
        FSAdaptiveStack(alignment: .center, spacing: 10) {
            MoreScreenTitle(text: "Ramadan", identifier: "ramadanTitle")
            // The pill never wraps, so it stops growing where its longest text still fits the screen.
            locationPill
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    /// The shared location pill is drawn for a sky and would vanish on the light ground,
    /// so this screen draws its own in the skin colours. Same words, action and identifier.
    private var locationPill: some View {
        Button {
            if pillOpensSettings {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } else {
                requestLocation()
            }
        } label: {
            Text(place.isFallback ? LocationPillText.fallback : LocationPillText.current)
                .font(.footnote.weight(.bold))
                .foregroundStyle(MorePalette.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(FSColor.panel))
                .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(pillOpensSettings ? "Opens iPhone Settings to allow location" : "Uses your location"))
        .accessibilityIdentifier("ramadanLocationPill")
    }

    // MARK: - Status

    private func statusCard(calendar: RamadanCalendar, dayOfRamadan: Int?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MoreCaption(text: calendar.hijriDateText(for: hijriNow))
                .accessibilityIdentifier("ramadanHijriDate")
            Group {
                if let dayOfRamadan {
                    Text("Day \(dayOfRamadan) of Ramadan")
                } else if let upcoming = calendar.nextRamadan(after: hijriNow) {
                    Text(verbatim: Self.beginsText(daysAway: upcoming.daysAway))
                } else {
                    Text("Ramadan")
                }
            }
            .fsDisplayFont(size: 30, relativeTo: .title)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("ramadanDayStatus")
            if let dayOfRamadan {
                monthProgress(day: dayOfRamadan)
                    .padding(.vertical, 4)
            }
            Text("Based on the Umm al-Qura calendar. The start can differ by a day with local moon sighting.")
                .font(.caption.weight(.medium))
                .foregroundStyle(MorePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.light, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityElement(children: .combine)
    }

    /// A thin bar for how far through the month today is. The count is in the title above it.
    private func monthProgress(day: Int) -> some View {
        let fraction = RamadanProgress.fraction(day: day)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(FSColor.emphasisFill)
                Capsule()
                    .fill(MorePalette.goldGradient)
                    .frame(width: max(proxy.size.width * CGFloat(fraction), 8))
                    .animation(motionEnabled ? .easeOut(duration: 0.4) : nil, value: fraction)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    static func beginsText(daysAway: Int) -> String {
        daysAway == 1 ? "Ramadan begins in about 1 day" : "Ramadan begins in about \(daysAway) days"
    }

    // MARK: - Times

    @ViewBuilder
    private var timesSection: some View {
        let outcome = service.prayerDayOutcome(for: place, on: now)
        if let day = outcome.day {
            let target = RamadanTimes.next(after: now, in: day)
            let style = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: place.timeZone)
            VStack(spacing: 10) {
                FSAdaptiveStack(spacing: 10) {
                    timeTile(
                        title: RamadanMoment.suhoorEnds.title,
                        time: day.fajr.formatted(style),
                        source: Prayer.fajr.displayName,
                        highlighted: target.moment == .suhoorEnds,
                        identifier: "suhoorTime"
                    )
                    timeTile(
                        title: RamadanMoment.iftar.title,
                        time: day.maghrib.formatted(style),
                        source: Prayer.maghrib.displayName,
                        highlighted: target.moment == .iftar,
                        identifier: "iftarTime"
                    )
                }
                Text("\(target.moment.title) in \(RamadanTimes.countdown(from: now, to: target.time))")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(FSColor.panel))
                    .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                    .accessibilityIdentifier("ramadanCountdown")
                VStack(spacing: 2) {
                    Text(verbatim: "Fajr to Maghrib today: \(RamadanProgress.lengthText(from: day.fajr, to: day.maghrib))")
                        .monospacedDigit()
                        .accessibilityIdentifier("ramadanFastLength")
                    Text(verbatim: methodLine)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(MorePalette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
        } else {
            Text(verbatim: (outcome.reason ?? PrayerTimesUnavailable.notCalculable).message)
                .fixedSize(horizontal: false, vertical: true)
                .font(.headline)
                .padding(16)
                .frame(maxWidth: .infinity)
                .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
        }
    }

    private func timeTile(title: String, time: String, source: String, highlighted: Bool, identifier: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.footnote.weight(.heavy))
            Text(time)
                .font(.title2.weight(.black))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(source)
                .font(.caption.weight(.semibold))
                .opacity(0.75)
        }
        .foregroundStyle(highlighted ? MorePalette.ink : MorePalette.primaryText)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(tileBackground(highlighted: highlighted))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func tileBackground(highlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
        if highlighted {
            shape.fill(MorePalette.goldGradient)
                .overlay(shape.strokeBorder(MorePalette.goldLight, lineWidth: 1))
        } else {
            shape.fill(FSColor.panel)
                .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        }
    }

    // MARK: - Fasting log

    private func fastingLog(year: Int, today dayOfRamadan: Int?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FSAdaptiveStack(alignment: .firstTextBaseline, stackedSpacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fasting log")
                        .font(.headline.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text("Ramadan \(String(year)) AH")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                }
                Spacer(minLength: 0)
                Text("\(fastedDays.count) of \(RamadanCalendar.logDayCount) marked")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(MorePalette.mint)
                    .accessibilityIdentifier("fastCount")
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(1...RamadanCalendar.logDayCount, id: \.self) { day in
                    dayCircle(day: day, year: year, isToday: day == dayOfRamadan)
                }
            }
        }
        .padding(16)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
    }

    private func dayCircle(day: Int, year: Int, isToday: Bool) -> some View {
        let fasted = fastedDays.contains(day)
        return Button {
            store.setFasted(!fasted, day: day, year: year)
            reload()
        } label: {
            ZStack {
                Circle()
                    .fill(fasted ? MorePalette.mint : Color.clear)
                Circle()
                    .strokeBorder(
                        isToday ? (fasted ? FSColor.onDone : MorePalette.gold) : (fasted ? MorePalette.mint : FSColor.secondary.opacity(0.6)),
                        lineWidth: isToday ? 2.5 : 1.5
                    )
                Text("\(day)")
                    .font(.caption.weight(.heavy))
                    .lineLimit(1)
                    // The circle is a fixed size; VoiceOver speaks the day.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(fasted ? MorePalette.ink : MorePalette.primaryText)
            }
            .frame(width: 40, height: 40)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .sensoryFeedback(.selection, trigger: fasted)
        .accessibilityLabel(Text("Day \(day)"))
        .accessibilityValue(Text(fasted ? "Fasted" : "Not marked"))
        .accessibilityAddTraits(fasted ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("fastDay-\(day)")
    }

    // MARK: - Voluntary fasts

    private var voluntaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            FSAdaptiveStack(alignment: .firstTextBaseline, stackedSpacing: 2) {
                Text("Voluntary fasts")
                    .font(.headline.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(verbatim: voluntaryCount == 1 ? "1 logged" : "\(voluntaryCount) logged")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(MorePalette.mint)
                    .accessibilityIdentifier("voluntaryCount")
            }
            Button {
                guard let today else { return }
                store.setVoluntaryFast(!loggedToday, on: today)
                reload()
            } label: {
                Label(
                    loggedToday ? "Logged today. Tap to undo" : "Log a fast today",
                    systemImage: loggedToday ? "checkmark.circle.fill" : "plus.circle"
                )
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(loggedToday ? MorePalette.primaryText : MorePalette.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(voluntaryButtonBackground)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("logVoluntaryFast")
        }
        .padding(16)
        .moreGlass(.dark, cornerRadius: MoreMetrics.panelRadius)
    }

    @ViewBuilder
    private var voluntaryButtonBackground: some View {
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
        if loggedToday {
            shape.fill(FSColor.emphasisFill)
                .overlay(shape.strokeBorder(MorePalette.mint, lineWidth: 1))
        } else {
            shape.fill(MorePalette.goldGradient)
        }
    }

    // MARK: - Taraweeh

    private var taraweehCard: some View {
        Toggle(isOn: Binding(
            get: { taraweeh },
            set: { value in
                guard let today else { return }
                store.setTaraweeh(value, on: today)
                reload()
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Taraweeh tonight")
                    .font(.headline.weight(.heavy))
                Text(taraweeh ? "Marked for tonight" : "Not marked")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
            }
        }
        .tint(MorePalette.mint)
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .moreGlass(.light, cornerRadius: MoreMetrics.panelRadius)
        .accessibilityIdentifier("taraweehToggle")
    }

    // MARK: - Loading

    private func reload() {
        let calendar = ramadan
        if let year = calendar.logYear(for: hijriNow) {
            fastedDays = store.fastedDays(inRamadanOf: year)
        } else {
            fastedDays = []
        }
        voluntaryCount = store.voluntaryFastCount
        if let today = calendar.hijriDay(for: hijriNow) {
            loggedToday = store.isVoluntaryFastLogged(on: today)
            taraweeh = store.prayedTaraweeh(on: today)
        } else {
            loggedToday = false
            taraweeh = false
        }
    }
}

/// Small pure helpers for the Ramadan dashboard.
enum RamadanProgress {
    /// How far through the month `day` is, from 0 to 1, over the 30 days the log shows.
    static func fraction(day: Int) -> Double {
        let total = RamadanCalendar.logDayCount
        guard total > 0 else { return 0 }
        return min(max(Double(day) / Double(total), 0), 1)
    }

    /// The time between two moments as "13h 5m", rounded to the nearest minute. Never negative.
    static func lengthText(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int((end.timeIntervalSince(start) / 60).rounded()))
        let hours = minutes / 60
        let remainder = minutes % 60
        return hours > 0 ? "\(hours)h \(remainder)m" : "\(remainder)m"
    }
}
