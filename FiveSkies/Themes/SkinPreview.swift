import SwiftUI

/// A small picture of Today in one skin, drawn with the real sky, ornament and palette.
/// It shows the sky theme chosen below, so the two previews change with it. No text inside:
/// the rows are plain bars, so nothing here needs to be read.
struct SkinPreview: View {
    let skin: FSSkin

    var body: some View {
        VStack(spacing: 6) {
            hero
            rows
        }
        .padding(6)
        .background(
            ZStack {
                skin.ground
                if skin.isDark {
                    FSStarPattern(color: skin.accent.opacity(0.08), spacing: 28)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .environment(\.fsSkin, skin)
        .environment(\.ambientMotionEnabled, false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var hero: some View {
        switch skin {
        case .mihrab:
            SkyView(phase: .isha, showsCelestial: true, fillsScreen: false, skylineFraction: 0.68)
                .clipShape(FSPointedArch())
                .overlay(FSPointedArch().stroke(skin.accent, lineWidth: 1))
                .padding(4)
                .overlay(FSDoubleFrame(gap: 2).stroke(skin.accent.opacity(0.8), lineWidth: 0.8))
                .overlay(alignment: .topLeading) {
                    FSRosette(ring: 0)
                        .stroke(skin.accent.opacity(0.8), lineWidth: 0.8)
                        .frame(width: 12, height: 12)
                        .padding(4)
                }
                .overlay(alignment: .topTrailing) {
                    FSRosette(ring: 0)
                        .stroke(skin.accent.opacity(0.8), lineWidth: 0.8)
                        .frame(width: 12, height: 12)
                        .padding(4)
                }
                .frame(height: 96)
                .padding(.horizontal, 8)
        case .iznik:
            SkyView(phase: .dhuhr, showsCelestial: true, fillsScreen: false, skylineFraction: 0.6)
                .frame(height: 96)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 0) {
                        FSTileStrip(height: 8)
                        ZStack {
                            FSArchRow(archWidth: 24, closed: true).fill(skin.ground)
                            FSArchRow(archWidth: 24, closed: false).stroke(skin.accent, lineWidth: 0.8)
                        }
                        .frame(height: 10)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    /// Three rows of the prayer list as bars; the middle one is the next prayer.
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { index in
                let isNext = index == 1
                HStack(spacing: 6) {
                    Capsule()
                        .fill(isNext ? skin.accent : skin.text.opacity(0.85))
                        .frame(width: 30, height: 5)
                    Spacer(minLength: 4)
                    Capsule()
                        .fill(isNext ? skin.accent : skin.secondary)
                        .frame(width: 20, height: 5)
                    Circle()
                        .strokeBorder(skin.accent, lineWidth: 1)
                        .background(Circle().fill(index == 0 ? skin.success : Color.clear))
                        .frame(width: 9, height: 9)
                }
                .padding(.horizontal, 8)
                .frame(height: 17)
                .background(isNext ? skin.emphasisFill : Color.clear)
                if index < 2 {
                    Rectangle()
                        .fill(skin.hairline)
                        .frame(height: 1)
                }
            }
        }
        .background(skin.panel)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(skin.hairline, lineWidth: 1)
        )
    }
}

/// Which appearance a skin preview card picks, and whether it is the chosen one. Pure, so it is unit tested.
enum SkinPreviewChoice {
    /// Tapping a skin's card picks the fixed appearance that always shows that skin.
    static func appearance(for skin: FSSkin) -> FSAppearance {
        switch skin {
        case .mihrab: return .dark
        case .iznik: return .light
        }
    }

    /// A card is marked as chosen only when its fixed appearance is stored. With Auto neither is.
    static func isChosen(_ skin: FSSkin, appearance: FSAppearance) -> Bool {
        appearance == SkinPreviewChoice.appearance(for: skin)
    }

    /// The short name under a card.
    static func title(for skin: FSSkin) -> String {
        switch skin {
        case .mihrab: return "Mihrab"
        case .iznik: return "Iznik"
        }
    }

    /// The line under the name.
    static func caption(for skin: FSSkin) -> String {
        switch skin {
        case .mihrab: return "Dark, night ink and gold"
        case .iznik: return "Light, white and cobalt"
        }
    }
}

#if DEBUG
struct SkinPreview_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 12) {
            SkinPreview(skin: .mihrab)
            SkinPreview(skin: .iznik)
        }
        .padding(20)
        .background(FSSkin.iznik.ground)
    }
}
#endif
