import SwiftUI
import UIKit

/// Colors and fonts for the Quran tab. The colours follow the skin: Mihrab in dark, Iznik in light.
enum QuranPalette {
    static let gold = FSColor.accent
    static let arabicText = FSColor.arabic
    /// The word being recited: the warm red of the playing bar by day, its orange by night.
    static let recited = Color(UIColor { traits in
        UIColor(Color(hex: recitedHex(isDay: traits.userInterfaceStyle == .light)))
    })

    static func recitedHex(isDay: Bool) -> UInt32 {
        let sunset = WorldSky.of(.maghrib).gradient
        return isDay ? sunset.middle : sunset.bottom
    }

    /// The PostScript name of the bundled Amiri Quran typeface.
    static let arabicFontName = "AmiriQuran-Regular"

    static func arabicFont(size: CGFloat) -> Font {
        Font.custom(arabicFontName, size: size)
    }

    /// The page of the Quran sheets: the skin ground with a little lift in the middle.
    static let sky = LinearGradient(
        colors: [
            FSColor.ground,
            FSColor.panel,
            FSColor.ground
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The plain reading background: the skin ground, one flat colour,
    /// so long reading has nothing behind the text. The text colours stay the same.
    static let plainDark = FSColor.ground
}

extension View {
    /// The page behind the Quran sheets (Go to, Tafsir, Words), edge to edge: a soft ground, or one
    /// flat colour when the person chose that in the Reading sheet ("reading.background").
    func quranSkyBackground() -> some View {
        modifier(QuranReadingBackgroundModifier())
    }

    /// The language of the text this view draws, as its locale. It takes part in the drawing, so it
    /// stays where it is on Quran text. VoiceOver's voice is chosen by `arabicSpeech` (ArabicSpeech.swift).
    func quranSpeechLanguage(_ identifier: String) -> some View {
        environment(\.locale, Locale(identifier: identifier))
    }

    /// A row in the Quran lists: clear background, no separator, card spacing.
    func quranListRow() -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
    }

    /// A gentle fade in the first time the view appears. Off when motion is off.
    func quranFadeIn() -> some View {
        modifier(QuranFadeInModifier())
    }
}

/// Follows the saved reading background, so every Quran screen changes as soon as it is picked.
private struct QuranReadingBackgroundModifier: ViewModifier {
    @AppStorage(ReadingPreferences.backgroundKey) private var choice: QuranBackground = ReadingPreferences.defaultBackground

    func body(content: Content) -> some View {
        content.background(QuranBackgroundFill(background: choice).ignoresSafeArea())
    }
}

/// The fill for one reading background.
struct QuranBackgroundFill: View {
    let background: QuranBackground

    var body: some View {
        switch background {
        case .sky:
            QuranPalette.sky
        case .plainDark:
            QuranPalette.plainDark
        }
    }
}

private struct QuranFadeInModifier: ViewModifier {
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || !motionEnabled ? 1 : 0)
            .onAppear {
                guard !shown else { return }
                if motionEnabled {
                    withAnimation(.easeOut(duration: 0.35)) {
                        shown = true
                    }
                } else {
                    shown = true
                }
            }
    }
}

/// A sura number inside a small filled star.
struct SuraNumberBadge: View {
    let number: Int
    var size: CGFloat = 36

    var body: some View {
        Text(verbatim: String(number))
            .font(.system(size: size * 0.33, weight: .heavy))
            .foregroundStyle(FSColor.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, size * 0.18)
            .frame(width: size, height: size)
            .background(WorldStar().fill(FSColor.accent))
            .accessibilityHidden(true)
    }
}

/// The ayah number, in Latin digits, inside the outline of a star.
struct AyahNumberMarker: View {
    let number: Int

    var body: some View {
        Text(verbatim: String(number))
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(FSColor.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 21)
            .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
            .background(ReaderMarkerOrnament())
            .accessibilityHidden(true)
    }
}
