import Combine
import SwiftUI
import UIKit

@main
struct FiveSkiesApp: App {
    /// Only notes what the launch came with (a notification, a link), for the opening moment.
    @UIApplicationDelegateAdaptor(IntroAppDelegate.self) private var introDelegate
    @StateObject private var location: LocationProvider
    /// Tells the player when a prayer time arrives, for "Pause for prayer".
    @StateObject private var arrivals: PrayerArrivalMonitor
    @StateObject private var settings: AppSettings
    @StateObject private var scheduler: NotificationScheduler
    /// Loads the bundled Quran text once, off the main thread, for the Quran tab.
    @StateObject private var quran = QuranStore()
    /// Quran Foundation translations, kept offline only through Content Sync.
    @StateObject private var translations: TranslationStore
    /// The one recitation player, shared by the Quran tab and the lock screen controls. Kept, not
    /// observed: its position changes several times a second, and only the views that show it
    /// should be worked out again.
    @State private var listenPlayer: ListenPlayer
    /// True until the first-run flow closes, so Today does not ask for location behind it.
    @State private var firstRunPending = OnboardingGate.live().shouldShow
    /// Lets any screen open the reader at an ayah and bring the Quran tab forward.
    @StateObject private var navigator = QuranNavigator(route: AppRoute.launchRoute(in: ProcessInfo.processInfo.arguments))

    /// The living background every tab stands on, and the sparks over it.
    @State private var camera: WorldCamera
    @State private var sparks = WorldSparks()

    private let launch: LaunchOptions
    private let service: PrayerTimesService
    private let clock: AppClock

    init() {
        let launch = LaunchOptions()
        let service = PrayerTimesService()
        let settings = AppSettings()
        let location = LocationProvider()
        _location = StateObject(wrappedValue: location)
        let translationStore = TranslationStore.live()
        _translations = StateObject(wrappedValue: translationStore)
        let player = ListenPlayer.live()
        // A memorize session that was cut off (force quit) gives the play modes back here.
        HifzBorrowedModes.giveBack(to: player)
        player.timingProvider = SurahTimingFactory.live()
        player.meaningProvider = TranslationMeaningProvider(store: translationStore)
        _listenPlayer = State(initialValue: player)
        self.launch = launch
        self.service = service
        _settings = StateObject(wrappedValue: settings)
        // Locals only here too: the closure runs later, on clock changes and background refreshes.
        let scheduler = NotificationScheduler(launch: launch)
        scheduler.refreshSource = {
            guard let place = NotificationPlaceRule.place(
                known: location.knownPlace,
                isAwaitingFix: location.isAwaitingFix
            ) else {
                return nil
            }
            return NotificationRefreshInput(
                service: service
                    .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
                    .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
                    .applying(hijriAdjustment: settings.hijriAdjustment),
                place: place,
                preferences: settings.alertPreferences,
                isPrivate: settings.privateReminders
            )
        }
        _scheduler = StateObject(wrappedValue: scheduler)
        // Inert until project.yml declares the background mode and the task identifier.
        NotificationBackgroundRefresh.register(scheduler: scheduler)
        // Before the first scene connects, so a tap on an adhan alert that starts the app is seen.
        // The only notification delegate in the app: the intro's app delegate sets none.
        AdhanAlarmRouter.shared.install(launch: launch)
        // The App Store sends an unfinished tip once, right after launch, so listen from here.
        TipStore.shared.startListening()
        // Exists from launch, so a restored backup reaches the daily reading reminder too.
        _ = DailyReminderStore.shared
        if let phase = launch.fixedPhase,
           let fixed = AppClock.fixed(
               in: phase,
               at: Place.makkahFallback,
               service: service
                   .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
                   .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
                   .applying(hijriAdjustment: settings.hijriAdjustment),
               today: AppClock.system.now()
           ) {
            clock = fixed
        } else {
            clock = .system
        }
        // Locals only: the autoclosure below must not capture self.
        let monitorClock = clock
        let firstMoment = monitorClock.now()
        let firstDay = WorldClock.day(settings: settings, location: location, service: service, now: firstMoment)
        _camera = State(initialValue: WorldCamera(phase: firstDay?.skyPhase(at: firstMoment) ?? .maghrib))
        let monitor = PrayerArrivalMonitor(
            service: service,
            settings: settings,
            place: { location.knownPlace ?? Place.makkahFallback },
            clock: monitorClock,
            launch: launch
        )
        _arrivals = StateObject(wrappedValue: monitor)
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $navigator.selectedTab) {
                TodayView(
                    location: location,
                    service: service,
                    requestsLocation: launch.requestsLocation && !firstRunPending
                )
                .id(firstRunPending)
                .miniPlayer()
                .tabArrival()
                .skinTabBar()
                .tint(FSColor.accent)
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(AppTab.today)

                // The Quran tab holds its own bar where the tab bar has no accessory (QuranPlayBar).
                QuranTabView()
                    .tabArrival()
                    .skinTabBar()
                    .tint(FSColor.accent)
                    .tabItem { Label("Quran", systemImage: "book") }
                    .tag(AppTab.quran)

                LearnTabView()
                    .tabArrival()
                    .skinTabBar()
                    .tint(FSColor.accent)
                    .tabItem { Label("Learn", systemImage: "graduationcap") }
                    .tag(AppTab.learn)

                // Qibla is a button on Today now; the old More tab is "You".
                MoreTabView()
                    .tabArrival()
                    .skinTabBar()
                    .tint(FSColor.accent)
                    .tabItem { Label("You", systemImage: "person.crop.circle") }
                    .tag(AppTab.you)
            }
            // What is playing, above the tab bar on every tab.
            .miniPlayerBar(recitation: listenPlayer, navigator: navigator)
            // Colours the selected tab bar item only; each tab sets its own tint for its content.
            .modifier(SkinTabSelectionTint())
            .firstRunFlow(location: location) {
                firstRunPending = false
                // The welcome asks for alerts last, so plan them as soon as it closes.
                scheduler.refreshNow()
            }
            .whatsNewSheet()
            // The opening moment on a cold launch. Reads the skin from the window, not from here.
            .modifier(IntroOverlay(isFirstRunPending: firstRunPending))
            .modifier(WidgetGalleryOverride(
                isActive: launch.fixedPhase != nil && WidgetGalleryLaunch.isRequested()
            ))
            .modifier(WidgetConfigSync(settings: settings, location: location, isEnabled: launch.requestsLocation))
            .modifier(NotificationRefresh(
                settings: settings,
                scheduler: scheduler,
                location: location,
                service: service
            ))
            .modifier(ContinueListeningNote(player: listenPlayer))
            .modifier(NewToIslamDefaults(settings: settings, translations: translations))
            .modifier(ReadingAidsFirstRun(translations: translations, isWaitingForWelcome: firstRunPending, isTestLaunch: !launch.requestsLocation))
            .modifier(PrayerPauseWiring(arrivals: arrivals, player: listenPlayer, settings: settings, location: location))
            // Shows the adhan player over the app after a tap on an adhan alert or alarm.
            // Inside the motion and skin values below, so the player gets them too.
            .modifier(AdhanPlaybackHost())
            .overlay { WorldSparksLayer() }
            .modifier(MotionEnvironment(
                isFixedPhase: launch.fixedPhase != nil,
                forcesAnimation: MotionPolicy.forcesAnimation()
            ))
            .tint(FSColor.accent)
            // The day or the night page, and the window's colour scheme to match.
            .modifier(FSSkinEnvironment())
            .modifier(WorldClock(settings: settings, location: location, service: service))
            .environment(camera)
            .environment(sparks)
            .environment(\.appClock, clock)
            .environmentObject(settings)
            .environmentObject(scheduler)
            .environmentObject(quran)
            .environmentObject(translations)
            .environmentObject(listenPlayer)
            .environmentObject(navigator)
        }
    }
}

/// Which place the app-level reschedule uses. Pure.
enum NotificationPlaceRule {
    /// The known place (chosen city, fresh location or the last one saved). With none:
    /// nil while the first location may still arrive, also after a try that failed, so nothing is
    /// scheduled for Makkah's times by mistake (Today shows them, labelled, after a few seconds;
    /// alerts do not follow it); the Makkah default only when no location is coming.
    static func place(known: Place?, isAwaitingFix: Bool) -> Place? {
        if let known {
            return known
        }
        return isAwaitingFix ? nil : Place.makkahFallback
    }
}

/// Reschedules prayer notifications as far ahead as iOS allows: when settings or the place
/// change, on every app open, and when the clock, the time zone or the day changes.
/// Asks for a background refresh when the app leaves the screen (inert until declared,
/// see `NotificationBackgroundRefresh`).
private struct NotificationRefresh: ViewModifier {
    @ObservedObject var settings: AppSettings
    @ObservedObject var scheduler: NotificationScheduler
    @ObservedObject var location: LocationProvider
    let service: PrayerTimesService

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appClock) private var clock

    func body(content: Content) -> some View {
        content
            .onAppear {
                reschedule()
            }
            .onChange(of: settings.snapshot) { _, _ in
                reschedule()
            }
            .onChange(of: settings.privateReminders) { _, isPrivate in
                // The daily reading reminder is its own request, so it takes the new wording here.
                DailyReminderStore.shared.sync(isPrivate: isPrivate)
            }
            .onChange(of: location.coordinate) { _, _ in
                reschedule()
            }
            .onChange(of: location.placeTimeZoneIdentifier) { _, _ in
                // A chosen city's own zone became known, or the phone was found on a new clock.
                reschedule()
            }
            .onChange(of: location.authorizationStatus) { _, _ in
                reschedule()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    reschedule()
                } else if phase == .background {
                    NotificationBackgroundRefresh.submitNext()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                reschedule()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                reschedule()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                reschedule()
            }
    }

    /// Uses the settings and place of this moment (`NotificationScheduler.refreshSource`). Nothing
    /// is planned while the first location is still on its way, or after the phone changed clocks
    /// until its new location is known (`NotificationScheduler.action`).
    private func reschedule() {
        scheduler.refreshNow(now: clock.now())
    }
}

/// Notes each surah that starts playing for Today's continue card.
private struct ContinueListeningNote: ViewModifier {
    @ObservedObject var player: ListenPlayer
    @Environment(\.appClock) private var clock

    func body(content: Content) -> some View {
        content
            .onChange(of: player.item) { _, item in
                guard let item else { return }
                ContinueStore.shared.noteListening(
                    sura: item.chapter,
                    ayah: player.currentAyah,
                    reciterName: item.reciter.name,
                    at: clock.now()
                )
            }
    }
}

/// Connects prayer arrivals to the player and keeps the monitor's next wake-up current.
private struct PrayerPauseWiring: ViewModifier {
    @ObservedObject var arrivals: PrayerArrivalMonitor
    let player: ListenPlayer
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationProvider

    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear {
                arrivals.onArrival = { [weak player] arrival in
                    player?.prayerTimeArrived(name: arrival.prayer.displayName)
                }
                arrivals.start()
            }
            .onChange(of: settings.snapshot) { _, _ in arrivals.refresh() }
            .onChange(of: location.coordinate) { _, _ in arrivals.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    arrivals.refresh()
                }
            }
    }
}

extension View {
    /// The tab bar of the system. From iOS 26 on that is its own glass, left alone, with the content
    /// softened where it runs under a bar. Before, a bar in the skin: night ink in Mihrab, white in
    /// Iznik. Applied to the content inside each tab, where these modifiers take effect.
    func skinTabBar() -> some View {
        modifier(SkinTabBar())
    }
}

private struct SkinTabBar: ViewModifier {
    @Environment(\.fsSkin) private var skin
    @Environment(WorldCamera.self) private var camera

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // No background and no colour scheme of ours here: they would stand in for the glass.
            content.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        } else {
            // Learn and You are night at every hour.
            let isNight = skin.isDark || camera.isNightBehindBar
            content
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarBackground(
                    isNight ? Color(hex: FSSkin.mihrab.palette.ground, opacity: 0.94) : skin.panel,
                    for: .tabBar
                )
                .toolbarColorScheme(isNight ? ColorScheme.dark : ColorScheme.light, for: .tabBar)
        }
    }
}

/// The selected tab bar item takes the skin's accent: gold in Mihrab, cobalt in Iznik. Over
/// the night of Learn and You by day it is white: the glass there can be dark or still light, and white is
/// read on both. The colour
/// scheme of the window, which follows the skin too, does the rest of the bar.
private struct SkinTabSelectionTint: ViewModifier {
    @Environment(\.fsSkin) private var skin
    @Environment(WorldCamera.self) private var camera

    func body(content: Content) -> some View {
        content.tint(!skin.isDark && camera.isNightBehindBar ? Color.white : skin.accent)
    }
}

/// Plan N2: turning on "New to Islam" also turns on the transliteration under each ayah.
/// Turning it off leaves the reading choices as they are.
private struct NewToIslamDefaults: ViewModifier {
    @ObservedObject var settings: AppSettings
    let translations: TranslationStore

    func body(content: Content) -> some View {
        content.onChange(of: settings.newToIslam) { _, isOn in
            // Turned on by a restored backup: its own transliteration switch stands.
            let isRestored = settings.takeNewToIslamCameFromBackup()
            if isOn, !isRestored {
                translations.showsTransliteration = true
            }
        }
    }
}

/// FABLE R1: after the welcome, download the default English translation and the transliteration
/// once, so the meaning and transliteration are there without finding a switch. Retried on later
/// launches until it has run while online. The Reading sheet switches still turn them off.
private struct ReadingAidsFirstRun: ViewModifier {
    let translations: TranslationStore
    let isWaitingForWelcome: Bool
    /// Screenshots and tests never download anything.
    let isTestLaunch: Bool

    func body(content: Content) -> some View {
        content.task(id: isWaitingForWelcome) {
            guard !isWaitingForWelcome, !isTestLaunch else { return }
            let defaults = UserDefaults.standard
            guard !defaults.bool(forKey: TranslationStore.readingAidsSetupKey) else { return }
            await translations.turnOnReadingAids(defaults: defaults)
            if translations.isConnected {
                defaults.set(true, forKey: TranslationStore.readingAidsSetupKey)
            }
        }
    }
}
