import SwiftUI

/// The `-FSWidgetGallery` testing hook. It only takes effect together with `-FSFixedPhase`,
/// so the gallery always runs on the fixed clock with the Makkah fallback and no prompts.
/// `-FSWidgetGalleryPage <lock|large|skies|states>` shows one section on its own, so each UI test screenshot
/// holds whole widgets without depending on how far a swipe scrolls.
enum WidgetGalleryLaunch {
    static let argument = "-FSWidgetGallery"
    static let pageArgument = "-FSWidgetGalleryPage"

    static func isRequested(processInfo: ProcessInfo = .processInfo) -> Bool {
        processInfo.arguments.contains(argument)
    }

    static func page(processInfo: ProcessInfo = .processInfo) -> WidgetGalleryPage {
        let arguments = processInfo.arguments
        guard let index = arguments.firstIndex(of: pageArgument), index + 1 < arguments.count else {
            return .all
        }
        return WidgetGalleryPage(rawValue: arguments[index + 1]) ?? .all
    }
}

/// Which part of the gallery is on show.
enum WidgetGalleryPage: String {
    /// Every family, Home Screen first.
    case all
    /// The Lock Screen row only.
    case lock
    /// The large widget only.
    case large
    /// The small widget through the whole day, and the medium one at both ends of it.
    case skies
    /// Without the picture (StandBy, tinted Home Screens), without a place, without times, and large text.
    case states
}

/// Shows the widget gallery instead of the app's content when `isActive` is true.
struct WidgetGalleryOverride: ViewModifier {
    let isActive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isActive {
            WidgetGalleryView()
        } else {
            content
        }
    }
}

/// Debug only: every widget drawn at its real point size on a wallpaper-like gradient,
/// because widgets themselves cannot be screenshotted in CI.
struct WidgetGalleryView: View {
    private let page = WidgetGalleryLaunch.page()

    @Environment(\.appClock) private var clock
    @EnvironmentObject private var settings: AppSettings

    private static let cornerRadius: CGFloat = 22
    private static let lockTile = Color.white.opacity(0.14)

    /// A known place, so the page shows what most people see. The states page has the fallback.
    private var config: SharedPrayerConfig {
        let makkah = Place.makkahFallback
        return SharedPrayerConfig(
            place: Place(coordinate: makkah.coordinate, timeZone: makkah.timeZone, isFallback: false),
            calculationMethod: settings.calculationMethod,
            asrRule: settings.asrRule,
            highLatitude: settings.highLatitude,
            polarFallback: settings.polarFallback,
            hijriAdjustment: settings.hijriAdjustment
        )
    }

    private func entry(at date: Date, config: SharedPrayerConfig) -> PrayerWidgetEntry {
        PrayerWidgetTimeline.entry(at: date, config: config)
            ?? PrayerWidgetEntry.placeholder(at: date, timeZone: config.place.timeZone)
    }

    var body: some View {
        let now = clock.now()
        let entry = self.entry(at: now, config: config)

        ZStack {
            LinearGradient(
                stops: [
                    Gradient.Stop(color: Color(hex: 0x1B2A6B), location: 0),
                    Gradient.Stop(color: Color(hex: 0x5B4A8F), location: 0.55),
                    Gradient.Stop(color: Color(hex: 0xC66B7A), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Widget gallery")
                        .font(.system(size: 15, weight: .heavy))
                        .accessibilityIdentifier("widgetGallery")

                    switch page {
                    case .all:
                        homeSection(entry)
                        lockSection(entry)
                        largeSection(entry)
                    case .lock:
                        lockSection(entry)
                    case .large:
                        largeSection(entry)
                    case .skies:
                        skiesSection(entry)
                    case .states:
                        statesSection(entry)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func homeSection(_ entry: PrayerWidgetEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            caption("Small")
                .accessibilityIdentifier("widgetGalleryHome")
            home(entry, .small)

            caption("Medium")
            home(entry, .medium)
        }
    }

    /// Half an hour into each prayer of the day on show, and the morning, when no prayer's time is open.
    private func skiesSection(_ entry: PrayerWidgetEntry) -> some View {
        let half: TimeInterval = 30 * 60
        var moments = entry.rows.map { $0.time.addingTimeInterval(half) }
        if let sunrise = entry.rows.first?.end {
            moments.insert(sunrise.addingTimeInterval(half), at: 1)
        }
        let entries = moments.map { self.entry(at: $0, config: config) }
        return VStack(alignment: .leading, spacing: 8) {
            caption("Through the day")
                .accessibilityIdentifier("widgetGallerySkies")
            LazyVGrid(columns: [GridItem(.fixed(148), spacing: 10), GridItem(.fixed(148))], alignment: .leading, spacing: 10) {
                ForEach(entries, id: \.date) { entry in
                    home(entry, .small, width: 148, height: 148)
                }
            }
            if let first = entries.first, let last = entries.last {
                home(first, .medium, width: 321, height: 148)
                home(last, .medium, width: 321, height: 148)
            }
        }
    }

    private func statesSection(_ entry: PrayerWidgetEntry) -> some View {
        let unknown = self.entry(at: entry.date, config: .fallback)
        let without = PrayerWidgetEntry.placeholder(at: entry.date, timeZone: entry.timeZone)
        return VStack(alignment: .leading, spacing: 8) {
            caption("Without the picture")
                .accessibilityIdentifier("widgetGalleryStates")
            home(entry, .medium, width: 321, height: 148, surface: .plain)
            caption("No place yet, and no times")
            HStack(spacing: 10) {
                home(unknown, .small, width: 148, height: 148)
                home(without, .small, width: 148, height: 148)
            }
            caption("Large text")
            HStack(spacing: 10) {
                home(entry, .small, width: 148, height: 148)
                home(entry, .small, width: 148, height: 148, surface: .plain)
            }
            .dynamicTypeSize(.accessibility3)
            home(entry, .medium, width: 321, height: 148)
                .dynamicTypeSize(.accessibility3)
        }
    }

    /// One Home Screen widget at its size in points.
    private func home(
        _ entry: PrayerWidgetEntry,
        _ kind: WidgetLook.Kind,
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        surface: WidgetSurface = .sky
    ) -> some View {
        PrayerWidgetView(entry: entry, kind: kind, countdown: .frozen, surface: surface)
            .frame(width: width ?? (kind == .small ? 170 : 364), height: height ?? (kind == .large ? 382 : 170))
            .background(Self.lockTile)
            .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
    }

    private func lockSection(_ entry: PrayerWidgetEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            caption("Lock Screen inline")
                .accessibilityIdentifier("widgetGalleryLock")
            InlinePrayerWidgetView(entry: entry)
                .font(.system(size: 13, weight: .semibold))

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    caption("Circular")
                    CircularPrayerWidgetView(entry: entry)
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(Self.lockTile))
                }
                VStack(alignment: .leading, spacing: 4) {
                    caption("Rectangular, next prayer")
                    RectangularPrayerWidgetView(entry: entry, countdown: .frozen)
                        .padding(.horizontal, 10)
                        .frame(width: 172, height: 76)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.lockTile))
                }
            }

            caption("Rectangular, today's times")
            TodayTimesRectangularView(entry: entry)
                .padding(.horizontal, 8)
                .frame(width: 172, height: 76)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.lockTile))
        }
        // The Lock Screen draws in white; here the ring would take the app's own tint.
        .tint(.white)
        .environment(\.colorScheme, .dark)
    }

    private func largeSection(_ entry: PrayerWidgetEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            caption("Large")
                .accessibilityIdentifier("widgetGalleryLarge")
            home(entry, .large)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.85))
    }
}
