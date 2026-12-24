import SwiftUI

/// The page of the app by night and by day. The living sky (`WorldSky`) is the same in both; these are
/// the ground words stand on and the colours of plain screens. Mihrab is the night, Iznik the day.
enum FSSkin: String, CaseIterable, Identifiable {
    case mihrab
    case iznik

    /// `-FSSkin <mihrab|iznik>` picks the skin for screenshots, whatever the stored appearance.
    static let launchArgument = "-FSSkin"

    var id: String { rawValue }

    var isDark: Bool {
        self == .mihrab
    }

    /// The skin named after `-FSSkin`, if it is there and valid.
    static func launchSkin(in arguments: [String]) -> FSSkin? {
        guard let index = arguments.firstIndex(of: launchArgument), arguments.indices.contains(index + 1) else {
            return nil
        }
        return FSSkin(rawValue: arguments[index + 1].lowercased())
    }

    /// The skin to draw: `-FSSkin` wins, otherwise the appearance choice, where Auto follows the sky.
    static func effective(appearance: FSAppearance, phase: Prayer, arguments: [String]) -> FSSkin {
        if let forced = launchSkin(in: arguments) {
            return forced
        }
        return appearance.skin(phase: phase)
    }
}

/// The semantic colours of a skin as 0xRRGGBB values, so tests can check contrast without SwiftUI.
struct FSPalette: Equatable {
    /// The page behind everything.
    let ground: UInt32
    /// Cards and list surfaces.
    let panel: UInt32
    /// Body text.
    let text: UInt32
    /// Captions and supporting text.
    let secondary: UInt32
    /// Lines, large text, icons and filled buttons.
    let accent: UInt32
    /// The accent for small text, dark or light enough to read at caption size.
    let accentSmallText: UInt32
    /// A bright accent for fills only, never for text.
    let accentBright: UInt32
    /// Text and icons on top of an accent fill.
    let onAccent: UInt32
    /// The fill behind an emphasised row, such as the next prayer.
    let emphasisFill: UInt32
    /// Hairline colour and its opacity.
    let hairline: UInt32
    let hairlineOpacity: Double
    /// Quran text on ground or panel.
    let arabicText: UInt32
    /// Error and warning text.
    let error: UInt32
    /// The one colour for "done": marks, fills and small words. Never the accent, so a done day and
    /// today can be told apart.
    let done: UInt32
    /// The tick or number drawn on a done fill.
    let onDone: UInt32
}

extension FSSkin {
    var palette: FSPalette {
        switch self {
        case .mihrab:
            return FSPalette(
                ground: 0x0B0F2C,
                panel: 0x161C48,
                text: 0xFBFAFF,
                secondary: 0xBFC5EA,
                accent: 0xFFD48A,
                accentSmallText: 0xFFD48A,
                accentBright: 0xFFE9C2,
                onAccent: 0x141A4A,
                emphasisFill: 0x262C63,
                hairline: 0x9FA8E8,
                hairlineOpacity: 0.24,
                arabicText: 0xFFFFFF,
                error: 0xFF9A8A,
                done: 0x8FF0C8,
                onDone: 0x0B0F2C
            )
        case .iznik:
            return FSPalette(
                ground: 0xF3F8FF,
                panel: 0xFFFFFF,
                text: 0x12204A,
                secondary: 0x4B5A80,
                accent: 0x0F5CAD,
                accentSmallText: 0x0A4E9E,
                accentBright: 0x3D95E6,
                onAccent: 0xFFFFFF,
                emphasisFill: 0xE1EEFD,
                hairline: 0xD3DFF0,
                hairlineOpacity: 1,
                arabicText: 0x12204A,
                error: 0xB3261E,
                done: 0x076E6E,
                onDone: 0xFFFFFF
            )
        }
    }

    // The same tokens as SwiftUI colours. New and converted screens use these, never raw hex.
    var ground: Color { Color(hex: palette.ground) }
    var panel: Color { Color(hex: palette.panel) }
    var text: Color { Color(hex: palette.text) }
    var secondary: Color { Color(hex: palette.secondary) }
    var accent: Color { Color(hex: palette.accent) }
    var accentSmallText: Color { Color(hex: palette.accentSmallText) }
    var accentBright: Color { Color(hex: palette.accentBright) }
    var onAccent: Color { Color(hex: palette.onAccent) }
    var emphasisFill: Color { Color(hex: palette.emphasisFill) }
    var hairline: Color { Color(hex: palette.hairline, opacity: palette.hairlineOpacity) }
    var arabicText: Color { Color(hex: palette.arabicText) }
    var error: Color { Color(hex: palette.error) }
    var done: Color { Color(hex: palette.done) }
    var onDone: Color { Color(hex: palette.onDone) }
}

/// The colours of a hero card. Worked out from the skin's own tokens, so a hero never brings in a
/// colour of its own, and kept as values so tests can check contrast.
struct FSHeroPalette: Equatable {
    let top: UInt32
    let bottom: UInt32
    let text: UInt32
    let secondary: UInt32
    let mark: UInt32
    let onMark: UInt32
    let line: UInt32
    let lineOpacity: Double
}

extension FSPalette {
    /// Iznik: a cobalt field with white line work. Mihrab: night ink warmed by the gold, gold line work.
    var hero: FSHeroPalette {
        let isLight = FSContrast.luminance(ground) > 0.5
        if isLight {
            return FSHeroPalette(
                top: accent,
                bottom: FSContrast.blend(text, over: accent, opacity: 0.45),
                text: onAccent,
                secondary: FSContrast.blend(onAccent, over: accent, opacity: 0.88),
                mark: onAccent,
                onMark: accent,
                line: onAccent,
                lineOpacity: 0.19
            )
        }
        return FSHeroPalette(
            top: FSContrast.blend(accent, over: panel, opacity: 0.06),
            bottom: panel,
            text: text,
            secondary: FSContrast.blend(text, over: secondary, opacity: 0.5),
            mark: accent,
            onMark: onAccent,
            line: accent,
            lineOpacity: 0.26
        )
    }
}

/// WCAG contrast maths on 0xRRGGBB values.
enum FSContrast {
    /// Relative luminance, 0 for black to 1 for white.
    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    /// The contrast ratio between two colours, from 1 (the same) to 21 (black on white).
    static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first)
        let b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The colour seen when `top` is drawn over `bottom` at `opacity`.
    static func blend(_ top: UInt32, over bottom: UInt32, opacity: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let above = Double((top >> shift) & 0xFF)
            let below = Double((bottom >> shift) & 0xFF)
            return UInt32((above * opacity + below * (1 - opacity)).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// The smallest ratio allowed for body and small text.
    static let minimumForText = 4.5
}

/// One scale for corner radius, used by every converted card.
enum FSRadius {
    /// Marks smaller than a control: legend swatches and chart bars. Not for cards.
    static let mark: CGFloat = 3
    /// Chips, small buttons, thumbnails.
    static let small: CGFloat = 12
    /// Cards and rows.
    static let medium: CGFloat = 18
    /// Large panels and hero blocks.
    static let large: CGFloat = 24
}

/// One scale for the padding inside a card.
enum FSCardPadding {
    static let compact: CGFloat = 10
    static let regular: CGFloat = 16
    static let roomy: CGFloat = 20
}
