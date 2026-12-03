import SwiftUI

/// Tracker colors on top of MorePalette. Paused days use a soft periwinkle, never red.
enum TrackerPalette {
    static let pause = MoreTone.color(dark: 0xB8C2FF, light: 0x4A56B8)
    /// Days before the user started tracking: a faint blank, not an unmarked ring.
    static let notStarted = FSColor.secondary.opacity(0.3)
    static let track = FSColor.emphasisFill
}
