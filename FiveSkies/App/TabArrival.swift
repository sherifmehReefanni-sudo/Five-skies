import SwiftUI

/// Whether the tab a view belongs to has come to the front. False while it is away.
private struct TabHasArrivedKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var tabHasArrived: Bool {
        get { self[TabHasArrivedKey.self] }
        set { self[TabHasArrivedKey.self] = newValue }
    }
}

/// On each tab: stops ambient motion while the tab is not on screen (see `MotionPolicy`) and tells its
/// content when it comes back. The living background is one picture for all tabs and only moves its
/// camera, so the tab itself never fades; its words do the arriving (`arrivalRise`).
struct TabArrivalModifier: ViewModifier {
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var hasArrived = true

    // Written out because the private @State above would make the memberwise init private.
    init() {}

    func body(content: Content) -> some View {
        content
            .environment(\.tabHasArrived, hasArrived)
            .ambientMotionWhileOnScreen()
            .onDisappear {
                // Off screen by now, so this jump is never seen.
                if motionEnabled {
                    hasArrived = false
                }
            }
            .onAppear {
                hasArrived = true
            }
    }
}

/// The words of a tab rise softly into place while the camera moves to its picture. Does nothing the
/// first time a tab appears, and with motion off.
struct ArrivalRiseModifier: ViewModifier {
    static let delay: Double = 0.06
    static let duration: Double = 0.4
    static let distance: CGFloat = 18

    @Environment(\.tabHasArrived) private var hasArrived

    func body(content: Content) -> some View {
        content.riseIn(revealed: hasArrived, delay: Self.delay, distance: Self.distance, duration: Self.duration)
    }
}

extension View {
    /// See `TabArrivalModifier`.
    func tabArrival() -> some View {
        modifier(TabArrivalModifier())
    }

    /// See `ArrivalRiseModifier`. On what stands in front of the living background, never on the
    /// background itself.
    func arrivalRise() -> some View {
        modifier(ArrivalRiseModifier())
    }
}
