import SwiftUI

/// The colours inside the lantern: dark wood, warm light, water. The same by day and by night,
/// because the lantern closes over the sky. Gold is the accent of the night page.
enum LessonInk {
    static let gold = FSSkin.mihrab.accent
    /// Text and marks on gold or cream.
    static let onGold = Color(hex: 0x33180B)
    static let cream = Color(hex: 0xFFF1DA)
    /// The ground words stand on inside the lantern.
    static let wood = Color(hex: 0x1B100A)
    static let card = Color(hex: 0x2D1A10)
    static let button = Color(hex: 0x5A3A24)
    static let faintButton = Color(hex: 0x3A2417)
    static let body = Color(hex: 0xFBE9CE)
    static let quiet = Color(hex: 0xDDBF95)
    static let warm = Color(hex: 0xFFCB80)
    static let source = Color(hex: 0xC4A47C)
    static let noteLine = Color(hex: 0x2BB3BD)
    static let note = Color(hex: 0xDDEFF0)
    static let water = Color(hex: 0x6CC7FF)
    /// Controls that stand on a film.
    static let overFilm = Color(hex: 0x140A28, opacity: 0.72)
    /// Behind the first frame of a film: the blue of the niche.
    static let film = Color(hex: 0x0B1C5C)
    /// A card whose words were said.
    static let said = LinearGradient(
        colors: [Color(hex: 0x7A3A12), Color(hex: 0x4A2410)], startPoint: .leading, endPoint: .trailing)

    static let sparks: [Color] = [Color(hex: 0xFFD48A), .white, Color(hex: 0xFF9A4A)]
    static let drops: [Color] = [Color(hex: 0x8FD6FF), Color(hex: 0x4FB6FF), Color(hex: 0xDDF3FF)]

    /// The title at the top of the Learn sky, where it is as light as morning.
    static let morningTitle = Color(hex: 0x3A0F33)
    static let memorize = Color(hex: 0x5B3A92)
    static let pronounce = Color(hex: 0x1668BE)
    static let plan = Color(hex: 0xB4601C)
    static let stories = Color(hex: 0xB83A3A)
}
