import SwiftUI

/// Shows the adhan player over the whole app when `AdhanAlarmRouter` asks for it: after a tap
/// on an adhan notification or on an alarm's Open button. Attach once at the root of the window,
/// below the environment objects, so the player can reach the recitation player.
struct AdhanPlaybackHost: ViewModifier {
    @ObservedObject private var router = AdhanAlarmRouter.shared

    // Written out because the private property above would make the memberwise init private.
    init() {
        // Safe to call again; the app also calls it at launch so a cold start tap is not missed.
        AdhanAlarmRouter.shared.install()
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $router.request) { request in
                AdhanPlayerView(request: request) {
                    router.close()
                }
            }
    }
}
