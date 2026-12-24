import Combine
import Foundation

/// The lessons on the Learn path, first to last. A new lesson is a new case and a line in `path`.
enum LessonKind: String, CaseIterable, Identifiable {
    case wudu, letters, prayer, ayah

    var id: String { rawValue }

    static let path: [LessonKind] = [.wudu, .letters, .prayer, .ayah]

    var title: String {
        switch self {
        case .wudu: return "Make wudu"
        case .letters: return "Ba, ta and tha"
        case .prayer: return "The moves of prayer"
        case .ayah: return "Finish the ayah"
        }
    }

    var line: String {
        switch self {
        case .wudu: return "Pour the water yourself"
        case .letters: return "Trace one shape, get three letters"
        case .prayer: return "Every step, and what to say"
        case .ayah: return "Al-Faatiha, from memory"
        }
    }

    /// Lessons with a filmed person, whose words come with the stories document.
    var isFilmed: Bool { self == .wudu || self == .prayer }
}

/// Which lamps are lit. Kept on this phone only (and in the backup).
@MainActor
final class LessonProgressStore: ObservableObject {
    nonisolated static let storageKey = "lessons.done"

    static let shared = LessonProgressStore()

    @Published private(set) var done: Set<String>
    private let defaults: UserDefaults
    private var backupRestored: AnyCancellable?

    init(defaults: UserDefaults = LessonProgressStore.launchDefaults()) {
        self.defaults = defaults
        done = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
        backupRestored = RestoreObserver.observe { [weak self] in
            self?.reload()
        }
    }

    func isDone(_ lesson: LessonKind) -> Bool { done.contains(lesson.rawValue) }

    func markDone(_ lesson: LessonKind) {
        guard !isDone(lesson) else { return }
        done.insert(lesson.rawValue)
        defaults.set(done.sorted(), forKey: Self.storageKey)
    }

    private func reload() {
        done = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    /// With `-FSFreshLessons` (debug builds, UI tests) an empty store that is thrown away.
    nonisolated static func launchDefaults(arguments: [String] = ProcessInfo.processInfo.arguments) -> UserDefaults {
        #if DEBUG
        if arguments.contains("-FSFreshLessons") {
            let name = "lessons.fresh"
            UserDefaults.standard.removePersistentDomain(forName: name)
            return UserDefaults(suiteName: name) ?? .standard
        }
        #endif
        return .standard
    }
}

/// How the path is drawn: which lamp is next and how far the gold line has come.
struct LessonPathState: Equatable {
    let lessons: [LessonKind]
    let done: Set<String>

    /// The first lamp that is not lit, or nil when all are.
    var next: LessonKind? { lessons.first { !done.contains($0.rawValue) } }

    /// The line runs from the ground to the next lamp: this many of its stretches are gold.
    /// The last stretch leads on into the sky once every lamp is lit.
    var goldStretches: Int {
        guard let next, let index = lessons.firstIndex(of: next) else { return lessons.count + 1 }
        return index + 1
    }
}

/// Where the lamps hang. y runs down the page from its top; the first lesson is the lowest.
struct LearnPathLayout: Equatable {
    let width: Double
    let count: Int
    /// The height one lesson has to itself. Grows with the text.
    let rowHeight: Double
    /// The sky above the page, under the status bar.
    let topInset: Double

    static let sideMargin: Double = 76
    static let foot: Double = 17

    /// Sky above the last lamp. Tall enough that every label stands where the sky is dark enough
    /// for white text (`labelLine` of the way down).
    var topRoom: Double {
        let below = Double(count - 1) * rowHeight + rowHeight / 2 + Self.foot + 40
        let needed = below * Self.labelLine / (1 - Self.labelLine) - topInset - rowHeight / 2
        return max(210, needed)
    }

    /// How far down the sky white body text can start.
    static let labelLine = 0.45

    /// Where the ground starts, in the page.
    var groundY: Double { topRoom + Double(count) * rowHeight + Self.foot }

    /// The first lesson hangs left, the second right, and so on.
    func isLeft(_ index: Int) -> Bool { index.isMultiple(of: 2) }

    func lamp(_ index: Int) -> (x: Double, y: Double) {
        let x = isLeft(index) ? Self.sideMargin : width - Self.sideMargin
        return (x: x, y: topRoom + (Double(count - 1 - index) + 0.5) * rowHeight)
    }

    /// The points the line goes through: the ground, every lamp, and on towards the moon.
    var points: [(x: Double, y: Double)] {
        var points: [(x: Double, y: Double)] = [(x: width / 2, y: groundY + 20)]
        for index in 0..<count { points.append(lamp(index)) }
        points.append((x: width * 0.7, y: 150))
        return points
    }
}
