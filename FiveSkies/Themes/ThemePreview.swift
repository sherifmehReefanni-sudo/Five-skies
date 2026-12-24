import SwiftUI

/// A small picture of the app under one choice, drawn with the living background itself: the bright
/// page of the day, the night page, or half of each for Auto. The page below holds plain bars, so
/// nothing here needs to be read.
struct ThemePreview: View {
    let appearance: FSAppearance

    /// The picture is drawn at the size of a phone and made small, so the sun and the horizon keep
    /// the proportions they have on the real screen.
    private static let phone = CGSize(width: 390, height: 640)

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                switch appearance {
                case .light:
                    page(.iznik)
                case .dark:
                    page(.mihrab)
                case .auto:
                    page(.mihrab)
                    page(.iznik)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: Self.phone.width / 2)
                        }
                }
            }
            .frame(width: Self.phone.width, height: Self.phone.height)
            .scaleEffect(proxy.size.width / Self.phone.width, anchor: .topLeading)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .aspectRatio(Self.phone.width / Self.phone.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        .accessibilityHidden(true)
    }

    private func page(_ skin: FSSkin) -> some View {
        ZStack(alignment: .topLeading) {
            WorldPicture(numbers: Self.numbers(for: skin), time: 4, size: Self.phone)
            VStack(alignment: .leading, spacing: 30) {
                bar(skin.text, width: 210)
                bar(skin.secondary, width: 290)
                bar(skin.secondary, width: 250)
                bar(skin.accent, width: 130)
            }
            .padding(.leading, 40)
            .padding(.top, 420)
        }
        .frame(width: Self.phone.width, height: Self.phone.height)
    }

    private func bar(_ color: Color, width: CGFloat) -> some View {
        Capsule().fill(color).frame(width: width, height: 16)
    }

    /// The sky and page of midday for the day, of the night prayer for the night.
    static func numbers(for skin: FSSkin) -> WorldNumbers {
        let stage = WorldStage(
            width: Double(phone.width), height: Double(phone.height), topInset: 0, bottomInset: 0,
            phase: skin.isDark ? .isha : .dhuhr, isDayGround: !skin.isDark)
        return WorldShot.page(stage, sunY: 200, radius: 84, groundTop: 350).numbers
    }
}

#if DEBUG
struct ThemePreview_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 12) {
            ForEach(FSAppearance.allCases) { ThemePreview(appearance: $0) }
        }
        .padding(20)
    }
}
#endif
