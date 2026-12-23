import SwiftUI
import UIKit

/// Skin colours that follow the window's colour scheme: Mihrab values in dark, Iznik values in light.
/// Use these in place of `.white` and one-off palettes on any screen that sits on the skin ground.
/// On top of a sky (Today hero, Qibla, wallpapers, share images) use `FSColor.onSky` instead.
enum FSColor {
    /// The page behind everything.
    static let ground = dynamic { $0.ground }
    /// Cards and list surfaces.
    static let panel = dynamic { $0.panel }
    /// Body text.
    static let text = dynamic { $0.text }
    /// Captions and supporting text.
    static let secondary = dynamic { $0.secondary }
    /// Lines, large text, icons and filled buttons.
    static let accent = dynamic { $0.accent }
    /// The accent at caption size.
    static let accentSmallText = dynamic { $0.accentSmallText }
    /// Text and icons on top of an accent fill.
    static let onAccent = dynamic { $0.onAccent }
    /// The fill behind an emphasised row.
    static let emphasisFill = dynamic { $0.emphasisFill }
    /// Quran text on ground or panel.
    static let arabic = dynamic { $0.arabicText }
    /// Error and warning text.
    static let error = dynamic { $0.error }
    /// The fill of a done mark (`FSCheck`, `FSProgressRing`), and the glyph drawn on it.
    static let success = dynamic { $0.success }
    static let onSuccess = dynamic { $0.onSuccess }
    /// Small text and symbols that say "done": readable at caption size, unlike `success`.
    static let done = dynamic { $0.accentSmallText }
    /// Hairlines and card strokes.
    static let hairline = Color(UIColor { traits in
        let palette = FSColor.palette(for: traits)
        return UIColor(Color(hex: palette.hairline, opacity: palette.hairlineOpacity))
    })
    /// Text and icons drawn on a sky. Light in both skins.
    static let onSky = Color.white
    /// Supporting text drawn on a sky.
    static let onSkySecondary = Color.white.opacity(0.84)

    // On an `FSHeroCard`.
    /// The hero's own ground, top and bottom.
    static let heroTop = dynamic { $0.hero.top }
    static let heroBottom = dynamic { $0.hero.bottom }
    static let heroText = dynamic { $0.hero.text }
    static let heroSecondary = dynamic { $0.hero.secondary }
    /// Filled marks and the button on a hero, and what is drawn on them.
    static let heroMark = dynamic { $0.hero.mark }
    static let onHeroMark = dynamic { $0.hero.onMark }
    /// The line work of the art, already faint enough for text to cross it.
    static let heroLine = Color(UIColor { traits in
        let hero = FSColor.palette(for: traits).hero
        return UIColor(Color(hex: hero.line, opacity: hero.lineOpacity))
    })

    static func palette(for traits: UITraitCollection) -> FSPalette {
        traits.userInterfaceStyle == .light ? FSSkin.iznik.palette : FSSkin.mihrab.palette
    }

    private static func dynamic(_ pick: @escaping (FSPalette) -> UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(Color(hex: pick(FSColor.palette(for: traits))))
        })
    }
}
