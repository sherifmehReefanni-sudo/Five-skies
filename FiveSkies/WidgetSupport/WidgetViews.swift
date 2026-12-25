import CoreText
import SwiftUI
import WidgetKit

// The words of the widgets, compiled into the app and the widget extension, so the app's debug
// widget gallery can draw the same views. The extension wraps them, tells them whether the sky is
// there, and supplies the container background separately. The picture is in WidgetSky.swift, the
// sizes and places in WidgetLook.swift.

/// How the countdown is drawn. Widgets use `.live`, a system timer that ticks without new
/// entries. The gallery uses `.frozen`, worked out from the entry's own date, so screenshots are stable.
enum WidgetCountdownMode {
    case live
    case frozen
}

/// Text helpers shared by every widget.
enum PrayerWidgetText {
    /// "2:13 PM" in 12-hour locales or "14:13" in 24-hour ones, in the place's time zone,
    /// using the same rules as the Today tiles.
    static func time(_ date: Date, timeZone: TimeZone) -> String {
        let format = TileTimeFormat(timeZone: timeZone)
        if let period = format.period(date) {
            return "\(format.time(date)) \(period)"
        }
        return format.time(date)
    }

    /// "in 1h 12m" style countdown, rounded up to the next whole minute.
    static func countdown(from now: Date, to target: Date) -> String {
        let minutes = max(1, Int((target.timeIntervalSince(now) / 60).rounded(.up)))
        let hours = minutes / 60
        let remainder = minutes % 60
        return hours > 0 ? "in \(hours)h \(remainder)m" : "in \(remainder)m"
    }

    /// A short name that fits inside the circular lock screen widget.
    static func abbreviation(_ prayer: Prayer) -> String {
        switch prayer {
        case .fajr: return "Fajr"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Mgrb"
        case .isha: return "Isha"
        }
    }

    /// Shown while the place is not known and the times are those of Makkah.
    static let fallbackPlace = "Makkah times"

    /// Shown when the sun gives no times here. The app says why.
    static let noTimes = "No times here today"
    static let noTimesHint = "Open Five Skies to see why."

    /// What VoiceOver says for a prayer: "Fajr, 5:49 AM, until 6:55 AM".
    static func spoken(_ horizon: WidgetHorizon, timeZone: TimeZone) -> String {
        let start = "\(horizon.prayer.displayName), \(time(horizon.time, timeZone: timeZone))"
        guard let end = horizon.end else { return start }
        return "\(start), \(until(end, timeZone: timeZone))"
    }

    /// "5:34" or "17:34" with no AM or PM, for the tight lock screen list.
    static func compactTime(_ date: Date, timeZone: TimeZone) -> String {
        TileTimeFormat(timeZone: timeZone).time(date)
    }

    /// "until 6:52 AM", the end of a prayer's window.
    static func until(_ end: Date, timeZone: TimeZone) -> String {
        "until \(time(end, timeZone: timeZone))"
    }

    /// "Asr at 3:15 PM", for the inline lock screen widget.
    static func inline(_ entry: PrayerWidgetEntry) -> String {
        guard entry.hasTimes else { return noTimes }
        let next = "\(entry.next.prayer.displayName) at \(time(entry.next.time, timeZone: entry.timeZone))"
        return entry.isFallback ? "\(next), \(fallbackPlace)" : next
    }
}

/// The display font of the app, at an exact size: `WidgetLook` works out the sizes. The extension
/// lists the font file itself, and a missing one falls back to the bold system font.
enum WidgetFont {
    private static let family = "El Messiri"
    private static let loadedName: String? = ["ElMessiri-Bold", "ElMessiri-Regular"].first { name in
        // A name the system does not know gives some other font, so the family is compared.
        let font = CTFontCreateWithName(name as CFString, 12, nil)
        return (CTFontCopyFamilyName(font) as String) == family
    }

    static var isLoaded: Bool { loadedName != nil }

    static func name(size: CGFloat) -> Font {
        if let loadedName {
            return Font.custom(loadedName, fixedSize: size)
        }
        return Font.system(size: size, weight: .bold)
    }
}

/// What the words of a Home Screen widget stand on.
enum WidgetSurface {
    /// The five skies in full colour.
    case sky
    /// No picture: StandBy, and tinted or clear Home Screens. The words are white and the horizons lines.
    case plain
}

/// The countdown to the next prayer, live or frozen: "in 56m", or "Isha in 56m" with the name.
struct WidgetCountdownText: View {
    let entry: PrayerWidgetEntry
    let mode: WidgetCountdownMode
    var isNamed = false

    var body: some View {
        switch mode {
        case .live:
            (Text(verbatim: "\(prefix)in ") + Text(timerInterval: liveInterval, countsDown: true))
                .monospacedDigit()
        case .frozen:
            Text(verbatim: prefix + PrayerWidgetText.countdown(from: entry.date, to: entry.next.time))
        }
    }

    private var prefix: String {
        isNamed ? "\(entry.next.prayer.displayName) " : ""
    }

    /// From the entry's date to the next prayer. The lower bound never passes the upper one.
    private var liveInterval: ClosedRange<Date> {
        min(entry.date, entry.next.time)...entry.next.time
    }
}

// MARK: - Home Screen

/// The three Home Screen widgets: a window on the app's Today page. The prayer whose time it is
/// stands large on its own sky, the others are horizons.
/// Small: that prayer and the next one. Medium: all five with their ends. Large: also the progress
/// toward the next prayer.
struct PrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    let kind: WidgetLook.Kind
    var countdown: WidgetCountdownMode = .live
    var surface: WidgetSurface = .sky
    /// False in the widget extension, which passes `WidgetSkyPicture` to the container instead.
    var drawsSky = true

    @ScaledMetric(relativeTo: .body) private var textPercent: CGFloat = 100

    var body: some View {
        ZStack {
            if drawsSky, surface == .sky {
                WidgetSkyPicture(entry: entry, kind: kind)
            }
            if entry.hasTimes {
                GeometryReader { proxy in
                    if proxy.size.width > 1, proxy.size.height > 1 {
                        WidgetWords(
                            entry: entry,
                            look: WidgetLook(
                                entry: entry,
                                kind: kind,
                                width: Double(proxy.size.width),
                                height: Double(proxy.size.height),
                                textFactor: Double(textPercent) / 100
                            ),
                            countdown: countdown,
                            surface: surface
                        )
                    }
                }
            } else {
                NoTimesWords()
                    .modifier(WidgetInk(sky: WorldSky.of(entry.phase), surface: surface))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// White or dark words, as the sky asks. White ones get a soft edge, for the lighter part of a sky.
private struct WidgetInk: ViewModifier {
    let sky: WorldSky
    let surface: WidgetSurface

    private var isShaded: Bool { surface == .sky && sky.ink == 0xFFFFFF }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(surface == .sky ? Color(hex: sky.ink) : Color.white)
            .shadow(color: .black.opacity(isShaded ? 0.35 : 0), radius: 3, x: 0, y: 1)
    }
}

/// Every horizon's words, each where `WidgetLook` puts them.
private struct WidgetWords: View {
    let entry: PrayerWidgetEntry
    let look: WidgetLook
    let countdown: WidgetCountdownMode
    let surface: WidgetSurface

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(look.scene.horizons.enumerated()), id: \.offset) { index, horizon in
                let sky = WorldSky.of(horizon.prayer)
                if surface == .plain, index > 0 {
                    WidgetCrest(drop: look.drop, isFilled: false)
                        .stroke(Color(hex: sky.tile), lineWidth: 1.5)
                        .opacity(0.6)
                        .frame(width: look.width, height: look.drop)
                        .offset(y: look.tops[index])
                        .accessibilityHidden(true)
                }
                words(horizon, isOpen: index == look.scene.open)
                    .frame(width: look.room, height: look.wordHeights[index], alignment: .topLeading)
                    .modifier(WidgetInk(sky: sky, surface: surface))
                    .offset(x: look.margin, y: look.wordTops[index])
            }
        }
        .frame(width: look.width, height: look.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func words(_ horizon: WidgetHorizon, isOpen: Bool) -> some View {
        if isOpen {
            openWords(horizon)
                .accessibilityElement(children: .combine)
                .accessibilityValue(look.scene.isNow ? Text("Now") : Text("Next prayer"))
        } else if look.kind == .small {
            nextWords(horizon)
                .accessibilityElement(children: .combine)
                .accessibilityValue(horizon.time == entry.next.time ? Text("Next prayer") : Text(verbatim: ""))
        } else {
            row(horizon)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: PrayerWidgetText.spoken(horizon, timeZone: entry.timeZone)))
                // Compared by time, so tomorrow's Fajr does not mark this morning's.
                .accessibilityValue(horizon.time == entry.next.time ? Text("Next prayer") : Text(verbatim: ""))
        }
    }

    // MARK: The open prayer

    @ViewBuilder
    private func openWords(_ horizon: WidgetHorizon) -> some View {
        switch look.kind {
        case .small:
            VStack(alignment: .leading, spacing: 0) {
                openName(horizon)
                openTime(horizon)
                ForEach(Array(look.lines.enumerated()), id: \.offset) { _, line in
                    lineText(line, horizon)
                }
            }
        case .medium:
            ZStack {
                VStack(alignment: .leading, spacing: 0) {
                    openName(horizon)
                    openTime(horizon)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                VStack(alignment: .trailing, spacing: 0) {
                    ForEach(Array(look.lines.enumerated()), id: \.offset) { _, line in
                        lineText(line, horizon)
                    }
                }
                .multilineTextAlignment(.trailing)
                .frame(width: WidgetLook.widestCountdown * look.lineSize, alignment: .trailing)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
        case .large:
            VStack(alignment: .leading, spacing: 0) {
                openName(horizon)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    openTime(horizon)
                        .layoutPriority(1)
                    lineText(.until, horizon)
                }
                .frame(height: look.timeHeight)
                HStack(spacing: 8) {
                    lineText(.countdown, horizon)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if look.lines.contains(.place) {
                        lineText(.place, horizon)
                            .fixedSize()
                    }
                }
                ProgressBar(progress: entry.progress, width: look.room)
                    .padding(.top, WidgetLook.barGap)
            }
        }
    }

    private func openName(_ horizon: WidgetHorizon) -> some View {
        nameText(horizon, size: look.nameSize)
            .frame(height: look.nameHeight)
            .widgetAccentable()
    }

    private func openTime(_ horizon: WidgetHorizon) -> some View {
        timeText(horizon, size: look.timeSize)
            .frame(height: look.timeHeight)
    }

    @ViewBuilder
    private func lineText(_ line: WidgetLine, _ horizon: WidgetHorizon) -> some View {
        Group {
            switch line {
            case .countdown:
                // The open prayer is itself the next one while no prayer's time is open.
                WidgetCountdownText(entry: entry, mode: countdown, isNamed: look.scene.isNow)
                    .fontWeight(.semibold)
            case .until:
                if let end = horizon.end {
                    Text(verbatim: PrayerWidgetText.until(end, timeZone: entry.timeZone))
                }
            case .place:
                Text(verbatim: PrayerWidgetText.fallbackPlace)
            }
        }
        .font(.system(size: look.lineSize))
        .modifier(OneLine(height: look.lineHeight))
    }

    // MARK: The other prayers

    /// The next prayer in the small widget: its name and time, and how long until then.
    private func nextWords(_ horizon: WidgetHorizon) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                nameText(horizon, size: look.rowNameSize)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                timeText(horizon, size: look.rowTimeSize)
            }
            .frame(height: look.rowNameSize * 1.15)
            if look.scene.isNow {
                WidgetCountdownText(entry: entry, mode: countdown)
                    .font(.system(size: look.rowLineSize))
                    .modifier(OneLine(height: look.rowLineSize * 1.25))
            }
        }
    }

    /// A prayer in the medium and large widgets: name, time and end in three columns.
    private func row(_ horizon: WidgetHorizon) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            nameText(horizon, size: look.rowNameSize)
                .frame(width: look.rowNameWidth, alignment: .leading)
            timeText(horizon, size: look.rowTimeSize)
                .layoutPriority(1)
            Spacer(minLength: 0)
            if look.rowsShowEnd, let end = horizon.end {
                Text(verbatim: PrayerWidgetText.until(end, timeZone: entry.timeZone))
                    .font(.system(size: look.rowLineSize))
                    .modifier(OneLine(height: nil))
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Pieces

    private func nameText(_ horizon: WidgetHorizon, size: Double) -> some View {
        Text(verbatim: horizon.prayer.displayName)
            .font(WidgetFont.name(size: size))
            .modifier(OneLine(height: nil))
    }

    private func timeText(_ horizon: WidgetHorizon, size: Double) -> some View {
        Text(verbatim: PrayerWidgetText.time(horizon.time, timeZone: entry.timeZone))
            .font(.system(size: size, weight: .semibold))
            .monospacedDigit()
            .modifier(OneLine(height: nil))
    }
}

/// One line that gets smaller when it is too wide, never because of the height it is given: the
/// display font brings much air of its own and is placed without it.
private struct OneLine: ViewModifier {
    let height: CGFloat?

    func body(content: Content) -> some View {
        content
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: height)
    }
}

/// When the sun gives no times here: the widgets say so and never show made up ones.
private struct NoTimesWords: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: PrayerWidgetText.noTimes)
                .font(.headline)
            Text(verbatim: PrayerWidgetText.noTimesHint)
                .font(.subheadline)
        }
        .minimumScaleFactor(0.6)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// A thin rounded bar filled to `progress` in the colour of the words.
private struct ProgressBar: View {
    let progress: Double
    let width: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .opacity(0.25)
            Capsule()
                .frame(width: max(6, width * progress))
                .widgetAccentable()
        }
        .frame(width: width, height: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Lock Screen
// Colours are left to the system, so these read in the vibrant, accented and full colour modes.
// Nothing is told by colour alone.

/// Lock screen circle: the next prayer and its time in a ring that fills through the current
/// window, from the previous prayer toward the next.
struct CircularPrayerWidgetView: View {
    let entry: PrayerWidgetEntry

    var body: some View {
        if entry.hasTimes {
            Gauge(value: entry.progress, in: 0...1) {
                Text(verbatim: entry.next.prayer.displayName)
            } currentValueLabel: {
                VStack(spacing: 0) {
                    Text(verbatim: PrayerWidgetText.abbreviation(entry.next.prayer))
                        .font(.system(size: 12, weight: .semibold))
                        .widgetAccentable()
                    Text(verbatim: PrayerWidgetText.compactTime(entry.next.time, timeZone: entry.timeZone))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Next prayer \(entry.next.prayer.displayName)"))
            .accessibilityValue(Text(verbatim: PrayerWidgetText.time(entry.next.time, timeZone: entry.timeZone)
                + (entry.isFallback ? ", \(PrayerWidgetText.fallbackPlace)" : "")))
        } else {
            Image(systemName: "moon.stars")
                .font(.title2)
                .accessibilityLabel(Text(verbatim: PrayerWidgetText.noTimes))
        }
    }
}

/// Lock screen rectangle: the next prayer and its time, the countdown, and what it is now.
struct RectangularPrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    var countdown: WidgetCountdownMode = .live

    var body: some View {
        Group {
            if entry.hasTimes {
                // The third line goes first when large text needs the room.
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 1) {
                        next
                        Text(verbatim: entry.isFallback ? PrayerWidgetText.fallbackPlace : "Now: \(entry.currentPeriodName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 1) { next }
                }
            } else {
                LockNoTimes()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var next: some View {
        Text(verbatim: "\(entry.next.prayer.displayName) \(PrayerWidgetText.time(entry.next.time, timeZone: entry.timeZone))")
            .font(.headline)
            .widgetAccentable()
        WidgetCountdownText(entry: entry, mode: countdown)
            .font(.subheadline)
            .multilineTextAlignment(.leading)
    }
}

private struct LockNoTimes: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: PrayerWidgetText.noTimes)
                .font(.headline)
                .widgetAccentable()
            Text(verbatim: PrayerWidgetText.noTimesHint)
                .font(.caption)
        }
    }
}

/// Lock screen rectangle, second style: the five times in a row, the current one marked by a
/// filled shape and heavier words.
struct TodayTimesRectangularView: View {
    let entry: PrayerWidgetEntry

    var body: some View {
        Group {
            if entry.hasTimes {
                VStack(alignment: .leading, spacing: 2) {
                    if entry.isFallback {
                        Text(verbatim: PrayerWidgetText.fallbackPlace)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 0) {
                        ForEach(entry.rows, id: \.prayer) { row in
                            column(for: row)
                        }
                    }
                }
            } else {
                LockNoTimes()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func column(for row: PrayerWidgetRow) -> some View {
        let isCurrent = row.prayer == entry.current
        let time = PrayerWidgetText.time(row.time, timeZone: entry.timeZone)
        return VStack(spacing: 1) {
            Text(verbatim: row.prayer.displayName)
                .font(.system(size: 11, weight: isCurrent ? .bold : .medium))
            Text(verbatim: PrayerWidgetText.compactTime(row.time, timeZone: entry.timeZone))
                .font(.system(size: 14, weight: isCurrent ? .bold : .medium))
                .monospacedDigit()
        }
        // Five times side by side in the narrowest widget, all at the same size.
        .fontWidth(.condensed)
        .padding(.horizontal, 1)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background {
            if isCurrent {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.25))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(row.prayer.displayName) \(time)\(isCurrent ? ", now" : "")"))
    }
}

/// Lock screen inline line above the clock: "Asr at 3:15 PM".
struct InlinePrayerWidgetView: View {
    let entry: PrayerWidgetEntry

    var body: some View {
        Text(PrayerWidgetText.inline(entry))
    }
}
