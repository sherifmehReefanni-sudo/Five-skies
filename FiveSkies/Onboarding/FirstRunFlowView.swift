import CoreLocation
import SwiftUI
import UserNotifications

/// The first-run flow: welcome, location, alerts, done. Each page has its own sky and the
/// pages cross-fade (only while motion is on). Skip on every page ends the flow.
/// The welcome page asks one optional question, "What brings you here?", with three choices
/// (see `WelcomeIntent`). The first choice turns on the "New to Islam" setting (plan N1).
/// Permissions are asked only when the user taps the gold button on that page, and never
/// when `gate.requestsPermissions` is false (screenshot mode).
struct FirstRunFlowView: View {
    @ObservedObject var location: LocationProvider
    let gate: OnboardingGate
    let finish: () -> Void

    @State private var page: OnboardingPage = .welcome
    /// True between tapping "Allow location" and the user answering the system prompt.
    @State private var awaitsLocationAnswer = false
    /// True between tapping "Allow alerts" and the user answering the system prompt.
    @State private var awaitsAlertsAnswer = false
    /// The choice on the welcome page, or nil. In screenshot mode it lives only here.
    @State private var choice: WelcomeIntent?

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.motionEnabled) private var motionEnabled

    // The whole flow is drawn on a sky, so these stay fixed and light in both skins.
    private static let ink = OnboardingTone.ink
    private static let gold = OnboardingTone.gold
    private static let goldLight = OnboardingTone.goldLight

    // Written out because the private @State above would make the memberwise init private.
    init(location: LocationProvider, gate: OnboardingGate, finish: @escaping () -> Void) {
        _location = ObservedObject(wrappedValue: location)
        self.gate = gate
        self.finish = finish
    }

    var body: some View {
        ZStack {
            ZStack {
                OnboardingSky(phase: page.sky)
                    .id(page)
                    .transition(.opacity)
            }
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    skipButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                ZStack {
                    // Scrolls only when large text makes the page taller than the screen.
                    ScrollView {
                        VStack(spacing: 0) {
                            OnboardingPageText(page: page)
                                .padding(.horizontal, 28)
                                .padding(.top, 8)
                            if page == .welcome {
                                welcomeQuestion
                                    .padding(.horizontal, 24)
                                    .padding(.top, 16)
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .id(page)
                    .transition(.opacity)
                }
                FSGirihBand()
                    .stroke(Self.gold.opacity(0.5), lineWidth: 1)
                    .frame(height: 16)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .padding(.bottom, 14)
                OnboardingPageDots(current: page)
                    .padding(.bottom, 16)
                primaryButton
                    .padding(.horizontal, 24)
                secondaryButton
                    .padding(.top, 4)
                    .padding(.bottom, 8)
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(swipe)
        .sensoryFeedback(.selection, trigger: page)
        .sensoryFeedback(.selection, trigger: choice)
        .onChange(of: location.authorizationStatus) { _, status in
            guard awaitsLocationAnswer, status != .notDetermined else { return }
            awaitsLocationAnswer = false
            if page == .location {
                advance()
            }
        }
    }

    // MARK: - Controls

    /// One kind question with three choices. Answering is optional; the gold button moves on either way.
    private var welcomeQuestion: some View {
        VStack(spacing: 10) {
            Text(WelcomeIntent.question)
                .fsDisplayFont(size: 28, relativeTo: .title2)
                .foregroundStyle(FSColor.onSky)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: Color(hex: 0x071433, opacity: 0.5), radius: 8, y: 2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("welcomeQuestion")
            ForEach(WelcomeIntent.allCases) { intent in
                choiceButton(intent)
            }
            Text(WelcomeIntent.note)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.onSky.opacity(0.92))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: Color(hex: 0x071433, opacity: 0.6), radius: 6, y: 1)
                .padding(.top, 2)
        }
    }

    private func choiceButton(_ intent: WelcomeIntent) -> some View {
        let selected = choice == intent
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            choose(intent)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: intent.symbol)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Self.gold)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(intent.title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.onSky)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                ZStack {
                    Circle()
                        .strokeBorder(selected ? Self.gold : FSColor.onSky.opacity(0.6), lineWidth: 1.5)
                    if selected {
                        Circle()
                            .fill(Self.gold)
                            .padding(5)
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(shape.fill(Self.ink.opacity(selected ? 0.72 : 0.56)))
            .overlay(
                shape.strokeBorder(selected ? Self.gold : FSColor.onSky.opacity(0.3), lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier(intent.identifier)
    }

    /// Tapping a choice picks it; tapping it again clears it. Written to settings at once,
    /// except in screenshot mode, which leaves no trace.
    private func choose(_ intent: WelcomeIntent) {
        let picked: WelcomeIntent? = choice == intent ? nil : intent
        choice = picked
        guard gate.recordsCompletion else { return }
        WelcomeIntentStore().setIntent(picked)
        let newToIslam = picked?.turnsOnNewToIslam ?? false
        if settings.newToIslam != newToIslam {
            settings.newToIslam = newToIslam
        }
    }

    private var skipButton: some View {
        Button(action: finish) {
            Text("Skip")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.onSky)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Capsule().fill(Self.ink.opacity(0.45)))
                .overlay(Capsule().strokeBorder(FSColor.onSky.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityHint(Text("Closes the introduction and opens Today"))
        .accessibilityIdentifier("onboardingSkip")
    }

    private var primaryButton: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button(action: primaryTapped) {
            Text(primaryTitle)
                .font(.headline.weight(.heavy))
                .foregroundStyle(Self.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(
                    shape.fill(
                        LinearGradient(
                            colors: [Self.goldLight, Self.gold],
                            startPoint: UnitPoint(x: 0.33, y: 0),
                            endPoint: UnitPoint(x: 0.67, y: 1)
                        )
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [FSColor.onSky, FSColor.onSky.opacity(0.7)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color(hex: 0xFBC56A, opacity: 0.45), radius: 15, y: 10)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityIdentifier(page.primaryIdentifier)
    }

    /// "Not now" on the pages that ask for something. The space is kept on the other pages
    /// so the gold button stays in the same place.
    private var secondaryButton: some View {
        let title = page.secondaryTitle
        return Button {
            advance()
        } label: {
            Text(title ?? "Not now")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.onSky.opacity(0.92))
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .opacity(title == nil ? 0 : 1)
        .disabled(title == nil)
        .accessibilityHidden(title == nil)
        .accessibilityIdentifier("onboardingNotNow")
    }

    private var primaryTitle: String {
        // Once location is decided there is nothing to ask, so the button just moves on.
        if page == .location, gate.requestsPermissions, location.authorizationStatus != .notDetermined {
            return "Continue"
        }
        return page.primaryTitle
    }

    /// Swipe left for the next page, right for the one before. Never asks for a permission.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 60, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                if dx < 0, let next = page.next {
                    go(to: next)
                } else if dx > 0, let previous = page.previous {
                    go(to: previous)
                }
            }
    }

    // MARK: - Actions

    private func primaryTapped() {
        switch page {
        case .welcome:
            advance()
        case .location:
            allowLocation()
        case .alerts:
            allowAlerts()
        case .done:
            finish()
        }
    }

    /// Asks through the shared LocationProvider, then moves on once the user answers.
    private func allowLocation() {
        guard gate.requestsPermissions,
              !awaitsLocationAnswer,
              location.authorizationStatus == .notDetermined else {
            advance()
            return
        }
        awaitsLocationAnswer = true
        location.requestAgain()
    }

    /// Asks for alert and sound permission, then moves on once the user answers.
    private func allowAlerts() {
        guard gate.requestsPermissions else {
            advance()
            return
        }
        guard !awaitsAlertsAnswer else { return }
        awaitsAlertsAnswer = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            DispatchQueue.main.async {
                self.awaitsAlertsAnswer = false
                if self.page == .alerts {
                    self.advance()
                }
            }
        }
    }

    private func advance() {
        guard let next = page.next else {
            finish()
            return
        }
        go(to: next)
    }

    private func go(to target: OnboardingPage) {
        awaitsLocationAnswer = false
        withAnimation(motionEnabled ? .easeInOut(duration: 0.7) : nil) {
            page = target
        }
    }
}

/// The fixed colours of the flow. It is always drawn on a sky, so they do not follow the skin.
private enum OnboardingTone {
    static let ink = Color(hex: 0x120B1F)
    static let gold = Color(hex: 0xFBC56A)
    static let goldLight = Color(hex: 0xFFF1C9)
    static let shadow = Color(hex: 0x071433)
}

/// The sky behind one page, with soft darkening at the top for the words and at the
/// bottom for the buttons.
private struct OnboardingSky: View {
    let phase: Prayer

    var body: some View {
        ZStack {
            SkyView(phase: phase, showsCelestial: true)
            SkyLegibilityScrim(phase: phase)
            LinearGradient(
                stops: [
                    Gradient.Stop(color: Color(hex: 0x061230, opacity: 0.34), location: 0),
                    Gradient.Stop(color: Color(hex: 0x061230, opacity: 0.12), location: 0.45),
                    Gradient.Stop(color: Color(hex: 0x120B1F, opacity: 0.14), location: 0.6),
                    Gradient.Stop(color: Color(hex: 0x120B1F, opacity: 0.6), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The round mark at the top of a page: a 16 fold rosette in thin gold with a small sign inside.
/// The rosette turns once every two minutes while ambient motion is on.
private struct OnboardingEmblem: View {
    let page: OnboardingPage

    @Environment(\.ambientMotionEnabled) private var animates

    private var size: CGFloat {
        page == .welcome ? 64 : 112
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            Gradient.Stop(color: OnboardingTone.gold.opacity(0.3), location: 0),
                            Gradient.Stop(color: OnboardingTone.gold.opacity(0), location: 1)
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: size * 0.7
                    )
                )
                .frame(width: size * 1.4, height: size * 1.4)
            TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !animates)) { context in
                let turn = animates
                    ? 360 * MotionWave.fraction(context.date.timeIntervalSinceReferenceDate / 120)
                    : 0
                FSRosette16(ring: 0)
                    .stroke(OnboardingTone.gold.opacity(0.85), lineWidth: 1)
                    .rotationEffect(.degrees(turn))
            }
            .frame(width: size, height: size)
            Circle()
                .fill(OnboardingTone.ink.opacity(0.55))
                .frame(width: size * 0.44, height: size * 0.44)
            sign
        }
        .frame(height: size * 1.1)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var sign: some View {
        switch page {
        case .welcome:
            FSCrescent()
                .fill(OnboardingTone.goldLight)
                .frame(width: size * 0.24, height: size * 0.24)
        case .done:
            ZStack {
                FSLanternGlass().fill(OnboardingTone.gold.opacity(0.35))
                FSLantern().stroke(OnboardingTone.goldLight, lineWidth: 1)
            }
            .frame(width: size * 0.16, height: size * 0.34)
        case .location, .alerts:
            Image(systemName: page.symbol)
                .font(.system(size: size * 0.18, weight: .bold))
                .foregroundStyle(OnboardingTone.goldLight)
        }
    }
}

/// The emblem, title in the display font and short message of one page. The last page sits
/// on a framed card.
private struct OnboardingPageText: View {
    let page: OnboardingPage

    var body: some View {
        if page == .done {
            words
                .padding(.horizontal, 20)
                .padding(.top, 26)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(OnboardingTone.ink.opacity(0.5))
                )
                .overlay(
                    FSDoubleFrame(gap: 5, cornerRadius: 28)
                        .stroke(OnboardingTone.gold.opacity(0.7), lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                )
                .overlay(alignment: .top) {
                    FSScallopEdge(lobeWidth: 20, tiers: 2)
                        .stroke(OnboardingTone.gold.opacity(0.5), lineWidth: 1)
                        .frame(height: 14)
                        .padding(.horizontal, 30)
                        .padding(.top, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .padding(.top, 12)
        } else {
            words
        }
    }

    private var words: some View {
        VStack(spacing: 12) {
            OnboardingEmblem(page: page)
            Text(page.title)
                .fsDisplayFont(size: page == .welcome ? 34 : 40, relativeTo: .largeTitle)
                .foregroundStyle(FSColor.onSky)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
                .shadow(color: OnboardingTone.shadow.opacity(0.5), radius: 16, y: 6)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(page.titleIdentifier)
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            OnboardingTone.gold.opacity(0),
                            OnboardingTone.gold.opacity(0.9),
                            OnboardingTone.gold.opacity(0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 120, height: 1)
                .accessibilityHidden(true)
            Text(page.message)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.onSky.opacity(0.95))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: OnboardingTone.shadow.opacity(0.6), radius: 7, y: 2)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Four dots, the current one a wider gold bar.
private struct OnboardingPageDots: View {
    let current: OnboardingPage

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingPage.allCases) { page in
                Capsule()
                    .fill(page == current ? OnboardingTone.gold : FSColor.onSky.opacity(0.45))
                    .frame(width: page == current ? 24 : 8, height: 8)
            }
        }
        .animation(motionEnabled ? .easeInOut(duration: 0.4) : nil, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Page \(current.number) of \(OnboardingPage.allCases.count)"))
        .accessibilityIdentifier("onboardingDots")
    }
}

/// Presents the first-run flow over the app at launch when the gate says so, and records
/// it as completed when the user finishes or skips.
struct FirstRunFlowModifier: ViewModifier {
    let location: LocationProvider
    let defaults: UserDefaults
    let onFinish: () -> Void

    @State private var gate: OnboardingGate
    @State private var isPresented: Bool

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.motionEnabled) private var motionEnabled

    init(
        location: LocationProvider,
        gate: OnboardingGate = .live(),
        defaults: UserDefaults = .standard,
        onFinish: @escaping () -> Void
    ) {
        self.location = location
        self.defaults = defaults
        self.onFinish = onFinish
        _gate = State(initialValue: gate)
        _isPresented = State(initialValue: gate.shouldShow)
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isPresented) {
                FirstRunFlowView(location: location, gate: gate, finish: finish)
                    .environmentObject(settings)
            }
    }

    private func finish() {
        guard isPresented else { return }
        if gate.recordsCompletion {
            OnboardingGate.markCompleted(in: defaults)
        }
        var transaction = Transaction()
        transaction.disablesAnimations = !motionEnabled
        withTransaction(transaction) {
            isPresented = false
        }
        onFinish()
    }
}

extension View {
    /// Shows the first-run flow once, at launch. `onFinish` runs when it is finished or skipped.
    func firstRunFlow(location: LocationProvider, onFinish: @escaping () -> Void = {}) -> some View {
        modifier(FirstRunFlowModifier(location: location, onFinish: onFinish))
    }
}
