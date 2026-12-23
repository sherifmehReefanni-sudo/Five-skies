import Foundation

/// How this launch of the app was started.
enum IntroLaunchSource: String, Equatable, CaseIterable {
    /// The app icon, the app switcher, Spotlight's app result: nothing came with the launch.
    case icon
    case notification
    /// A widget tap or any other handed over activity.
    case activity
    case deepLink
    /// A Home Screen quick action.
    case shortcut

    /// Works out the source from what came with the launch. A notification wins, then a link.
    static func classify(
        hasNotification: Bool,
        hasURL: Bool,
        hasShortcut: Bool,
        hasActivity: Bool
    ) -> IntroLaunchSource {
        if hasNotification { return .notification }
        if hasURL { return .deepLink }
        if hasShortcut { return .shortcut }
        if hasActivity { return .activity }
        return .icon
    }
}

/// Why the opening moment is not shown.
enum IntroSkipReason: String, Equatable {
    case unitTestHost
    case testLaunch
    case notColdLaunch
    case turnedOff
    case firstRun
    case openedFromElsewhere
    case shownRecently
}

/// What the opening moment does on this launch.
enum IntroDecision: Equatable {
    case skip(IntroSkipReason)
    /// The full moving version.
    case animated
    /// One finished frame, held briefly. For Reduce Motion and the still screenshot mode.
    case still

    var isShown: Bool {
        switch self {
        case .skip: return false
        case .animated, .still: return true
        }
    }
}

/// Decides whether the opening moment plays. Pure: every input is passed in.
///
/// The rule behind it: people open a prayer app many times a day to see the next prayer time,
/// and nothing may stand between them and that. So the moment is short, shows on a cold launch
/// only, at most once every four hours, never when the app was opened from a notification,
/// a widget or a link, never in a test, and it can be turned off.
enum IntroPolicy {
    /// At most one showing in this many seconds.
    static let minimumGap: TimeInterval = 4 * 60 * 60
    /// The whole moving version, from the first frame to Today.
    static let animatedDuration: TimeInterval = 1.6
    /// The part of `animatedDuration` spent opening into Today.
    static let handoverDuration: TimeInterval = 0.38
    /// How long the still frame is held.
    static let stillDuration: TimeInterval = 0.6
    /// The quick fade when the person taps to skip.
    static let skipFadeDuration: TimeInterval = 0.16

    /// `-FSShowIntro` shows the moment in a test launch, whatever the setting or the last showing.
    static let showArgument = "-FSShowIntro"
    /// `-FSIntroHold` (with `-FSShowIntro`) keeps the frame up until it is tapped, for screenshots.
    static let holdArgument = "-FSIntroHold"
    /// Every testing hook of the app starts with this.
    static let testArgumentPrefix = "-FS"

    struct Inputs: Equatable {
        /// True for the first decision of a process. Coming back from the background is not cold.
        var isColdLaunch: Bool
        /// The person's setting.
        var isEnabled: Bool
        /// When the moment was last shown, if ever.
        var lastShown: Date?
        var now: Date
        var source: IntroLaunchSource
        var arguments: [String]
        var isUnitTestHost: Bool
        /// The first-run welcome is about to show; it is its own greeting.
        var isFirstRunPending: Bool
        /// The system Reduce Motion setting.
        var reduceMotion: Bool

        init(
            isColdLaunch: Bool,
            isEnabled: Bool,
            lastShown: Date?,
            now: Date,
            source: IntroLaunchSource,
            arguments: [String],
            isUnitTestHost: Bool,
            isFirstRunPending: Bool,
            reduceMotion: Bool
        ) {
            self.isColdLaunch = isColdLaunch
            self.isEnabled = isEnabled
            self.lastShown = lastShown
            self.now = now
            self.source = source
            self.arguments = arguments
            self.isUnitTestHost = isUnitTestHost
            self.isFirstRunPending = isFirstRunPending
            self.reduceMotion = reduceMotion
        }
    }

    /// `-FSShowIntro` is among the arguments.
    static func isForced(arguments: [String]) -> Bool {
        arguments.contains(showArgument)
    }

    /// `-FSShowIntro` and `-FSIntroHold` are both among the arguments.
    static func holdsUntilTapped(arguments: [String]) -> Bool {
        isForced(arguments: arguments) && arguments.contains(holdArgument)
    }

    /// Any of the app's testing hooks is among the arguments (UI tests and screenshots).
    static func isTestLaunch(arguments: [String]) -> Bool {
        arguments.contains { $0.hasPrefix(testArgumentPrefix) }
    }

    /// Whether four hours have passed since `lastShown`. Never shown counts as passed, and so
    /// does a last showing in the future (the clock was set back), so it can never lock itself out.
    static func gapHasPassed(lastShown: Date?, now: Date) -> Bool {
        guard let lastShown else { return true }
        let elapsed = now.timeIntervalSince(lastShown)
        return elapsed < 0 || elapsed >= minimumGap
    }

    /// Moving or still, by the app's one motion rule.
    static func shownDecision(arguments: [String], reduceMotion: Bool) -> IntroDecision {
        let moves = MotionPolicy.isEnabled(
            reduceMotion: reduceMotion,
            isFixedPhase: arguments.contains(LaunchOptions.fixedPhaseArgument),
            forcesAnimation: arguments.contains(MotionPolicy.animateArgument)
        )
        return moves ? .animated : .still
    }

    static func decide(_ inputs: Inputs) -> IntroDecision {
        if inputs.isUnitTestHost {
            return .skip(.unitTestHost)
        }
        guard inputs.isColdLaunch else {
            return .skip(.notColdLaunch)
        }
        if isForced(arguments: inputs.arguments) {
            return shownDecision(arguments: inputs.arguments, reduceMotion: inputs.reduceMotion)
        }
        if isTestLaunch(arguments: inputs.arguments) {
            return .skip(.testLaunch)
        }
        guard inputs.isEnabled else {
            return .skip(.turnedOff)
        }
        if inputs.isFirstRunPending {
            return .skip(.firstRun)
        }
        guard inputs.source == .icon else {
            return .skip(.openedFromElsewhere)
        }
        guard gapHasPassed(lastShown: inputs.lastShown, now: inputs.now) else {
            return .skip(.shownRecently)
        }
        return shownDecision(arguments: inputs.arguments, reduceMotion: inputs.reduceMotion)
    }

    /// Whether an opening from `source` ends the moment, also when that is learned after it started.
    static func givesWay(to source: IntroLaunchSource, arguments: [String]) -> Bool {
        source != .icon && !isForced(arguments: arguments)
    }

    /// Whether a showing is written down as the last one. Forced test showings leave no trace.
    static func recordsShowing(arguments: [String]) -> Bool {
        !isForced(arguments: arguments)
    }
}

/// The one line under the name. Plain English by the hour of the day.
enum IntroGreeting {
    static let morning = "Good morning"
    static let afternoon = "Good afternoon"
    static let evening = "Good evening"

    /// `hour` is 0 to 23 on the person's clock.
    static func text(hour: Int) -> String {
        switch hour {
        case 5..<12: return morning
        case 12..<17: return afternoon
        default: return evening
        }
    }

    static func text(at date: Date, calendar: Calendar = .current) -> String {
        text(hour: calendar.component(.hour, from: date))
    }
}

/// The setting and the last showing, in UserDefaults.
/// `enabledKey` is the same key and format as `@AppStorage(IntroStore.enabledKey)`.
struct IntroStore {
    static let enabledKey = "intro.enabled"
    static let lastShownKey = "intro.lastShown"
    static let enabledByDefault = true

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        guard defaults.object(forKey: Self.enabledKey) != nil else { return Self.enabledByDefault }
        return defaults.bool(forKey: Self.enabledKey)
    }

    func setEnabled(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: Self.enabledKey)
    }

    var lastShown: Date? {
        guard defaults.object(forKey: Self.lastShownKey) != nil else { return nil }
        return Date(timeIntervalSince1970: defaults.double(forKey: Self.lastShownKey))
    }

    func noteShown(at date: Date) {
        defaults.set(date.timeIntervalSince1970, forKey: Self.lastShownKey)
    }
}

/// Where each part of the moving version starts and ends, as shares of the build (0 to 1).
/// Pure, so the order of the parts is unit tested.
enum IntroTimeline {
    struct Span: Equatable {
        let start: Double
        let end: Double
    }

    /// The launch screen colour giving way to the skin's ground.
    static let ground = Span(start: 0, end: 0.14)
    /// The arch line tracing itself (Mihrab) and the tile frieze assembling (Iznik).
    static let line = Span(start: 0.04, end: 0.56)
    /// The rosette opening from the centre.
    static let rosette = Span(start: 0.2, end: 0.68)
    /// The crescent rising (Mihrab), the sun on its arc and the arch row rising (Iznik).
    static let celestial = Span(start: 0.3, end: 0.84)
    /// The stars fading in, one after another inside this span.
    static let stars = Span(start: 0.4, end: 0.9)
    static let name = Span(start: 0.5, end: 0.82)
    static let greeting = Span(start: 0.62, end: 0.94)
    /// The five sky bands sweeping once.
    static let bands = Span(start: 0.56, end: 1)

    static let all: [Span] = [ground, line, rosette, celestial, stars, name, greeting, bands]

    /// 0 before the span, 1 after it, straight in between.
    static func share(_ progress: Double, in span: Span) -> Double {
        guard span.end > span.start else { return progress >= span.end ? 1 : 0 }
        return min(1, max(0, (progress - span.start) / (span.end - span.start)))
    }

    /// Slow at the end: quick to appear, gentle to settle.
    static func easeOut(_ value: Double) -> Double {
        let clamped = min(1, max(0, value))
        let rest = 1 - clamped
        return 1 - rest * rest * rest
    }

    /// Slow at both ends.
    static func easeInOut(_ value: Double) -> Double {
        let clamped = min(1, max(0, value))
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// The eased share of a span.
    static func eased(_ progress: Double, in span: Span) -> Double {
        easeOut(share(progress, in: span))
    }

    /// The share for item `index` of `count` that appear one after another inside `span`,
    /// each taking `overlap` of the span (1 means all together).
    static func staggered(_ progress: Double, in span: Span, index: Int, count: Int, overlap: Double = 0.5) -> Double {
        guard count > 1 else { return eased(progress, in: span) }
        let length = (span.end - span.start) * min(1, max(0.05, overlap))
        let room = (span.end - span.start) - length
        let start = span.start + room * Double(index) / Double(count - 1)
        return eased(progress, in: Span(start: start, end: start + length))
    }
}
