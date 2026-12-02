import SwiftUI
import UIKit

/// Display fonts. Body text stays the system font everywhere, so Dynamic Type keeps working;
/// display text scales with Dynamic Type through `Font.custom(_:size:relativeTo:)`.
enum FSFont {
    /// PostScript names to try, best first. The files are variable fonts: the first name is the
    /// weight the mockups use, the second is the file's default weight.
    static func candidateNames(for skin: FSSkin) -> [String] {
        switch skin {
        case .mihrab: return ["CormorantGaramond-SemiBold", "CormorantGaramond-Light"]
        case .iznik: return ["ElMessiri-Bold", "ElMessiri-Regular"]
        }
    }

    /// Looked up once per skin: the first candidate the system can load, or nil.
    private static let resolvedNames: [FSSkin: String] = {
        var names: [FSSkin: String] = [:]
        for skin in FSSkin.allCases {
            if let name = candidateNames(for: skin).first(where: { UIFont(name: $0, size: 12) != nil }) {
                names[skin] = name
            }
        }
        return names
    }()

    /// The bundled font name for a skin, or nil when the font did not load.
    static func loadedName(for skin: FSSkin) -> String? {
        resolvedNames[skin]
    }

    /// The display font of a skin at `size` points, scaled like `textStyle`.
    /// Falls back to the system serif (Mihrab) or the plain system font (Iznik) if the file is missing.
    static func display(_ skin: FSSkin, size: CGFloat, relativeTo textStyle: Font.TextStyle = .title) -> Font {
        if let name = loadedName(for: skin) {
            return Font.custom(name, size: size, relativeTo: textStyle)
        }
        switch skin {
        case .mihrab: return Font.system(textStyle, design: .serif).weight(.semibold)
        case .iznik: return Font.system(textStyle, design: .default).weight(.bold)
        }
    }
}

private struct FSDisplayFontModifier: ViewModifier {
    let size: CGFloat
    let textStyle: Font.TextStyle

    @Environment(\.fsSkin) private var skin

    func body(content: Content) -> some View {
        content.font(FSFont.display(skin, size: size, relativeTo: textStyle))
    }
}

extension View {
    /// Sets the current skin's display font. Use for screen titles, names and large numbers only.
    func fsDisplayFont(size: CGFloat, relativeTo textStyle: Font.TextStyle = .title) -> some View {
        modifier(FSDisplayFontModifier(size: size, textStyle: textStyle))
    }
}
