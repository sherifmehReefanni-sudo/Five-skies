import SwiftUI

/// Themes: choose the appearance (Auto, Light, Dark) and the app's sky, and save sky wallpapers.
struct ThemesView: View {
    @AppStorage(SkyTheme.storageKey) private var storedTheme: SkyTheme = SkyTheme.defaultTheme
    @AppStorage(FSAppearance.storageKey) private var appearance: FSAppearance = FSAppearance.defaultAppearance
    @State private var shareImage: SkySharedImage?
    @State private var renderingWallpaper: ThemeWallpaper?
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    /// Two cards a row, or one at the accessibility text sizes.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    /// The card shown as chosen: the `-FSTheme` screenshot choice when present, else the stored one.
    private var selectedTheme: SkyTheme {
        SkyTheme.launchTheme(in: SkyTheme.processArguments) ?? storedTheme
    }

    var body: some View {
        ZStack {
            // The page follows the skin. The theme and wallpaper previews below stay fixed pictures of skies.
            Color.clear
                .moreSkyBackground(.more)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MoreScreenTitle(text: "Themes", identifier: "themesTitle")
                    appearanceCard
                    MoreCaption(text: "App theme")
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(SkyTheme.allCases) { theme in
                            themeCard(theme)
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        MoreCaption(text: "Wallpapers for your phone")
                            .accessibilityAddTraits(.isHeader)
                        FSAdaptiveStack(alignment: .top, spacing: 12, stackedAlignment: .center) {
                            ForEach(ThemeWallpaper.allCases) { wallpaper in
                                wallpaperCard(wallpaper)
                            }
                        }
                        Text("Save opens the share sheet. Choose Save Image to keep it in Photos.")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MorePalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: FSRadius.large)
                    .background(
                        RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
                            .fill(FSColor.ground.opacity(0.92))
                    )
                    .padding(.top, 8)
                }
                .foregroundStyle(MorePalette.primaryText)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareImage) { item in
            QuranActivityView(items: [item.image])
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Appearance

    /// Auto, Light or Dark. Light is the Iznik skin and Dark is the Mihrab skin.
    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            MoreCaption(text: "Appearance")
                .accessibilityAddTraits(.isHeader)
            FSAdaptiveStack(alignment: .top, spacing: 12) {
                ForEach(FSSkin.allCases) { skin in
                    skinCard(skin)
                }
            }
            Picker("Appearance", selection: $appearance) {
                ForEach(FSAppearance.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("appearancePicker")
            // The two cards above show what Light and Dark look like; this line names the choice.
            Text(appearance.label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("appearanceLabel")
        }
        .padding(FSCardPadding.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.large)
        .sensoryFeedback(.selection, trigger: appearance)
    }

    /// A live picture of Today in one skin. Tapping it picks that skin for good; Auto stays on the picker.
    private func skinCard(_ skin: FSSkin) -> some View {
        let selected = SkinPreviewChoice.isChosen(skin, appearance: appearance)
        let shape = RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous)
        return Button {
            appearance = SkinPreviewChoice.appearance(for: skin)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SkinPreview(skin: skin)
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(MorePalette.ink)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(MorePalette.gold))
                                .padding(6)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(SkinPreviewChoice.title(for: skin))
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.primaryText)
                        .fsOneLine(minimumScale: 0.8)
                    Text(SkinPreviewChoice.caption(for: skin))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(FSColor.panel))
            .overlay(
                shape.strokeBorder(selected ? MorePalette.gold : FSColor.hairline, lineWidth: selected ? 2 : 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text("\(SkinPreviewChoice.title(for: skin)) appearance"))
        .accessibilityHint(Text(SkinPreviewChoice.caption(for: skin)))
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("skinCard-\(skin.rawValue)")
    }

    // MARK: - Theme cards

    private func themeCard(_ theme: SkyTheme) -> some View {
        let selected = theme == selectedTheme
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            storedTheme = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SkyView(phase: .maghrib, showsCelestial: true, themeOverride: theme, fillsScreen: false)
                    // Only the chosen sky is live, so one card moves at most, and only while in sight.
                    .ambientMotionPaused(!selected)
                    .ambientMotionWhileOnScreen(inScrollView: true)
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(MorePalette.ink)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(MorePalette.gold))
                                .padding(8)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.title)
                        .font(.subheadline.weight(.heavy))
                        .fsOneLine(minimumScale: 0.8)
                    Text(theme.caption)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if selected {
                    shape.fsFill(FSColor.panel, shadow: MorePalette.gold.opacity(0.3), radius: 14, y: 10)
                } else {
                    shape.fill(FSColor.panel)
                }
            }
            .overlay(
                shape.strokeBorder(selected ? MorePalette.gold : FSColor.hairline, lineWidth: selected ? 2 : 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityLabel(Text("\(theme.title) theme"))
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("themeCard-\(theme.rawValue)")
    }

    // MARK: - Wallpapers

    private func wallpaperCard(_ wallpaper: ThemeWallpaper) -> some View {
        VStack(spacing: 8) {
            wallpaper.sky
                .environment(\.ambientMotionEnabled, false)
                .aspectRatio(ThemeWallpaper.pixelSize.width / ThemeWallpaper.pixelSize.height, contentMode: .fit)
                .frame(maxWidth: typeSize.isAccessibilitySize ? CGFloat(160) : CGFloat.infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(FSColor.hairline, lineWidth: 1)
                )
                .accessibilityHidden(true)
            Text(wallpaper.title)
                .font(.footnote.weight(.heavy))
            Button {
                save(wallpaper)
            } label: {
                Group {
                    if renderingWallpaper == wallpaper {
                        ProgressView()
                            .tint(MorePalette.ink)
                    } else {
                        Text("Save")
                            .font(.footnote.weight(.heavy))
                    }
                }
                .foregroundStyle(MorePalette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(MorePalette.goldGradient))
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(renderingWallpaper != nil)
            .accessibilityLabel(Text("Save \(wallpaper.title) wallpaper"))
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

/// The three wallpaper skies, always drawn as living skies whatever the app theme.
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

    var sky: SkyView {
        SkyView(phase: phase, showsCelestial: true, themeOverride: .living, fillsScreen: false)
    }
}
