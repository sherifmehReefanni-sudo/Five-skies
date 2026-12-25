import CoreLocation
import SwiftUI
import UIKit
import UserNotifications

/// How the welcome ends, step by step. See `FirstRunFlowModifier`.
enum WelcomeExit {
    /// The person finished or skipped.
    case decided
    /// The welcome stands on the very picture Today has, and still covers it.
    case arrived
    /// Nothing of the welcome is seen any more.
    case gone
}

/// The first-run flow: welcome, location, alerts, done. One camera move through a day: each page stands
/// on another prayer's sky, with the next one waiting at the foot under the button. At the end the sky
/// opens into Today's own, so Today is simply there. Skip on every page goes there at once.
/// The welcome page asks one optional question, "What brings you here?", with three choices
/// (see `WelcomeIntent`). The first choice turns on the "New to Islam" setting (plan N1).
/// Permissions are asked only when the user taps the button for it, and never
/// when `gate.requestsPermissions` is false (screenshot mode).
struct FirstRunFlowView: View {
    @ObservedObject var location: LocationProvider
    let gate: OnboardingGate
    let onExit: (WelcomeExit) -> Void

    @State private var page: OnboardingPage = .welcome
    /// True between tapping "Allow location" and the user answering the system prompt.
    @State private var awaitsLocationAnswer = false
    /// True between tapping "Allow alerts" and the user answering the system prompt.
    @State private var awaitsAlertsAnswer = false
    /// The choice on the welcome page, or nil. In screenshot mode it lives only here.
    @State private var choice: WelcomeIntent?
    /// The practice star on the last page. Never stored.
    @State private var hasPractised = false

    /// The first sun has risen.
    @State private var hasRisen = false
    /// On the way to Today: the words are gone.
    @State private var isLeaving = false
    @State private var isGone = false
    @State private var wordHeights: [OnboardingPage: Double] = [:]
    @State private var barHeight: Double = 52
    @State private var footHeight: Double = 92
    @State private var screen = WelcomeScreen()

    /// Its own camera: the pages behind keep theirs, and Today is already framed when this ends.
    @State private var camera = WorldCamera(phase: .fajr)
    @State private var sparks = WorldSparks()
    /// The camera of the app, from around this cover.
    @Environment(WorldCamera.self) private var home

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.motionEnabled) private var motionEnabled
    @AccessibilityFocusState private var focusedTitle: OnboardingPage?

    // Written out because the private @State above would make the memberwise init private.
    init(location: LocationProvider, gate: OnboardingGate, onExit: @escaping (WelcomeExit) -> Void) {
        _location = ObservedObject(wrappedValue: location)
        self.gate = gate
        self.onExit = onExit
    }

    /// What the picture is framed from. A change of any of it moves the camera.
    private struct Framing: Equatable {
        let page: OnboardingPage
        let wordHeight: Double?
        let bar: Double
        let foot: Double
        let isUp: Bool
        /// Today's own picture, on the way there.
        let home: WorldNumbers?

        func shot(on stage: WorldStage) -> WorldShot {
            if let home { return WorldShot(numbers: home) }
            let footTop = stage.height - stage.bottomInset - foot
            let words = wordHeight.map { stage.topInset + bar + $0 } ?? stage.height / 2
            return StandingSky(
                prayer: page.sky, wordsBottom: min(words, footTop), footTop: footTop, isUp: isUp
            ).shot(on: stage)
        }
    }

    private var framing: Framing {
        Framing(
            page: page, wordHeight: wordHeights[page], bar: barHeight, foot: footHeight,
            isUp: hasRisen || !motionEnabled, home: isLeaving ? todaysPicture : nil)
    }

    /// Where the camera of the app stands, or nil as long as no page has framed it.
    private var todaysPicture: WorldNumbers? {
        let numbers = home.rest
        return numbers[WorldNumbers.bandHeight(0)] > 0 ? numbers : nil
    }

    var body: some View {
        let picture = framing
        ZStack {
            WorldBackdrop()
            VStack(spacing: 0) {
                bar
                ZStack {
                    words(on: page)
                        .id(page)
                        .transition(wordsTransition)
                }
                .frame(maxHeight: .infinity)
                foot
            }
            .opacity(isLeaving ? 0 : 1)
            .worldPage(.other("welcome"), value: picture) { stage in
                picture.shot(on: stage)
            }
        }
        .overlay { WorldSparksLayer() }
        .opacity(isGone ? 0 : 1)
        .onGeometryChange(for: WelcomeScreen.self) { proxy in
            WelcomeScreen(
                topInset: Double(proxy.safeAreaInsets.top),
                height: Double(proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom))
        } action: { now in
            screen = now
        }
        .environment(camera)
        .environment(sparks)
        .fsLightStatusBar()
        // Today shows through while the welcome fades away over it.
        .presentationBackground(.clear)
        .contentShape(Rectangle())
        .simultaneousGesture(swipe)
        .allowsHitTesting(!isLeaving)
        .sensoryFeedback(.selection, trigger: page)
        .sensoryFeedback(.selection, trigger: choice)
        .onAppear { hasRisen = true }
        .onChange(of: location.authorizationStatus) { _, status in
            guard awaitsLocationAnswer, status != .notDetermined else { return }
            awaitsLocationAnswer = false
            if page == .location {
                advance()
            }
        }
    }

    // MARK: - Words

    /// The old words fade while the next horizon rises over them; the new ones come up with it.
    private var wordsTransition: AnyTransition {
        guard motionEnabled else { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.4).delay(0.12)),
            removal: .opacity.animation(.easeOut(duration: 0.16)))
    }

    private func words(on page: OnboardingPage) -> some View {
        // Scrolls only when large text makes the page taller than the screen.
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(page.title)
                    .fsDisplayFont(size: screen.isCompact ? 42 : 52, relativeTo: .largeTitle)
                    .fsCloseLines()
                    .fsSkyText(shadow: 0.35, radius: 10, y: 3)
                    // A long word has to fit the width.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(page.titleIdentifier)
                    .accessibilityFocused($focusedTitle, equals: page)
                Text(page.message)
                    .font(.body)
                    .fsSkyText(shadow: 0.6, radius: 5, y: 1)
                    .padding(.top, 14)
                if page == .welcome {
                    welcomeQuestion
                        .padding(.top, screen.isCompact ? 14 : 22)
                } else if page == .done {
                    PracticeMark(isDone: $hasPractised)
                        .padding(.top, 28)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 6)
            .onGeometryChange(for: Double.self) { proxy in
                Double(proxy.size.height)
            } action: { height in
                wordHeights[page] = height.rounded(.up)
            }
            // Room to scroll the last line clear of the horizon.
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .ridesSky(of: page.sky, topInset: screen.topInset)
    }

    /// One kind question with three choices. Answering is optional; the button moves on either way.
    private var welcomeQuestion: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(WelcomeIntent.question)
                .fsDisplayFont(size: 26, relativeTo: .title2)
                .fsCloseLines()
                .fsSkyText(shadow: 0.5, radius: 6, y: 2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("welcomeQuestion")
                .padding(.bottom, 2)
            ForEach(WelcomeIntent.allCases) { intent in
                WelcomeChoiceRow(intent: intent, isChosen: choice == intent) {
                    choose(intent)
                }
            }
            Text(WelcomeIntent.note)
                .font(.footnote)
                .fsSkyText(shadow: 0.6, radius: 5, y: 1)
                .padding(.top, 4)
        }
    }

    /// Tapping a choice picks it; tapping it again clears it. Written to settings at once,
    /// except in screenshot mode, which leaves no trace.
    private func choose(_ intent: WelcomeIntent) {
        let picked: WelcomeIntent? = choice == intent ? nil : intent
        withAnimation(motionEnabled ? .spring(response: 0.35, dampingFraction: 0.8) : nil) {
            choice = picked
        }
        guard gate.recordsCompletion else { return }
        WelcomeIntentStore().setIntent(picked)
        let newToIslam = picked?.turnsOnNewToIslam ?? false
        if settings.newToIslam != newToIslam {
            settings.newToIslam = newToIslam
        }
    }

    // MARK: - Controls

    private var bar: some View {
        HStack {
            OnboardingPageDots(current: page)
            Spacer(minLength: 12)
            Button(action: leave) {
                Text("Skip")
                    .font(.body.weight(.semibold))
                    .fsSkyText(shadow: 0.4, radius: 5, y: 1)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityHint(Text("Closes the introduction and opens Today"))
            .accessibilityIdentifier("onboardingSkip")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .onGeometryChange(for: Double.self) { proxy in
            Double(proxy.size.height)
        } action: { height in
            barHeight = height.rounded(.up)
        }
    }

    /// In the colours of the sky it stands on, which is the next one.
    private var foot: some View {
        let sky = WorldSky.of(StandingSky.next(after: page.sky))
        let quiet = TodayLook.quietButton(on: sky)
        return StandingSkyFoot(measured: { footHeight = $0 }) {
            Button(action: primaryTapped) {
                Text(primaryTitle)
            }
            .buttonStyle(WorldButtonStyle(fill: Color(hex: sky.button), ink: Color(hex: sky.onButton), isWide: true))
            .accessibilityIdentifier(page.primaryIdentifier)
            // "Not now" on the pages that ask for something.
            if let title = page.secondaryTitle {
                Button(action: advance) {
                    Text(title)
                }
                .buttonStyle(WorldButtonStyle(fill: Color(hex: quiet.color, opacity: quiet.opacity), ink: Color(hex: sky.ink)))
                .accessibilityIdentifier("onboardingNotNow")
            }
        }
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
            leave()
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
            leave()
            return
        }
        go(to: next)
    }

    private func go(to target: OnboardingPage) {
        guard !isLeaving else { return }
        awaitsLocationAnswer = false
        withAnimation(motionEnabled ? .easeInOut(duration: 0.5) : nil) {
            page = target
        }
        guard UIAccessibility.isVoiceOverRunning else { return }
        Task { @MainActor in
            // The button stays where it is, so VoiceOver would not notice the new page.
            try? await Task.sleep(for: .seconds(0.6))
            focusedTitle = target
        }
    }

    /// The words go, the sky opens into the five horizons of Today, Today is made ready behind it, and
    /// the welcome fades over the same picture. With motion off it is closed at once.
    private func leave() {
        guard !isLeaving else { return }
        onExit(.decided)
        guard motionEnabled else {
            isLeaving = true
            onExit(.arrived)
            onExit(.gone)
            return
        }
        sparks.clear()
        withAnimation(.easeOut(duration: 0.2)) {
            isLeaving = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            onExit(.arrived)
            // Today frames its picture again with what the welcome has learned; the camera follows.
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(.easeInOut(duration: 0.35)) {
                isGone = true
            }
            try? await Task.sleep(for: .seconds(0.4))
            onExit(.gone)
        }
    }
}

/// The screen the welcome stands on.
private struct WelcomeScreen: Equatable {
    var topInset: Double = 59
    var height: Double = 852

    /// An iPhone without the tall screen.
    var isCompact: Bool { TodayLook.isCompact(height) }
}

/// One answer: a soft row on the sky that turns white when it is chosen, with a star that fills.
private struct WelcomeChoiceRow: View {
    let intent: WelcomeIntent
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        let sky = WorldSky.of(OnboardingPage.welcome.sky)
        let quiet = TodayLook.quietButton(on: sky)
        let fill = isChosen ? Color(hex: sky.button) : Color(hex: quiet.color, opacity: quiet.opacity)
        let ink = Color(hex: isChosen ? sky.onButton : sky.ink)
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: intent.symbol)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 26)
                    .accessibilityHidden(true)
                Text(intent.title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                ZStack {
                    WorldStar()
                        .fill(ink)
                        .opacity(isChosen ? 1 : 0)
                    WorldStar()
                        .stroke(ink, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                    if isChosen {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(fill)
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }
            .foregroundStyle(ink)
            .padding(.leading, 16)
            .padding(.trailing, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(fill, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isChosen ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier(intent.identifier)
    }
}

/// Marking a prayer, tried once by hand: tap the star and its light flies into the day's tile, as on
/// Today. Only on the screen: nothing is stored, and the page goes on without it.
private struct PracticeMark: View {
    @Binding var isDone: Bool

    /// The stars have reached the tile.
    @State private var isLit: Bool
    @State private var spots = TodaySpots()
    @Environment(WorldSparks.self) private var sparks
    @Environment(\.motionEnabled) private var motionEnabled

    private static let prayer = OnboardingPage.done.sky

    init(isDone: Binding<Bool>) {
        _isDone = isDone
        _isLit = State(initialValue: isDone.wrappedValue)
    }

    var body: some View {
        let sky = WorldSky.of(Self.prayer)
        FSAdaptiveStack(spacing: 16) {
            WorldTile(done: isLit ? [Self.prayer] : [], lineWidth: 1.6)
                .frame(width: 84, height: 84)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .global)
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { place in
                    spots.tile = place
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.prayer.displayName)
                    .fsDisplayFont(size: 28, relativeTo: .title)
                    .fsCloseLines()
                    .fsSkyText(shadow: 0.35, radius: 6, y: 2)
                Text(isDone ? OnboardingPractice.after : OnboardingPractice.before)
                    .font(.subheadline)
                    .fsSkyText(shadow: 0.6, radius: 5, y: 1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboardingPracticeLine")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: practise) {
                TodayStar(isDone: isDone, ink: Color(hex: sky.ink), tick: Color(hex: sky.onInk))
            }
            .buttonStyle(PressScaleButtonStyle(pressedScale: 0.85))
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .global)
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { place in
                spots.stars[Self.prayer] = place
            }
            .accessibilityLabel(Text(isDone ? OnboardingPractice.unmarkLabel : OnboardingPractice.markLabel))
            .accessibilityIdentifier("onboardingPractice")
        }
        .sensoryFeedback(trigger: isDone) { _, now in
            now ? SensoryFeedback.success : SensoryFeedback.impact(weight: .light)
        }
    }

    private func practise() {
        guard !isDone else {
            isDone = false
            withAnimation(motionEnabled ? .easeOut(duration: 0.25) : nil) { isLit = false }
            return
        }
        isDone = true
        let color = Color(hex: WorldSky.of(Self.prayer).tile)
        var wait: Double = 0
        if let star = spots.stars[Self.prayer], let tile = spots.tile {
            sparks.burst(at: star, colors: [color, .white], count: 16)
            wait = sparks.fly(from: star, to: tile, color: color)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            // Taken back while they flew.
            guard isDone else { return }
            withAnimation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.7) : nil) { isLit = true }
        }
    }
}

/// Four small dots, the current one a wider bar.
private struct OnboardingPageDots: View {
    let current: OnboardingPage

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        HStack(spacing: 7) {
            ForEach(OnboardingPage.allCases) { page in
                Capsule()
                    .fill(FSColor.onSky.opacity(page == current ? 1 : 0.45))
                    .frame(width: page == current ? 22 : 7, height: 7)
            }
        }
        .animation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.82) : nil, value: current)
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
    /// Due at this launch and not shown yet.
    @State private var isDue: Bool
    @State private var isPresented = false

    @EnvironmentObject private var settings: AppSettings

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
        _isDue = State(initialValue: gate.shouldShow)
    }

    func body(content: Content) -> some View {
        content
            // Today's sky rests behind the welcome.
            .ambientMotionPaused(isDue || isPresented)
            // The welcome is clear so it can end on Today's own picture. Until then nothing behind it can
            // be touched or read out: a star there would store a real prayer.
            .allowsHitTesting(!(isDue || isPresented))
            .accessibilityHidden(isDue || isPresented)
            .onAppear {
                guard isDue else { return }
                isDue = false
                // In place at once: the welcome is the first thing there is, not a sheet over Today.
                show(true)
            }
            .fullScreenCover(isPresented: $isPresented) {
                FirstRunFlowView(location: location, gate: gate, onExit: follow)
                    .environmentObject(settings)
            }
    }

    private func follow(_ exit: WelcomeExit) {
        guard isPresented else { return }
        switch exit {
        case .decided:
            if gate.recordsCompletion {
                OnboardingGate.markCompleted(in: defaults)
            }
        case .arrived:
            onFinish()
        case .gone:
            show(false)
        }
    }

    /// Never slides: the welcome opens and closes on a picture that is already there.
    private func show(_ shows: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPresented = shows
        }
    }
}

extension View {
    /// Shows the first-run flow once, at launch. `onFinish` runs when it is finished or skipped.
    func firstRunFlow(location: LocationProvider, onFinish: @escaping () -> Void = {}) -> some View {
        modifier(FirstRunFlowModifier(location: location, onFinish: onFinish))
    }
}
