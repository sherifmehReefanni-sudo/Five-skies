import Foundation

/// The five skies: one per prayer, each with its own colours, light and ink. Values only, no SwiftUI.
struct WorldSky: Equatable {
    let gradient: WorldGradient
    /// Text on this sky.
    let ink: UInt32
    /// The tick on a filled star, and small marks on ink.
    let onInk: UInt32
    /// The button on this sky, and its text.
    let button: UInt32
    let onButton: UInt32
    let sun: UInt32
    /// The colour a marked prayer adds to the day's tile.
    let tile: UInt32
    /// Where the sun stands in the open horizon (0 to 1) and its size against the shorter side.
    let sunX: Double
    let sunY: Double
    let sunSize: Double
    let clouds: Double
    let stars: Double
    let isMoon: Bool

    static func of(_ prayer: Prayer) -> WorldSky {
        switch prayer {
        case .fajr:
            return WorldSky(
                gradient: WorldGradient(top: 0x1B1B52, middle: 0x6A3A80, bottom: 0xE08A78), ink: 0xFFFFFF, onInk: 0x3A1D52,
                button: 0xFFFFFF, onButton: 0x2A1746, sun: 0xFFD0A6, tile: 0xE58CA8,
                sunX: 0.74, sunY: 0.97, sunSize: 0.20, clouds: 0.8, stars: 0.5, isMoon: false)
        case .dhuhr:
            return WorldSky(
                gradient: WorldGradient(top: 0x0A4E9E, middle: 0x1668BE, bottom: 0x5AA6E6), ink: 0xFFFFFF, onInk: 0x0A4E9E,
                button: 0xFFFFFF, onButton: 0x0A3B7A, sun: 0xFFFBE6, tile: 0x3D95E6,
                sunX: 0.72, sunY: 0.70, sunSize: 0.13, clouds: 1, stars: 0, isMoon: false)
        case .asr:
            return WorldSky(
                gradient: WorldGradient(top: 0xF8CB6C, middle: 0xF0AA47, bottom: 0xE07F2E), ink: 0x2C1503, onInk: 0xFFE9BE,
                button: 0x2C1503, onButton: 0xFFF3D9, sun: 0xFFF6D2, tile: 0xF6C04F,
                sunX: 0.72, sunY: 0.78, sunSize: 0.15, clouds: 0.8, stars: 0, isMoon: false)
        case .maghrib:
            return WorldSky(
                gradient: WorldGradient(top: 0x6E1A4A, middle: 0xC23446, bottom: 0xF0852F), ink: 0xFFFFFF, onInk: 0x7A1D4C,
                button: 0xFFFFFF, onButton: 0x5A1236, sun: 0xFFD98A, tile: 0xE8513A,
                sunX: 0.5, sunY: 1.0, sunSize: 0.27, clouds: 0.75, stars: 0, isMoon: false)
        case .isha:
            return WorldSky(
                gradient: WorldGradient(top: 0x1A2158, middle: 0x121845, bottom: 0x0B1030), ink: 0xFFFFFF, onInk: 0x141A4A,
                button: 0xFFFFFF, onButton: 0x141A4A, sun: 0xE9ECFF, tile: 0x7C89EC,
                sunX: 0.72, sunY: 0.70, sunSize: 0.13, clouds: 0.25, stars: 1, isMoon: true)
        }
    }

    /// The ground words stand on: night ink, or white while the day is bright.
    static let nightGround = WorldGradient(top: 0x151B4E, middle: 0x0E1338, bottom: 0x0B0F2C)
    static let dayGround = WorldGradient(top: 0xFFFFFF, middle: 0xF3F8FF, bottom: 0xE9F2FD)

    static func isDay(_ phase: Prayer) -> Bool { phase == .dhuhr || phase == .asr }
}
