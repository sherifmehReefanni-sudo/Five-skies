import SwiftUI

/// Tracker colours on top of the shared tokens. Paused days use a soft periwinkle, never red.
enum TrackerPalette {
    static let pause = MoreTone.color(dark: 0xB8C2FF, light: 0x4A56B8)
    /// Days before the user started tracking: a faint blank, not an unmarked ring.
    static let notStarted = FSColor.secondary.opacity(0.3)
    static let track = FSColor.emphasisFill

    /// How strong the done colour is behind a day with one to four prayers marked. It stops where the
    /// day's number would drop under 4.5 to 1 (checked by `MotionAccessTests`).
    static func partFillOpacity(count: Int) -> Double {
        0.13 + 0.07 * Double(min(4, max(0, count)))
    }
}
