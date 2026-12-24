import SwiftUI

/// Themes: light, dark or following the sky outside, and sky wallpapers to save.
struct ThemesView: View {
    @AppStorage(FSAppearance.storageKey) private var appearance: FSAppearance = FSAppearance.defaultAppearance
    @State private var shareImage: SkySharedImage?
    @State private var renderingWallpaper: ThemeWallpaper?
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    FSScreenTitle("Themes", identifier: "themesTitle")
                    appearanceChoice
                }
                wallpapers
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .fsGround()
        .fsScreenTitle("Themes")
        .sheet(item: $shareImage) { item in
            QuranActivityView(items: [item.image])
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Light or dark

    private var appearanceChoice: some View {
        VStack(alignment: .leading, spacing: 14) {
            FSAdaptiveStack(alignment: .top, spacing: 12, stackedAlignment: .center, stackedSpacing: 20) {
                ForEach(FSAppearance.allCases) { choice in
                    appearanceCard(choice)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: appearance.label)
                    .font(.body.weight(.semibold))
                    .accessibilityIdentifier("appearanceLabel")
                Text(verbatim: ThemeText.appearanceNote)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .sensoryFeedback(.selection, trigger: appearance)
    }

    private func appearanceCard(_ choice: FSAppearance) -> some View {
        let isChosen = appearance == choice
        return Button {
            appearance = choice
        } label: {
            VStack(spacing: 8) {
                ThemePreview(appearance: choice)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? CGFloat(200) : CGFloat.infinity)
                    .overlay(chosenEdge(isChosen))
                Text(verbatim: choice.title)
                    .font(.body.weight(isChosen ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: choice.label))
        .accessibilityAddTraits(isChosen ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("appearance-\(choice.rawValue)")
    }

    private func chosenEdge(_ isChosen: Bool) -> some View {
        RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous)
            .strokeBorder(isChosen ? FSColor.accent : FSColor.hairline, lineWidth: isChosen ? 3 : 1)
    }

    // MARK: - Wallpapers

    private var wallpapers: some View {
        VStack(alignment: .leading, spacing: 12) {
            FSGroupTitle("Wallpapers for your phone")
            Text(verbatim: ThemeText.wallpaperNote)
                .font(.subheadline)
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            FSAdaptiveStack(alignment: .top, spacing: 12, stackedAlignment: .center, stackedSpacing: 20) {
                ForEach(ThemeWallpaper.allCases) { wallpaper in
                    wallpaperCard(wallpaper)
                }
            }
        }
    }

    private func wallpaperCard(_ wallpaper: ThemeWallpaper) -> some View {
        VStack(spacing: 8) {
            wallpaper.sky
                .aspectRatio(ThemeWallpaper.pixelSize.width / ThemeWallpaper.pixelSize.height, contentMode: .fit)
                .frame(maxWidth: typeSize.isAccessibilitySize ? CGFloat(200) : CGFloat.infinity)
                .clipShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
                .accessibilityHidden(true)
            Text(verbatim: wallpaper.title)
                .font(.body)
            Button {
                save(wallpaper)
            } label: {
                Group {
                    if renderingWallpaper == wallpaper {
                        ProgressView()
                            .tint(FSColor.onAccent)
                    } else {
                        Text("Save")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .foregroundStyle(FSColor.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(FSColor.accent, in: Capsule())
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(renderingWallpaper != nil)
            .accessibilityLabel(Text(verbatim: "Save \(wallpaper.title) wallpaper"))
            .accessibilityIdentifier("wallpaperSave-\(wallpaper.rawValue)")
        }
        .frame(maxWidth: .infinity)
    }

    private func save(_ wallpaper: ThemeWallpaper) {
        renderingWallpaper = wallpaper
        Task { @MainActor in
            // Lets the button show its progress before the render runs.
            await Task.yield()
            let image = SkyImageRenderer.render(wallpaper.sky, pixels: ThemeWallpaper.pixelSize)
            renderingWallpaper = nil
            if let image {
                shareImage = SkySharedImage(image: image)
            }
        }
    }
}

/// The three wallpaper skies.
enum ThemeWallpaper: String, CaseIterable, Identifiable {
    case night
    case sunset
    case dawn

    /// iPhone Pro Max screen size in pixels.
    static let pixelSize = CGSize(width: 1290, height: 2796)

    var id: String { rawValue }

    var title: String {
        switch self {
        case .night: return "Night"
        case .sunset: return "Sunset"
        case .dawn: return "Dawn"
        }
    }

    var phase: Prayer {
        switch self {
        case .night: return .isha
        case .sunset: return .maghrib
        case .dawn: return .fajr
        }
    }

    var sky: WorldStill {
        WorldStill(prayer: phase, showsLights: true)
    }
}

/// The words on the Themes screen that say what each choice changes.
enum ThemeText {
    static let appearanceNote = "On Auto the page is light from Dhuhr until Maghrib and dark for the rest of the day."
    static let wallpaperNote = "Save opens the share sheet. Choose Save Image to keep it in Photos."
}
