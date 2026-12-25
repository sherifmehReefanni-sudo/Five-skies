import SwiftUI

/// The pages that frame the background. A page says which one it is, so a page that is no longer in
/// front cannot move the camera.
enum WorldPage: Hashable {
    case today, quran, reader, learn, lesson, you
    case other(String)
}

/// Holds where the living background is and where it is going. One for the whole app; every tab
/// draws the same picture from it, so changing tabs is a camera move.
@MainActor
@Observable
final class WorldCamera {
    /// The prayer period now. Set at the root of the window.
    var phase: Prayer
    /// True while springs are running: the backdrop then draws every frame.
    private(set) var isMoving = false
    /// How far the page in front has scrolled, in points.
    private(set) var scroll: Double = 0
    private(set) var page: WorldPage = .today
    /// The page in front, or nil while a plain page without a sky of its own covers it.
    private(set) var front: WorldPage?
    /// Learn and You are night at every hour, also behind the tab bar.
    var isNightBehindBar: Bool { front == .learn || front == .you || front == .lesson }
    /// The lamp a lesson grew out of, so closing it goes back there.
    var lampOrigin: CGPoint = .zero

    @ObservationIgnored private var move = WorldMove(resting: WorldNumbers())
    private(set) var shot = WorldShot()
    @ObservationIgnored private var hasShot = false
    @ObservationIgnored private var settle: Task<Void, Never>?
    @ObservationIgnored private let born = Date.now
    @ObservationIgnored private var drift: Double = 4
    @ObservationIgnored private var lastDrift: Double = 0

    init(phase: Prayer = .maghrib, sunFeel: WorldMove.Feel? = nil) {
        self.phase = phase
        move.sunFeel = sunFeel
    }

    var sky: WorldSky { WorldSky.of(phase) }

    /// Seconds since launch for the slow movement in the sky. Small numbers, so the shader stays exact.
    func clock(at date: Date) -> Double { date.timeIntervalSince(born) }

    /// The time of everything that drifts in the sky. It stands still while nothing may drift and goes on
    /// from there, so clouds never jump. Every tab asks for the same frame; only the first moves it on.
    func skyTime(at date: Date, drifts: Bool) -> Double {
        let now = clock(at: date)
        if drifts { drift += min(max(now - lastDrift, 0), 0.2) }
        lastDrift = max(lastDrift, now)
        return drift
    }

    /// The picture at a moment, scroll included.
    func numbers(at date: Date = .now) -> WorldNumbers {
        shot.applyingScroll(scroll, to: move.numbers(at: clock(at: date)))
    }

    /// The picture once nothing moves any more.
    var rest: WorldNumbers { shot.applyingScroll(scroll, to: shot.numbers) }

    /// A page comes to the front and frames the background. `scroll` is where that page stands.
    func show(_ page: WorldPage, shot: WorldShot, scroll: Double = 0, animated: Bool) {
        self.page = page
        front = page
        frame(shot, scroll: scroll, animated: animated)
    }

    /// Counts pages that went away while the picture was still theirs.
    private(set) var vacancies = 0

    func leave(_ page: WorldPage) {
        guard page == self.page else { return }
        front = nil
        vacancies += 1
    }

    /// The page in front changes its framing (another prayer opened, a new size). Ignored for any other page.
    func update(_ page: WorldPage, shot: WorldShot, animated: Bool) {
        guard page == self.page, shot != self.shot else { return }
        frame(shot, scroll: scroll, animated: animated)
    }

    /// Follows the scroll view of the page in front.
    func follow(_ page: WorldPage, scroll: Double) {
        guard page == self.page, scroll != self.scroll else { return }
        self.scroll = scroll
    }

    /// Breathing of the sun with the reciter, 0 to 1. A small nudge on top of the shot.
    func nudge(pulse: Double, animated: Bool) {
        var next = shot
        next.numbers[WorldNumbers.Slot.pulse] = Float(pulse)
        guard next != shot else { return }
        frame(next, scroll: scroll, animated: animated)
    }

    private func frame(_ next: WorldShot, scroll newScroll: Double, animated: Bool) {
        let now = clock(at: .now)
        let old = shot
        let oldScroll = scroll
        let isFirst = !hasShot
        hasShot = true
        let sunSlot = WorldNumbers.Slot.sunBand
        let changesSun = old.numbers[sunSlot] != next.numbers[sunSlot]
        move.send(to: next.numbers, at: now, animated: animated && !isFirst) { here in
            // Start from what is seen: take the old page's scroll out and put the new page's in.
            here = old.applyingScroll(oldScroll, to: here)
            here = next.applyingScroll(-newScroll, to: here)
            if changesSun {
                // A new sun rises in its own horizon; the old one does not slide across.
                here[WorldNumbers.Slot.sunX] = next.numbers[WorldNumbers.Slot.sunX]
                here[WorldNumbers.Slot.sunY] = next.numbers[WorldNumbers.Slot.sunY] + 140
                here[WorldNumbers.Slot.sunRadius] = next.numbers[WorldNumbers.Slot.sunRadius] * 0.65
                for offset in 0..<3 {
                    here[WorldNumbers.Slot.sunColor + offset] = next.numbers[WorldNumbers.Slot.sunColor + offset]
                }
            }
        }
        shot = next
        scroll = newScroll
        guard animated, !isFirst else {
            settle?.cancel()
            isMoving = false
            return
        }
        isMoving = true
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(WorldSpring.settleTime + 0.05))
            guard !Task.isCancelled else { return }
            self?.isMoving = false
        }
    }
}
