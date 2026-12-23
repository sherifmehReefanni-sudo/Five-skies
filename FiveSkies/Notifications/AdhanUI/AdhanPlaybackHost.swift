import SwiftUI

/// Acts on what `AdhanAlarmRouter` asks for after a tap on an alert or on an alarm's Open button:
/// shows the adhan player over the whole app, or brings a tab forward. Attach once at the root of
/// the window, below the environment objects: it uses the navigator, and the player the
/// recitation player.
struct AdhanPlaybackHost: ViewModifier {
    @ObservedObject private var router = AdhanAlarmRouter.shared
    @EnvironmentObject private var navigator: QuranNavigator

    // Written out because the private property above would make the memberwise init private.
    init() {
        // Safe to call again; the app also calls it at launch so a cold start tap is not missed.
        AdhanAlarmRouter.shared.install()
    }

    func body(content: Content) -> some View {
        content
            // The app's sky rests under the player.
            .ambientMotionPaused(router.request != nil)
            // `initial`: on a cold launch the tap can arrive before this view exists.
            .onChange(of: router.tab, initial: true) { _, tab in
                guard let tab else { return }
                // Also closes Qibla, which would otherwise stay on top of Today.
                navigator.show(AppRoute(tab: tab))
                router.tab = nil
            }
            .fullScreenCover(item: $router.request) { request in
                AdhanPlayerView(request: request) {
                    router.close()
                }
            }
    }
}
