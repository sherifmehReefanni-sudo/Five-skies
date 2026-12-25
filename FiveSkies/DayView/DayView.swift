import SwiftUI

/// The whole day at a glance: its sky with the path of the sun, each prayer's window, sunrise, the
/// extra times, and two day settings. Presented as a sheet from Today. Reads AppSettings and the clock
/// from the environment.
struct DayView: View {
    let service: PrayerTimesService
    let place: Place

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.appClock) private var clock
    /// The app's own background, behind the tab underneath. Read for the hour only, never moved from here.
    @Environment(WorldCamera.self) private var world

    static let hijriNote = "Moves the Hijri date by up to two days to match the moon sighting where you live."

    init(service: PrayerTimesService, place: Place) {
        self.service = service
        self.place = place
    }

    var body: some View {
        let configured = service
            .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
            .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
            .applying(hijriAdjustment: settings.hijriAdjustment)
        let now = clock.now()
        DayPage(
            service: configured,
            place: place,
            firstPhase: configured.prayerDay(for: place, on: now)?.skyPhase(at: now) ?? world.phase,
            worldPhase: world.phase
        )
    }
}

private struct DayPage: View {
    /// With the user's settings applied.
    let service: PrayerTimesService
    let place: Place
    /// The hour when there are no times to tell it from.
    let worldPhase: Prayer

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.appClock) private var clock
    @Environment(\.dismiss) private var dismiss
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    /// This sheet covers a tab that still owns the shared background, so it has one of its own.
    @State private var camera: WorldCamera
    /// Days away from today; 0 is today in the place's time zone.
    @State private var dayOffset = 0
    @State private var cityName: String?
    @State private var revealed = false
    @State private var headHeight: Double = 112
    /// The sky is behind the bar until the ground has come up to it.
    @State private var barIsOverSky = true
    /// Reads the notes on this sheet aloud in English with the iPhone voice (FiveSkies/Narration).
    @ObservedObject private var narration = NarrationPlayer.shared

    private static let page = WorldPage.other("day")
    /// The same side margin as Today.
    private static let margin = CGFloat(TodayLook.margin)
    /// From the top of the page up to the middle of the buttons in the bar.
    private static let barDepth: Double = 28

    init(service: PrayerTimesService, place: Place, firstPhase: Prayer, worldPhase: Prayer) {
        self.service = service
        self.place = place
        self.worldPhase = worldPhase
        _camera = State(initialValue: WorldCamera(phase: firstPhase))
    }

    var body: some View {
        WorldTab {
            TimelineView(.periodic(from: clock.now(), by: 60)) { _ in
                NavigationStack {
                    screen(now: clock.now())
                }
            }
        }
        .environment(camera)
        .sensoryFeedback(.selection, trigger: dayOffset)
        .onAppear {
            revealed = true
        }
        .task(id: placeKey) {
            cityName = await PlaceNameProvider.shared.cityName(for: place)
        }
    }

    private var placeKey: String {
        place.isFallback ? "fallback" : PlaceNameProvider.cacheKey(for: place.coordinate)
    }

    private var cityText: String {
        if place.isFallback {
            return PlaceNameProvider.fallbackName
        }
        return cityName ?? "Your location"
    }

    /// What the background is framed from. A change of any of it moves the camera.
    private struct Framing: Equatable {
        let headHeight: Double
        let day: PrayerDay?
        let moment: Date?
    }

    private func screen(now: Date) -> some View {
        let shownDate = place.calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now
        let isToday = dayOffset == 0
        let outcome = service.prayerDayOutcome(for: place, on: shownDate)
        // Today has the sky of this moment. Any other day is shown at its midday.
        let phase: Prayer = isToday ? outcome.day?.skyPhase(at: now) ?? worldPhase : .dhuhr
        let moment: Date? = isToday ? (phase == .isha ? nil : now) : outcome.day?.dhuhr
        let framing = Framing(headHeight: headHeight, day: outcome.day, moment: moment)
        let skyHeight = outcome.day == nil ? DayLayout.emptySkyHeight : DayLayout.skyHeight
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head(date: shownDate)
                    .onGeometryChange(for: Double.self) { proxy in
                        Double(proxy.size.height)
                    } action: { height in
                        headHeight = height
                    }
                if let day = outcome.day {
                    DayPicture(day: day, moment: moment, now: isToday ? now : nil, sky: camera.sky)
                } else {
                    Color.clear
                        .frame(height: CGFloat(DayLayout.emptySkyHeight + DayLayout.footHeight))
                        .accessibilityHidden(true)
                }
                ground(outcome, now: now, isToday: isToday)
                    .padding(.horizontal, Self.margin)
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .worldScroll(Self.page)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            QuranSkyBarRule.isOverSky(
                offset: Double(geometry.contentOffset.y + geometry.contentInsets.top),
                groundTop: headHeight + skyHeight,
                titleDepth: Self.barDepth,
                barIsClear: QuranSkyBarRule.barIsClear
            )
        } action: { _, isOver in
            barIsOverSky = isOver
        }
        .worldPage(Self.page, value: framing) { stage in
            DayLayout.shot(stage, headHeight: framing.headHeight, day: framing.day, moment: framing.moment)
        }
        .modifier(QuranSkyBar(isOverSky: barIsOverSky))
        .navigationTitle(barIsOverSky ? "" : text(of: shownDate, style: Self.barStyle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { bar(date: shownDate) }
        .onChange(of: phase) { _, now in
            camera.phase = now
        }
    }

    // MARK: The bar

    @ToolbarContentBuilder
    private func bar(date: Date) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            barButton(symbol: "xmark", label: "Close", identifier: "dayClose") {
                dismiss()
            }
        }
        .skyBarItem(isOverSky: barIsOverSky)
        ToolbarItem(placement: .principal) {
            // Not the bar's own title: that one is cut on a narrow phone instead of getting smaller.
            Text(text(of: date, style: Self.barStyle))
                .font(.headline)
                .foregroundStyle(FSColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityAddTraits(.isHeader)
                .opacity(barIsOverSky ? 0 : 1)
                .accessibilityHidden(barIsOverSky)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if dayOffset != 0 {
                Button {
                    move(to: 0)
                } label: {
                    Text("Today")
                        .font(.subheadline.weight(.semibold))
                        // The date beside it needs the room; a long press shows it large.
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .accessibilityShowsLargeContentViewer()
                        .padding(.horizontal, barIsOverSky ? 12 : 0)
                        .modifier(SkyBarLabel(isOverSky: barIsOverSky, sky: camera.sky))
                }
                .accessibilityIdentifier("dayToday")
            }
            barButton(symbol: "chevron.left", label: "Previous day", identifier: "dayPrevious") {
                move(to: dayOffset - 1)
            }
            barButton(symbol: "chevron.right", label: "Next day", identifier: "dayNext") {
                move(to: dayOffset + 1)
            }
        }
        .skyBarItem(isOverSky: barIsOverSky)
    }

    private func barButton(
        symbol: String,
        label: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .modifier(SkyBarLabel(isOverSky: barIsOverSky, sky: camera.sky))
        }
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    private func move(to offset: Int) {
        withAnimation(motionEnabled ? .easeInOut(duration: 0.25) : nil) {
            dayOffset = offset
        }
    }

    // MARK: On the sky

    private func head(date: Date) -> some View {
        let hijri = DayHijriDate.text(for: date, adjustment: settings.hijriAdjustment, timeZone: place.timeZone)
        return VStack(alignment: .leading, spacing: 4) {
            Text(text(of: date, style: Self.titleStyle))
                .fsDisplayFont(size: 32, relativeTo: .title)
                .fsOneLine(minimumScale: 0.6)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dayViewTitle")
            Text(hijri)
                .font(.body.weight(.semibold))
                .fsOneLine()
                .contentTransition(.opacity)
                .accessibilityLabel(Text("Hijri date, \(hijri)"))
                .accessibilityIdentifier("dayHijriDate")
            HStack(spacing: 6) {
                Image(systemName: "location")
                    .accessibilityHidden(true)
                Text(cityText)
                    .fsOneLine()
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Place, \(cityText)"))
            .accessibilityIdentifier("dayCity")
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Color(hex: camera.sky.ink))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Self.margin)
        .padding(.top, 8)
    }

    private func text(of date: Date, style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = place.timeZone
        return date.formatted(style)
    }

    // MARK: On the ground

    private func ground(_ outcome: PrayerDayOutcome, now: Date, isToday: Bool) -> some View {
        let schedule = outcome.day.map { DaySchedule.make(day: $0) }
        let format = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: place.timeZone)
        return VStack(alignment: .leading, spacing: 32) {
            if let schedule {
                if let substitute = outcome.substituteNote {
                    substituteNote(reason: outcome.reason, note: substitute)
                }
                prayers(schedule, now: now, isToday: isToday, format: format)
                    .riseIn(revealed: revealed, delay: 0.05)
                extras(schedule, format: format)
                    .riseIn(revealed: revealed, delay: 0.12)
            } else {
                Text(verbatim: (outcome.reason ?? PrayerTimesUnavailable.notCalculable).message)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("dayUnavailable")
            }
            // Reads only the notes shown on this sheet, never the prayer names or times.
            ListenMoreButton(
                title: "Listen to the notes",
                identifier: "listen-day",
                source: ListenMoreText.daySource,
                segments: ListenMoreText.daySegments(hasSchedule: schedule != nil, hijriNote: DayView.hijriNote)
            )
            daySettings
                .riseIn(revealed: revealed, delay: 0.18)
        }
        .foregroundStyle(FSColor.text)
    }

    /// True while the voice is reading the note with this narration id.
    private func isSpoken(_ id: String) -> Bool {
        narration.currentSegmentID(for: ListenMoreText.daySource) == id
    }

    private func prayers(_ schedule: DaySchedule, now: Date, isToday: Bool, format: Date.FormatStyle) -> some View {
        let rows = DayViewContent.prayerRows(for: schedule, ishaEnd: settings.ishaEnd)
        let current = isToday ? DayViewContent.currentRowID(in: rows, at: now) : nil
        return section("Prayer times", rows: rows, format: format, current: current)
    }

    private func extras(_ schedule: DaySchedule, format: Date.FormatStyle) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 6) {
                FSGroupTitle("More times")
                note(DayDefinitions.commonPracticeNote, id: ListenMoreText.dayCommonPracticeID)
                    .accessibilityIdentifier("dayCommonPracticeNote")
                list([DayViewContent.duhaRow(for: schedule)], format: format, current: nil)
            }
            VStack(alignment: .leading, spacing: 10) {
                section("Discouraged for voluntary prayer", rows: DayViewContent.discouragedRows(for: schedule), format: format)
                note(DayDefinitions.discouragedNote, id: ListenMoreText.dayDiscouragedID)
                    .accessibilityIdentifier("dayDiscouragedNote")
            }
            section("Night", rows: DayViewContent.nightRows(for: schedule), format: format)
            section("Fasting", rows: DayViewContent.fastingRows(for: schedule), format: format)
        }
    }

    private func section(_ title: String, rows: [DayTimeRow], format: Date.FormatStyle, current: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FSGroupTitle(title)
            list(rows, format: format, current: current)
        }
    }

    private func list(_ rows: [DayTimeRow], format: Date.FormatStyle, current: String?) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                if row.id != rows.first?.id {
                    FSHairline()
                }
                DayTimeRowView(row: row, format: format, isCurrent: row.id == current)
            }
        }
    }

    private func note(_ words: String, id: String) -> some View {
        Text(verbatim: words)
            .font(.subheadline)
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .narrationHighlight(isSpoken(id))
    }

    /// Says that the times on this sheet are from the substitute latitude, in the engine's words.
    private func substituteNote(reason: PrayerTimesUnavailable?, note: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reason {
                Text(verbatim: reason.message)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: note)
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("daySubstituteNote")
    }

    private var daySettings: some View {
        let adjustment = DayViewContent.hijriAdjustmentText(settings.hijriAdjustment)
        return VStack(alignment: .leading, spacing: 10) {
            FSGroupTitle("Day settings")
            FSAdaptiveStack(spacing: 12, stackedSpacing: 0) {
                Text("Isha ends at")
                    .font(.body)
                Spacer(minLength: 0)
                Picker("Isha ends at", selection: $settings.ishaEnd) {
                    ForEach(IshaEndRule.allCases) { rule in
                        Text(rule.displayName).tag(rule)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(FSColor.accentSmallText)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                .accessibilityIdentifier("dayIshaEndPicker")
            }
            .frame(minHeight: 44)
            note(DayDefinitions.ishaEndNote, id: ListenMoreText.dayIshaEndID)
                .accessibilityIdentifier("dayIshaEndNote")
            FSHairline()
                .padding(.vertical, 4)
            Stepper(value: $settings.hijriAdjustment, in: AppSettings.hijriAdjustmentRange) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hijri date adjustment")
                        .font(.body)
                    Text(adjustment)
                        .font(.subheadline)
                        .foregroundStyle(FSColor.secondary)
                }
            }
            .frame(minHeight: 44)
            .accessibilityValue(Text(adjustment))
            .accessibilityIdentifier("dayHijriStepper")
            note(DayView.hijriNote, id: ListenMoreText.dayHijriID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let titleStyle: Date.FormatStyle = {
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }()

    /// In the bar, once the title has scrolled away.
    private static let barStyle: Date.FormatStyle = {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }()
}

/// One time or window, read by VoiceOver as one sentence. A prayer has the bead of the picture above
/// in front of its name; the current one is ringed and says "Now".
private struct DayTimeRowView: View {
    let row: DayTimeRow
    let format: Date.FormatStyle
    let isCurrent: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    private var prayer: Prayer? { Prayer(rawValue: row.id) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let prayer {
                bead(Color(hex: WorldSky.of(prayer).tile))
            } else if row.id == "sunrise" {
                Circle()
                    .fill(FSColor.secondary)
                    .frame(width: 7, height: 7)
                    .frame(width: 24)
            }
            FSAdaptiveStack(alignment: .center, spacing: 10, stackedSpacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    name
                    if let caption = row.rakahCaption {
                        Text(caption)
                            .font(.subheadline)
                            .foregroundStyle(FSColor.secondary)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                    Text(row.start.formatted(format))
                        .font(prayer == nil ? .body : .title3.weight(.semibold))
                        .contentTransition(.numericText())
                    if let end = row.end {
                        Text("until \(end.formatted(format))")
                            .font(.subheadline)
                            .foregroundStyle(FSColor.secondary)
                            .contentTransition(.numericText())
                    }
                }
                .monospacedDigit()
            }
        }
        .fsOneLine(minimumScale: 0.75)
        .foregroundStyle(FSColor.text)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
        .accessibilityAddTraits(isCurrent ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("dayRow-\(row.id)")
        .explainsTerm(GlossaryTerm(dayRowID: row.id))
    }

    @ViewBuilder
    private var name: some View {
        if prayer == nil {
            Text(row.title)
                .font(.body)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.title)
                    .fsDisplayFont(size: 22, relativeTo: .title3)
                if isCurrent {
                    Text("Now")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.accentSmallText)
                }
            }
        }
    }

    private func bead(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay {
                if isCurrent {
                    Circle()
                        .stroke(color, lineWidth: 2)
                        .padding(-4)
                }
            }
            .frame(width: 24)
    }

    private var spoken: String {
        var text = row.spokenText(format)
        if let caption = row.rakahCaption {
            text += ", " + caption
        }
        return isCurrent ? text + ", now" : text
    }
}
