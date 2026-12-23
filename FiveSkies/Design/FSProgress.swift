import SwiftUI

// Marks that show something done or on the way: a check that draws itself, a ring that fills and a
// number that rolls. On an `FSHeroCard` they take the hero's colours by themselves.

private struct FSIsOnHeroKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside an `FSHeroCard`.
    var fsIsOnHero: Bool {
        get { self[FSIsOnHeroKey.self] }
        set { self[FSIsOnHeroKey.self] = newValue }
    }
}

/// The numbers behind the marks. Pure, so they are unit tested.
enum FSProgressRule {
    /// A share between 0 and 1, and 0 for anything that is not a number.
    static func share(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }

    /// "60 percent". Never says 100 before it is reached, nor 0 once something is done.
    static func spoken(_ value: Double) -> String {
        let share = FSProgressRule.share(value)
        var percent = Int((share * 100).rounded())
        if share < 1 { percent = min(99, percent) }
        if share > 0 { percent = max(1, percent) }
        return "\(percent) percent"
    }
}

/// A done mark. It draws its tick when `isOn` turns true; with motion off it fades. It is a picture
/// only: the button or row around it says the words and carries the selected trait.
struct FSCheck: View {
    let isOn: Bool
    private let size: CGFloat
    private let playsHaptic: Bool

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.fsIsOnHero) private var isOnHero

    /// `playsHaptic` gives the success tap when it turns on. Only for an act the person has just
    /// done, in a place where nothing else gives one.
    init(isOn: Bool, size: CGFloat = 26, playsHaptic: Bool = false) {
        self.isOn = isOn
        self.size = size
        self.playsHaptic = playsHaptic
    }

    var body: some View {
        let side = size * min(scale, 1.6)
        ZStack {
            Circle()
                .strokeBorder(isOnHero ? FSColor.heroSecondary : FSColor.secondary, lineWidth: 1.5)
                .opacity(isOn ? 0 : 1)
            Circle()
                .fill(isOnHero ? FSColor.heroMark : FSColor.success)
                .scaleEffect(motionEnabled && !isOn ? 0.6 : 1)
                .opacity(isOn ? 1 : 0)
            FSArt.Tick()
                .trim(from: 0, to: motionEnabled && !isOn ? 0 : 1)
                .stroke(
                    isOnHero ? FSColor.onHeroMark : FSColor.onSuccess,
                    style: StrokeStyle(lineWidth: side * 0.1, lineCap: .round, lineJoin: .round)
                )
                .opacity(isOn ? 1 : 0)
        }
        .frame(width: side, height: side)
        .animation(.easeOut(duration: motionEnabled ? 0.3 : 0.15), value: isOn)
        .sensoryFeedback(trigger: isOn) { old, new in
            playsHaptic && new && !old ? .success : nil
        }
        .accessibilityHidden(true)
    }
}

/// A ring that fills. `label` says what it counts, for VoiceOver; `center` is what stands inside,
/// most often an `FSRollingNumber`.
struct FSProgressRing<Center: View>: View {
    private let value: Double
    private let label: String
    private let size: CGFloat
    private let lineWidth: CGFloat
    private let center: Center

    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.fsIsOnHero) private var isOnHero

    init(
        value: Double,
        label: String,
        size: CGFloat = 64,
        lineWidth: CGFloat = 6,
        @ViewBuilder center: () -> Center
    ) {
        self.value = value
        self.label = label
        self.size = size
        self.lineWidth = lineWidth
        self.center = center()
    }

    var body: some View {
        let share = FSProgressRule.share(value)
        ZStack {
            Circle()
                .inset(by: lineWidth / 2)
                .stroke(isOnHero ? FSColor.heroLine : FSColor.emphasisFill, lineWidth: lineWidth)
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: share)
                .stroke(
                    isOnHero ? FSColor.heroMark : FSColor.success,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .opacity(share > 0 ? 1 : 0)
                .animation(motionEnabled ? .smooth(duration: 0.6) : nil, value: share)
            center
                .foregroundStyle(isOnHero ? FSColor.heroText : FSColor.text)
                // The ring keeps its size, so what is inside stops growing where it still fits.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: FSProgressRule.spoken(value)))
    }
}

extension FSProgressRing where Center == EmptyView {
    /// The ring alone.
    init(value: Double, label: String, size: CGFloat = 64, lineWidth: CGFloat = 6) {
        self.init(value: value, label: label, size: size, lineWidth: lineWidth) { EmptyView() }
    }
}

/// A whole number that rolls to its next value. Takes the font and colour around it.
struct FSRollingNumber: View {
    let value: Int

    @Environment(\.motionEnabled) private var motionEnabled

    init(_ value: Int) {
        self.value = value
    }

    var body: some View {
        Text(value, format: .number)
            .monospacedDigit()
            .contentTransition(motionEnabled ? ContentTransition.numericText(value: Double(value)) : ContentTransition.opacity)
            .animation(motionEnabled ? .snappy(duration: 0.35) : .easeOut(duration: 0.15), value: value)
    }
}

private struct FSSymbolSwap<Value: Equatable>: ViewModifier {
    let value: Value

    @Environment(\.motionEnabled) private var motionEnabled

    init(value: Value) {
        self.value = value
    }

    func body(content: Content) -> some View {
        content
            .contentTransition(motionEnabled ? ContentTransition.symbolEffect(.replace) : ContentTransition.opacity)
            .animation(.easeOut(duration: motionEnabled ? 0.25 : 0.15), value: value)
    }
}

extension View {
    /// On an `Image(systemName:)` that shows two states (play and pause, saved and not saved): one
    /// symbol turns into the other when `value` changes, instead of jumping.
    func fsSymbolSwap<Value: Equatable>(value: Value) -> some View {
        modifier(FSSymbolSwap(value: value))
    }
}

#if DEBUG
struct FSProgress_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 24) {
            FSCheck(isOn: false)
            FSCheck(isOn: true)
            FSProgressRing(value: 0.6, label: "Pages read today") {
                FSRollingNumber(12).font(.headline)
            }
        }
        .padding(40)
        .fsGround()
        .environment(\.fsSkin, .iznik)
    }
}
#endif
