import Combine
import SwiftUI

// The one motion policy of the app. Every other file uses only these:
//
// 1. `\.motionEnabled`: one shot motion (entrances, taps, value changes). Off with Reduce Motion.
// 2. `\.ambientMotionEnabled`: is continuous motion allowed right here, right now? Off with
//    Reduce Motion, in Low Power Mode, while the scene is not active, and off screen.
// 3. `AmbientTimeline`: draws a view again and again only while ambient motion is allowed.
//    Use it instead of a bare `TimelineView(.animation)`, with a pace from `AmbientPace`.
// 4. `.ambientMotionWhileOnScreen(inScrollView:)`: stops ambient motion below it once the view is gone
//    or scrolled away. Tabs already do this for their whole content (`tabArrival`).
// 5. `.ambientMotionPaused(_:)`: stops it for a reason of the screen's own, such as a cover on top.

/// The rules, kept pure so they are unit tested.
/// Motion is on only when the system Reduce Motion setting is off and the app is not in the
/// fixed phase screenshot mode. `-FSAnimate` turns motion back on in the fixed phase mode,
/// so UI tests can capture it. Without it, `-FSFixedPhase` frames stay still and deterministic.
enum MotionPolicy {
    static let animateArgument = "-FSAnimate"

    static func isEnabled(reduceMotion: Bool, isFixedPhase: Bool, forcesAnimation: Bool) -> Bool {
        guard !reduceMotion else { return false }
        return !isFixedPhase || forcesAnimation
    }

    /// Continuous motion needs motion itself, the app in front, and Low Power Mode off.
    static func allowsAmbient(motionEnabled: Bool, isSceneActive: Bool, isLowPower: Bool) -> Bool {
        motionEnabled && isSceneActive && !isLowPower
    }

    /// Whether `-FSAnimate` is among the launch arguments.
    static func forcesAnimation(processInfo: ProcessInfo = .processInfo) -> Bool {
        processInfo.arguments.contains(animateArgument)
    }
}

private struct MotionEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

private struct AmbientMotionEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// One shot motion such as entrances, tap feedback and value changes.
    var motionEnabled: Bool {
        get { self[MotionEnabledKey.self] }
        set { self[MotionEnabledKey.self] = newValue }
    }

    /// Whether continuous motion, such as the living sky, is allowed here and now.
    var ambientMotionEnabled: Bool {
        get { self[AmbientMotionEnabledKey.self] }
        set { self[AmbientMotionEnabledKey.self] = newValue }
    }
}

/// Follows the iPhone's Low Power Mode while the app runs. The system may post the change on any
/// thread, so the value is always published on the main one.
final class LowPowerMonitor: ObservableObject {
    static let shared = LowPowerMonitor()

    @Published private(set) var isOn: Bool
    private var observer: AnyCancellable?

    init(
        center: NotificationCenter = .default,
        read: @escaping () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled }
    ) {
        isOn = read()
        observer = center.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                let now = read()
                if now != self.isOn {
                    self.isOn = now
                }
            }
    }
}

/// Sets both motion values for everything below it. Applied once, at the root of the window.
struct MotionEnvironment: ViewModifier {
    let isFixedPhase: Bool
    let forcesAnimation: Bool

    @ObservedObject private var power: LowPowerMonitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(isFixedPhase: Bool, forcesAnimation: Bool, power: LowPowerMonitor = .shared) {
        self.isFixedPhase = isFixedPhase
        self.forcesAnimation = forcesAnimation
        _power = ObservedObject(wrappedValue: power)
    }

    func body(content: Content) -> some View {
        let enabled = MotionPolicy.isEnabled(
            reduceMotion: reduceMotion,
            isFixedPhase: isFixedPhase,
            forcesAnimation: forcesAnimation
        )
        return content
            .environment(\.motionEnabled, enabled)
            .environment(\.ambientMotionEnabled, MotionPolicy.allowsAmbient(
                motionEnabled: enabled,
                isSceneActive: scenePhase == .active,
                isLowPower: power.isOn
            ))
    }
}

/// How often continuous motion is redrawn, in seconds. Everything here moves so slowly that more
/// frames would look the same and cost battery.
enum AmbientPace {
    /// Slow fades and slow turns: twinkling stars, breathing light, rosettes.
    static let calm: Double = 1.0 / 10.0
    /// Things that slide across the sky: haze and clouds.
    static let drift: Double = 1.0 / 15.0
    /// The short shooting stars, which do move fast.
    static let streak: Double = 1.0 / 30.0
}

/// Redraws `content` at a set pace while ambient motion is allowed, and not at all otherwise.
/// `content` gets the time in seconds, or nil when the picture should be at rest. When motion stops
/// part way (a sheet, Control Centre, Low Power Mode) the last moment is kept, so nothing jumps.
/// Keep still parts outside this view, or make them small view structs: those are not drawn again.
struct AmbientTimeline<Content: View>: View {
    private let pace: Double
    private let content: (Double?) -> Content

    @Environment(\.ambientMotionEnabled) private var animates
    @State private var moment = AmbientMoment()

    init(every pace: Double = AmbientPace.calm, @ViewBuilder content: @escaping (Double?) -> Content) {
        self.pace = pace
        self.content = content
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: pace, paused: !animates)) { context in
            content(moment.time(at: context.date, animates: animates))
        }
    }
}

/// Remembers the last moment an `AmbientTimeline` drew.
final class AmbientMoment {
    private var last: Double?

    /// The time to draw: now while animating, afterwards the moment it stopped, and nil if it never ran.
    func time(at date: Date, animates: Bool) -> Double? {
        if animates {
            last = date.timeIntervalSinceReferenceDate
        }
        return last
    }
}

/// See `ambientMotionWhileOnScreen(inScrollView:)`.
private struct AmbientOnScreenModifier: ViewModifier {
    let inScrollView: Bool

    @State private var isPresent = true
    @State private var isInView = true

    // Written out because the private @State above would make the memberwise init private.
    init(inScrollView: Bool) {
        self.inScrollView = inScrollView
    }

    func body(content: Content) -> some View {
        tracked(content.ambientMotionPaused(!(isPresent && isInView)))
            .onAppear {
                isPresent = true
            }
            .onDisappear {
                isPresent = false
            }
    }

    @ViewBuilder
    private func tracked<Tracked: View>(_ view: Tracked) -> some View {
        if inScrollView {
            view.onScrollVisibilityChange(threshold: 0.02) { visible in
                isInView = visible
            }
        } else {
            view
        }
    }
}

extension View {
    /// Stops ambient motion below this view when it leaves the screen. Pass `inScrollView` for a view
    /// that scrolls, so it also stops once it is scrolled out of sight.
    func ambientMotionWhileOnScreen(inScrollView: Bool = false) -> some View {
        modifier(AmbientOnScreenModifier(inScrollView: inScrollView))
    }

    /// Stops ambient motion below this view while `paused` is true. It can only turn motion off.
    func ambientMotionPaused(_ paused: Bool) -> some View {
        transformEnvironment(\.ambientMotionEnabled) { allowed in
            if paused {
                allowed = false
            }
        }
    }
}

/// Small pure helpers for time driven motion. Time is seconds from a TimelineView date.
enum MotionWave {
    /// Eases from 0 up to 1 and back over `period` seconds; 0 at whole periods.
    static func breath(_ time: Double, period: Double, offset: Double = 0) -> Double {
        0.5 - 0.5 * cos(2 * Double.pi * (time / period + offset))
    }

    /// The fractional part of `value`, in 0..<1.
    static func fraction(_ value: Double) -> Double {
        value - floor(value)
    }

    /// A stable pseudo random number in 0..<1 for an index, so nothing random happens at render time.
    static func hash(_ index: Int, salt: Double = 0) -> Double {
        fraction(sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453)
    }
}

/// A one time pulse: animate `progress` from one whole number to the next and the view swells
/// slightly and fades in and out. At any whole number it is invisible and at its normal size.
struct PulseEffect: ViewModifier, Animatable {
    var progress: Double
    var growth: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let bump = sin(Double.pi * MotionWave.fraction(progress))
        return content
            .scaleEffect(1 + growth * CGFloat(bump))
            .opacity(bump)
    }
}

/// Fades and rises a view into place once `revealed` turns true.
/// With motion off it is always shown in place.
struct RiseInModifier: ViewModifier {
    let revealed: Bool
    let delay: Double
    let distance: CGFloat
    let duration: Double

    @Environment(\.motionEnabled) private var motionEnabled

    func body(content: Content) -> some View {
        let shown = revealed || !motionEnabled
        return content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : distance)
            .animation(motionEnabled ? .easeOut(duration: duration).delay(delay) : nil, value: shown)
    }
}

extension View {
    func riseIn(revealed: Bool, delay: Double, distance: CGFloat = 14, duration: Double = 0.5) -> some View {
        modifier(RiseInModifier(revealed: revealed, delay: delay, distance: distance, duration: duration))
    }
}

/// A button style that shrinks the label a little while pressed and springs back.
struct PressScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        PressScaleLabel(label: configuration.label, isPressed: configuration.isPressed, pressedScale: pressedScale)
    }
}

struct PressScaleLabel<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let pressedScale: CGFloat

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        label
            .scaleEffect(motionEnabled && isPressed ? pressedScale : 1)
            .animation(motionEnabled ? .spring(response: 0.3, dampingFraction: 0.6) : nil, value: isPressed)
    }
}
