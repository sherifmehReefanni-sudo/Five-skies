import SwiftUI
import UIKit
import UserNotifications

/// Remembers what came with this launch (a notification, a link, a widget tap, a quick action),
/// so the opening moment can stay out of the way.
final class IntroLaunchRecorder {
    static let shared = IntroLaunchRecorder()

    private(set) var source = IntroLaunchSource.icon

    func note(_ found: IntroLaunchSource) {
        // The first thing that is not a plain open wins and is never overwritten by a plain open.
        if source == .icon {
            source = found
        }
    }

    func note(_ options: UIScene.ConnectionOptions) {
        note(IntroLaunchSource.classify(
            hasNotification: options.notificationResponse != nil,
            hasURL: !options.urlContexts.isEmpty,
            hasShortcut: options.shortcutItem != nil,
            hasActivity: !options.userActivities.isEmpty
        ))
    }
}

/// Reads what the scene was opened with. It does nothing else: SwiftUI still owns the window.
/// Attach with `@UIApplicationDelegateAdaptor(IntroAppDelegate.self)` in the app struct.
final class IntroAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        IntroLaunchRecorder.shared.note(options)
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = IntroSceneDelegate.self
        return configuration
    }
}

/// Called on every cold launch, also when the system reuses a saved scene session.
final class IntroSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        IntroLaunchRecorder.shared.note(connectionOptions)
    }
}

/// One decision per process: after it, the launch is no longer cold.
enum IntroSession {
    static var hasDecided = false
}

/// Lays the opening moment over the root view on a cold launch and dissolves it into the app.
/// Apply once, on the root view, inside the skin and motion environments:
/// `.modifier(IntroOverlay(isFirstRunPending: firstRunPending))`.
struct IntroOverlay: ViewModifier {
    private enum Stage {
        /// Up with only the launch screen colour, until the launch source is known.
        case waiting
        case playing
        case still
        case leaving
        case gone
    }

    private let isFirstRunPending: Bool

    @Environment(\.fsSkin) private var skin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var stage: Stage
    @State private var progress: Double = 0
    @State private var exit: Double = 0
    @State private var fade: Double = 1
    @State private var greeting = IntroGreeting.text(at: Date())
    @State private var launchIsDark = FSSystemAppearance.isDark()

    init(isFirstRunPending: Bool) {
        self.isFirstRunPending = isFirstRunPending
        // Everything but the launch source and Reduce Motion is known now. If this already says
        // skip, the cover is never put up at all, so tests and repeat opens see Today at once.
        // (The app struct builds this again on every root update; after the one decision of a
        // process nothing is read.)
        if IntroSession.hasDecided {
            _stage = State(initialValue: Stage.gone)
        } else {
            let first = IntroPolicy.decide(Self.inputs(
                isFirstRunPending: isFirstRunPending,
                source: .icon,
                reduceMotion: false
            ))
            _stage = State(initialValue: first.isShown ? Stage.waiting : Stage.gone)
        }
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if stage != .gone {
                    IntroView(
                        skin: skin,
                        launchIsDark: launchIsDark,
                        greeting: greeting,
                        showsArt: stage != .waiting,
                        progress: progress,
                        exit: exit
                    )
                    .opacity(fade)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        skip()
                    }
                    .allowsHitTesting(stage != .leaving)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: IntroText.appName))
                    // Modal, so VoiceOver reads the name once and not the screen behind it.
                    .accessibilityAddTraits(.isModal)
                    .accessibilityHidden(stage == .waiting)
                    .accessibilityAction {
                        skip()
                    }
                    .accessibilityIdentifier(IntroText.screenIdentifier)
                    .task {
                        await run()
                    }
                }
            }
            .onOpenURL { _ in
                // A link that arrives while the moment is up ends it at once.
                remove()
            }
    }

    private static func inputs(
        isFirstRunPending: Bool,
        source: IntroLaunchSource,
        reduceMotion: Bool
    ) -> IntroPolicy.Inputs {
        let store = IntroStore()
        return IntroPolicy.Inputs(
            isColdLaunch: !IntroSession.hasDecided,
            isEnabled: store.isEnabled,
            lastShown: store.lastShown,
            now: Date(),
            source: source,
            arguments: SkyTheme.processArguments,
            isUnitTestHost: LaunchOptions().isUnitTestHost,
            isFirstRunPending: isFirstRunPending,
            reduceMotion: reduceMotion
        )
    }

    /// Decides, plays and hands over. Runs once, as the cover's task, and ends with the cover.
    @MainActor
    private func run() async {
        // One turn of the run loop, so the scene has told us what it was opened with.
        await Task.yield()
        guard stage == .waiting else { return }
        let arguments = SkyTheme.processArguments
        let decision = IntroPolicy.decide(Self.inputs(
            isFirstRunPending: isFirstRunPending,
            source: IntroLaunchRecorder.shared.source,
            reduceMotion: reduceMotion
        ))
        IntroSession.hasDecided = true
        guard decision.isShown else {
            remove()
            return
        }
        if IntroPolicy.recordsShowing(arguments: arguments) {
            IntroStore().noteShown(at: Date())
        }
        let holds = IntroPolicy.holdsUntilTapped(arguments: arguments)

        if decision == .still {
            progress = 1
            stage = .still
            if holds { return }
            await pause(IntroPolicy.stillDuration)
            guard stage == .still else { return }
            remove()
            return
        }

        stage = .playing
        let build = IntroPolicy.animatedDuration - IntroPolicy.handoverDuration
        withAnimation(.linear(duration: build)) {
            progress = 1
        }
        await pause(build)
        guard stage == .playing, !holds else { return }
        stage = .leaving
        withAnimation(.linear(duration: IntroPolicy.handoverDuration)) {
            exit = 1
        }
        await pause(IntroPolicy.handoverDuration)
        guard stage == .leaving else { return }
        remove()
    }

    private func pause(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    /// A tap anywhere: the screen behind takes touches at once and the cover fades quickly.
    private func skip() {
        switch stage {
        case .waiting, .leaving, .gone:
            return
        case .still:
            remove()
        case .playing:
            stage = .leaving
            withAnimation(.easeOut(duration: IntroPolicy.skipFadeDuration)) {
                fade = 0
            }
            Task { @MainActor in
                await pause(IntroPolicy.skipFadeDuration)
                remove()
            }
        }
    }

    /// Takes the cover away with no animation and lets VoiceOver land on the screen behind.
    private func remove() {
        guard stage != .gone else { return }
        let wasShowingArt = stage != .waiting
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            stage = .gone
        }
        if wasShowingArt, UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}
