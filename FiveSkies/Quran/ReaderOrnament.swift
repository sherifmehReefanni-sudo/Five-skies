import SwiftUI

// Ornament for the surah reader. Drawing only: nothing here builds, edits or measures Quran text.
// The reader shows up to 286 ayahs, so everything per ayah is a few lines or one small shape.

enum ReaderOrnament {
    /// The side of the ayah number marker, in points.
    static let markerSize: CGFloat = 34

    /// The sixteen point rosette of the Iznik ayah marker: four squares of `FSRosette`, each turned
    /// a sixteenth of a circle. Built once for the marker's fixed size and reused by every ayah.
    static let markerRosette: Path = {
        let center = CGPoint(x: markerSize / 2, y: markerSize / 2)
        let radius = markerSize / 2 - 2
        var path = Path()
        for step in 0..<4 {
            FSRosette.addSquare(to: &path, center: center, radius: radius, turn: CGFloat(step) * CGFloat.pi / 8)
        }
        return path
    }()
}

/// The line work behind an ayah number: a thin double gold ring in Mihrab, a rosette in Iznik.
struct ReaderMarkerOrnament: View {
    @Environment(\.fsSkin) private var skin

    var body: some View {
        ZStack {
            if skin.isDark {
                Circle()
                    .strokeBorder(FSColor.accent.opacity(0.85), lineWidth: 1.2)
                Circle()
                    .strokeBorder(FSColor.accent.opacity(0.35), lineWidth: 1)
                    .padding(3.5)
            } else {
                ReaderOrnament.markerRosette
                    .stroke(FSColor.accentSmallText, lineWidth: 1.1)
            }
        }
        .frame(width: ReaderOrnament.markerSize, height: ReaderOrnament.markerSize)
        .accessibilityHidden(true)
    }
}

/// The quiet line between two ayahs: a hairline with a small star (Mihrab) or diamond (Iznik).
struct ReaderAyahDivider: View {
    @Environment(\.fsSkin) private var skin

    var body: some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(FSColor.hairline)
                .frame(height: 1)
            if skin.isDark {
                FSRosette(ring: 0)
                    .stroke(FSColor.accent.opacity(0.45), lineWidth: 1)
                    .frame(width: 14, height: 14)
            } else {
                Rectangle()
                    .fill(FSColor.accentSmallText)
                    .frame(width: 6, height: 6)
                    .rotationEffect(.degrees(45))
            }
            Rectangle()
                .fill(FSColor.hairline)
                .frame(height: 1)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// The illuminated title panel at the top of a surah. The strings are handed in by the reader and
/// shown as given. Mihrab: a double gold line frame with a star border on the night ground.
/// Iznik: a cobalt panel with pale tile line work and white text.
struct ReaderSurahTitlePanel: View {
    /// "Surah 1 · Meccan", shown in small capitals.
    let caption: String
    /// The surah's Arabic name from the bundled surah list, shown as stored.
    let arabicName: String
    let name: String
    /// "The Opening · 7 ayahs".
    let detail: String

    @Environment(\.fsSkin) private var skin

    var body: some View {
        let isDark = skin.isDark
        let fill = isDark ? FSColor.ground : FSColor.accent
        let line = isDark ? FSColor.accent : FSColor.onAccent
        let primary = isDark ? FSColor.text : FSColor.onAccent
        let supporting = isDark ? FSColor.secondary : FSColor.onAccent.opacity(0.88)
        let captionColor = isDark ? FSColor.accentSmallText : FSColor.onAccent
        let arabicColor = isDark ? FSColor.arabic : FSColor.onAccent
        let radius: CGFloat = isDark ? 4 : FSRadius.medium
        let outline = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return VStack(spacing: 6) {
            Text(caption.uppercased())
                .font(.caption.weight(.heavy))
                .tracking(2)
                .foregroundStyle(captionColor)
            HStack(spacing: 10) {
                endRosette(line)
                Text(verbatim: arabicName)
                    .font(QuranPalette.arabicFont(size: 40))
                    .foregroundStyle(arabicColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .quranSpeechLanguage("ar")
                    .arabicSpeech(arabicName)
                endRosette(line)
            }
            Text(verbatim: name)
                .fsDisplayFont(size: 28, relativeTo: .title2)
                .foregroundStyle(primary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("readerTitle")
            Text(verbatim: detail)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(supporting)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        // A plain plate behind the words, so the star border never runs under them.
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
        .padding(12)
        .background(
            ZStack {
                outline.fill(fill)
                FSStarPattern(color: line.opacity(isDark ? 0.22 : 0.3), spacing: 22)
                FSDoubleFrame(gap: 5, cornerRadius: radius)
                    .stroke(line.opacity(isDark ? 0.9 : 0.55), lineWidth: 1)
            }
            .clipShape(outline)
        )
    }

    private func endRosette(_ color: Color) -> some View {
        FSRosette()
            .stroke(color.opacity(0.8), lineWidth: 1)
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }
}
