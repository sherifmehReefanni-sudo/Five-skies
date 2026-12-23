import SwiftUI

/// Colors and fonts for the Quran tab. The colours follow the skin: Mihrab in dark, Iznik in light.
enum QuranPalette {
    static let cream = FSColor.arabic
    static let gold = FSColor.accent
    static let arabicText = FSColor.arabic

    /// The PostScript name of the bundled Amiri Quran typeface.
    static let arabicFontName = "AmiriQuran-Regular"

    static func arabicFont(size: CGFloat) -> Font {
        Font.custom(arabicFontName, size: size)
    }

    /// The first reading background: the skin ground with a little lift in the middle.
    /// Starts and ends on the ground colour so the navigation bar and tab bar stay legible.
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
    /// Paints the Quran background behind the view, edge to edge: the night sky, or plain dark
    /// when the person chose that in the Reading sheet ("reading.background").
    func quranSkyBackground() -> some View {
        modifier(QuranReadingBackgroundModifier())
    }

    /// The surah reader's page: the same saved choice as `quranSkyBackground`. Sky adds a very
    /// faint star lattice over the gradient; plain stays one flat colour with nothing behind the text.
    func quranReaderBackground() -> some View {
        modifier(QuranReaderBackgroundModifier())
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

/// The reader's own background. Follows the saved reading background like the modifier above.
private struct QuranReaderBackgroundModifier: ViewModifier {
    @AppStorage(ReadingPreferences.backgroundKey) private var choice: QuranBackground = ReadingPreferences.defaultBackground

    func body(content: Content) -> some View {
        content.background(
            ZStack {
                QuranBackgroundFill(background: choice)
                if choice == .sky {
                    // One Canvas pass for the whole page, not one per ayah.
                    FSStarPattern(color: FSColor.accentSmallText.opacity(0.06))
                }
            }
            .ignoresSafeArea()
        )
    }
}

/// The fill for one reading background. Also used for the swatches in the Reading sheet.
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

/// A sura number inside a small gold eight-point star, drawn with two rounded squares.
struct SuraNumberBadge: View {
    let number: Int
    var size: CGFloat = 36

    var body: some View {
        let side = size * 0.72
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                .fill(FSColor.accent)
                .frame(width: side, height: side)
            RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                .fill(FSColor.accent)
                .frame(width: side, height: side)
                .rotationEffect(.degrees(45))
            Text(verbatim: String(number))
                .font(.system(size: size * 0.33, weight: .heavy))
                .foregroundStyle(FSColor.onAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 3)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The ayah number marker, in Latin digits: the number as text inside a thin gold ring (Mihrab)
/// or a rosette (Iznik). The ornament is `ReaderMarkerOrnament`, whose shape is built once.
struct AyahNumberMarker: View {
    let number: Int

    var body: some View {
        Text(verbatim: String(number))
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(FSColor.accentSmallText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 21)
            .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
            .background(ReaderMarkerOrnament())
            .accessibilityHidden(true)
    }
}
