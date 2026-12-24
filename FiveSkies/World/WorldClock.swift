import SwiftUI

/// Tells the background which prayer period it is: at launch, at the moment the period changes, when the
/// app comes back, and when the settings or the place change. Applied once, at the root of the window.
struct WorldClock: ViewModifier {
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationProvider
    let service: PrayerTimesService

    @Environment(WorldCamera.self) private var camera
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    /// The moment the sky changes next.
    @State private var change: Date?

    init(settings: AppSettings, location: LocationProvider, service: PrayerTimesService) {
        _settings = ObservedObject(wrappedValue: settings)
        _location = ObservedObject(wrappedValue: location)
        self.service = service
    }

    func body(content: Content) -> some View {
        content
            .onAppear { refresh() }
            .onChange(of: settings.snapshot) { _, _ in refresh() }
            .onChange(of: location.coordinate) { _, _ in refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refresh() }
            }
            .task(id: change) {
                guard let change else { return }
                try? await Task.sleep(for: .seconds(max(1, change.timeIntervalSince(clock.now()) + 0.5)))
                guard !Task.isCancelled else { return }
                refresh()
            }
    }

    private func refresh() {
        let now = clock.now()
        guard let day = Self.day(settings: settings, location: location, service: service, now: now) else { return }
        let next = day.skyChange(after: now)
        if next != change { change = next }
        let phase = day.skyPhase(at: now)
        if phase != camera.phase { camera.phase = phase }
    }

    /// Also asked at launch, so the first frame already has the right sky and skin.
    static func day(settings: AppSettings, location: LocationProvider, service: PrayerTimesService, now: Date) -> PrayerDay? {
        service
            .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
            .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
            .applying(hijriAdjustment: settings.hijriAdjustment)
            .prayerDayOutcome(for: location.knownPlace ?? Place.makkahFallback, on: now).day
    }
}
