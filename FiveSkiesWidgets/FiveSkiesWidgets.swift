import SwiftUI
import WidgetKit

@main
struct FiveSkiesWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        TodayPrayersWidget()
        PrayerProgressWidget()
        LockScreenPrayerWidget()
        TodayTimesLockWidget()
    }
}

/// The present prayer on its sky and the next one below it (systemSmall). iOS also shows this size
/// in StandBy and CarPlay.
struct NextPrayerWidget: Widget {
    let kind = "NextPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerTimelineProvider()) { entry in
            HomePrayerEntryView(entry: entry, kind: .small)
        }
        .configurationDisplayName("Now and next")
        .description("The prayer it is time for, the next one and a live countdown.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// "Today's prayers" (systemMedium).
struct TodayPrayersWidget: Widget {
    let kind = "TodayPrayersWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerTimelineProvider()) { entry in
            HomePrayerEntryView(entry: entry, kind: .medium)
        }
        .configurationDisplayName("Today's prayers")
        .description("When each prayer starts and ends today, and a countdown to the next one.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// "Prayers and progress" (systemLarge).
struct PrayerProgressWidget: Widget {
    let kind = "PrayerProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: PrayerTimelineProvider(progressStep: PrayerWidgetTimeline.progressStep)
        ) { entry in
            HomePrayerEntryView(entry: entry, kind: .large)
        }
        .configurationDisplayName("Prayers and progress")
        .description("Each prayer's start and end, and how far along you are toward the next one.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

/// Words on the five skies. Where the system takes the picture away (StandBy, tinted and clear Home
/// Screens) or colours everything itself, the words stand on what it puts there instead.
private struct HomePrayerEntryView: View {
    let entry: PrayerWidgetEntry
    let kind: WidgetLook.Kind

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        PrayerWidgetView(
            entry: entry,
            kind: kind,
            surface: renderingMode == .fullColor && showsBackground ? .sky : .plain,
            drawsSky: false
        )
        .containerBackground(for: .widget) {
            WidgetSkyPicture(entry: entry, kind: kind)
        }
    }
}

/// Lock screen circle (progress toward the next prayer), rectangle (next prayer, time and a
/// live countdown) and inline line.
struct LockScreenPrayerWidget: Widget {
    let kind = "LockScreenPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: PrayerTimelineProvider(progressStep: PrayerWidgetTimeline.progressStep)
        ) { entry in
            LockScreenPrayerEntryView(entry: entry)
        }
        .configurationDisplayName("Next prayer")
        .description("The next prayer and a live countdown on your Lock Screen.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

/// Lock screen rectangle listing all five times, the current one marked. Entries at each
/// prayer time and at sunrise move the mark on time.
struct TodayTimesLockWidget: Widget {
    let kind = "TodayTimesLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerTimelineProvider()) { entry in
            TodayTimesRectangularView(entry: entry)
                .containerBackground(for: .widget) {
                    Color.clear
                }
        }
        .configurationDisplayName("Today's times")
        .description("All five prayer times on your Lock Screen, the current one marked.")
        .supportedFamilies([.accessoryRectangular])
    }
}

private struct LockScreenPrayerEntryView: View {
    let entry: PrayerWidgetEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            CircularPrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    AccessoryWidgetBackground()
                }
        case .accessoryRectangular:
            RectangularPrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Color.clear
                }
        default:
            InlinePrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Color.clear
                }
        }
    }
}
