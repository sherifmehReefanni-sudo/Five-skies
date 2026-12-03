import SwiftUI

@main
struct FiveSkiesApp: App {
    @StateObject private var location: LocationProvider
    /// Tells the player when a prayer time arrives, for "Pause for prayer".
    @StateObject private var arrivals: PrayerArrivalMonitor
    @StateObject private var settings: AppSettings
    @StateObject private var scheduler: NotificationScheduler
    /// Loads the bundled Quran text once, off the main thread, for the Quran tab.
    @StateObject private var quran = QuranStore()
    /// Quran Foundation translations, kept offline only through Content Sync.
    @StateObject private var translations: TranslationStore
    /// Decides when the signature shooting star plays on Today.
    @StateObject private var signatureStar = SignatureStarController()
    /// The one recitation player, shared by the Quran tab and the lock screen controls.
    @StateObject private var listenPlayer: ListenPlayer
    /// True until the first-run flow closes, so Today does not ask for location behind it.
    @State private var firstRunPending = OnboardingGate.live().shouldShow
    /// Lets any screen open the reader at an ayah and bring the Quran tab forward.
    @StateObject private var navigator = QuranNavigator(route: AppRoute.launchRoute(in: ProcessInfo.processInfo.arguments))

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
        player.timingProvider = SurahTimingFactory.live()
        player.meaningProvider = TranslationMeaningProvider(store: translationStore)
        _listenPlayer = StateObject(wrappedValue: player)
        self.launch = launch
        self.service = service
        _settings = StateObject(wrappedValue: settings)
        _scheduler = StateObject(wrappedValue: NotificationScheduler(launch: launch))
        if let phase = launch.fixedPhase,
           let fixed = AppClock.fixed(
               in: phase,
               at: Place.makkahFallback,
               service: service.applying(method: settings.calculationMethod, asrRule: settings.asrRule),
               today: AppClock.system.now()
           ) {
            clock = fixed
        } else {
            clock = .system
        }
        // Locals only: the autoclosure below must not capture self.
        let monitorClock = clock
        let monitor = PrayerArrivalMonitor(
            service: service,
            settings: settings,
            place: { location.coordinate.map { Place.device($0) } ?? Place.makkahFallback },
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
                .tabArrival()
                .skinTabBar()
                .tint(FSColor.accent)
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(AppTab.today)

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
            // Colours the selected tab bar item only; each tab sets its own tint for its content.
            .modifier(SkinTabSelectionTint())
            .firstRunFlow(location: location) { firstRunPending = false }
            .whatsNewSheet()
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
            .modifier(SignatureStarLifecycle(controller: signatureStar))
            .modifier(ContinueListeningNote(player: listenPlayer))
            .modifier(NewToIslamDefaults(settings: settings, translations: translations))
            .modifier(ReadingAidsFirstRun(translations: translations, isWaitingForWelcome: firstRunPending, isTestLaunch: !launch.requestsLocation))
            .modifier(PrayerPauseWiring(arrivals: arrivals, player: listenPlayer, settings: settings, location: location))
            .modifier(MotionEnvironment(
                isFixedPhase: launch.fixedPhase != nil,
                forcesAnimation: MotionPolicy.forcesAnimation()
            ))
            .tint(FSColor.accent)
            // Works out the skin (Mihrab or Iznik) and holds the window's colour scheme.
            .modifier(FSSkinEnvironment())
            .environment(\.appClock, clock)
            .environmentObject(settings)
            .environmentObject(scheduler)
            .environmentObject(quran)
            .environmentObject(translations)
            .environmentObject(signatureStar)
            .environmentObject(listenPlayer)
            .environmentObject(navigator)
        }
    }
}

/// Reschedules prayer notifications when settings change and when the app becomes active.
private struct NotificationRefresh: ViewModifier {
    @ObservedObject var settings: AppSettings
    @ObservedObject var scheduler: NotificationScheduler
    @ObservedObject var location: LocationProvider
    let service: PrayerTimesService

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appClock) private var clock

    func body(content: Content) -> some View {
        content
            .onChange(of: settings.snapshot) { _, _ in
                reschedule()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    reschedule()
                }
            }
    }

    private func reschedule() {
        scheduler.reschedule(
            service: service.applying(method: settings.calculationMethod, asrRule: settings.asrRule),
            place: location.coordinate.map { Place.device($0) } ?? Place.makkahFallback,
            preferences: settings.alertPreferences,
            now: clock.now(),
            isPrivate: settings.privateReminders
        )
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
    /// The tab bar in the current skin, always visible: night ink in Mihrab, white in Iznik.
    /// Applied to the content inside each tab, where these modifiers take effect.
    func skinTabBar() -> some View {
        modifier(SkinTabBar())
    }
}

private struct SkinTabBar: ViewModifier {
    @Environment(\.fsSkin) private var skin

    func body(content: Content) -> some View {
        content
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarBackground(
                skin.isDark ? Color(hex: skin.palette.ground, opacity: 0.94) : skin.panel,
                for: .tabBar
            )
            .toolbarColorScheme(skin.isDark ? ColorScheme.dark : ColorScheme.light, for: .tabBar)
    }
}

/// The selected tab bar item takes the skin's accent: gold in Mihrab, cobalt in Iznik.
private struct SkinTabSelectionTint: ViewModifier {
    @Environment(\.fsSkin) private var skin

    func body(content: Content) -> some View {
        content.tint(skin.accent)
    }
}

/// Plan N2: turning on "New to Islam" also turns on the transliteration under each ayah.
/// Turning it off leaves the reading choices as they are.
private struct NewToIslamDefaults: ViewModifier {
    @ObservedObject var settings: AppSettings
    let translations: TranslationStore

    func body(content: Content) -> some View {
        content.onChange(of: settings.newToIslam) { _, isOn in
            if isOn {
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
