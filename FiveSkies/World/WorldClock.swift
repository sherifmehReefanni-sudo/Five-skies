import SwiftUI

/// Tells the background which prayer period it is: at launch, twice a minute, when the app comes
/// back, and when the settings or the place change. Applied once, at the root of the window.
struct WorldClock: ViewModifier {
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationProvider
    let service: PrayerTimesService

    @Environment(WorldCamera.self) private var camera
    @Environment(\.appClock) private var clock
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { refresh() }
            .onChange(of: settings.snapshot) { _, _ in refresh() }
            .onChange(of: location.coordinate) { _, _ in refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refresh() }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    refresh()
                }
            }
    }

    private func refresh() {
        let place = location.knownPlace ?? Place.makkahFallback
        let day = service
            .applying(method: settings.calculationMethod, asrRule: settings.asrRule)
            .applying(highLatitude: settings.highLatitude, polarFallback: settings.polarFallback)
            .applying(hijriAdjustment: settings.hijriAdjustment)
            .prayerDayOutcome(for: place, on: clock.now()).day
        guard let phase = day?.skyPhase(at: clock.now()), phase != camera.phase else { return }
        camera.phase = phase
    }
}
