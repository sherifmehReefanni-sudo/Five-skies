import SwiftUI
import UIKit

// The names More had before the shared design system (`FiveSkies/Design`). Nothing in `FiveSkies/More`
// uses them any more. They only pass on to the shared pieces, so the screens that still call them
// look the same as the rest. Do not use them in new code; delete each one when its last caller is gone.

/// Use the `FSColor` tokens.
enum MorePalette {
    static let ink = FSColor.onAccent
    static let gold = FSColor.accent
    static let goldLight = FSColor.accent
    static let mint = FSColor.done
    static let primaryText = FSColor.text
    static let secondaryText = FSColor.secondary
    /// Fills are flat now. Use `FSColor.accent`.
    static let goldGradient = LinearGradient(colors: [FSColor.accent], startPoint: .top, endPoint: .bottom)
}

/// A colour with one value per appearance and no token. Use an `FSColor` token, or add one there.
enum MoreTone {
    static func color(dark: UInt32, light: UInt32, darkOpacity: Double = 1, lightOpacity: Double = 1) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(Color(hex: light, opacity: lightOpacity))
                : UIColor(Color(hex: dark, opacity: darkOpacity))
        })
    }
}

/// Every screen has the same ground now. Use `fsGround()`.
enum MoreSky {
    case more
    case tracker
    case tasbih
    case zakat
    case calendar
}

/// Every card has the same panel now. Use `fsPanel` or `fsCard`.
enum MoreGlassTone {
    case dark
    case light
}

extension View {
    /// Use `fsPanel(cornerRadius:)`, or `fsCard()` which adds the padding.
    func moreGlass(_ tone: MoreGlassTone = .light, cornerRadius: CGFloat = FSRadius.large) -> some View {
        fsPanel(cornerRadius: cornerRadius)
    }

    /// Use `fsGround()`.
    func moreSkyBackground(_ sky: MoreSky) -> some View {
        fsGround()
    }
}

/// Use `FSScreenTitle` in the scroll content and `fsScreenTitle(_:)` on the ScrollView.
struct MoreScreenTitle: View {
    let text: String
    let identifier: String

    var body: some View {
        FSScreenTitle(text, identifier: identifier)
    }
}

/// Use `Text(...).fsEyebrow()`.
struct MoreCaption: View {
    let text: String

    var body: some View {
        Text(verbatim: text).fsEyebrow()
    }
}
