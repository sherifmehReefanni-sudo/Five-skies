import SwiftUI

/// The image sizes an ayah card can be shared at.
enum ShareCardFormat: String, CaseIterable, Identifiable {
    case story
    case square
    case wallpaper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .story: return "Story"
        case .square: return "Square"
        case .wallpaper: return "Wallpaper"
        }
    }

    var pixelSize: CGSize {
        switch self {
        case .story: return CGSize(width: 1080, height: 1920)
        case .square: return CGSize(width: 1080, height: 1080)
        case .wallpaper: return CGSize(width: 1290, height: 2796)
        }
    }

    /// The layout size in points; the image is rendered at 3x this.
    var pointSize: CGSize {
        SkyImageRenderer.pointSize(forPixels: pixelSize)
    }

    /// Where the text block starts and ends, as fractions of the height.
    /// The wallpaper starts lower to leave room for the lock screen clock.
    var textBand: (top: CGFloat, bottom: CGFloat) {
        switch self {
        case .story: return (0.14, 0.66)
        case .square: return (0.08, 0.68)
        case .wallpaper: return (0.3, 0.7)
        }
    }

    /// The text block of a card that also carries the meaning: a little taller, so more
    /// ayahs fit whole. It still ends above the app mark.
    var meaningTextBand: (top: CGFloat, bottom: CGFloat) {
        switch self {
        case .story: return (0.12, 0.76)
        case .square: return (0.06, 0.84)
        case .wallpaper: return (0.3, 0.74)
        }
    }

    /// The Arabic size before any shrinking to fit.
    var arabicSize: CGFloat {
        switch self {
        case .story: return 34
        case .square: return 28
        case .wallpaper: return 36
        }
    }

    /// Whether this card can carry the ayah with its whole meaning, and at which sizes.
    func meaningDecision(arabic: String, meaning: String, credit: String) -> ShareCardMeaningFit.Decision {
        let inner = ShareCardMeaningFit.panelInnerSize(cardSize: pointSize, band: meaningTextBand)
        return ShareCardMeaningFit.decide(
            arabicCharacters: arabic.count,
            meaning: meaning,
            credit: credit,
            width: inner.width,
            height: inner.height,
            baseArabicSize: arabicSize
        )
    }
}

/// The meaning drawn on a card: the translation's text for the ayah, whole, its credit line
/// and the sizes it fits at.
struct ShareCardMeaning: Equatable {
    let text: String
    let credit: String
    let plan: ShareCardMeaningFit.Plan
}

/// The card itself: sky, skyline, the ayah as stored, its reference and the app mark.
/// Laid out at the format's point size, both for the preview and for the rendered image.
struct ShareCardArt: View {
    let text: String
    let reference: String
    let sky: Prayer
    let format: ShareCardFormat
    /// Nil draws the card as it always was: the Arabic and its reference.
    var meaning: ShareCardMeaning? = nil

    var body: some View {
        let size = format.pointSize
        let band = meaning == nil ? format.textBand : format.meaningTextBand
        let fontSize = meaning?.plan.arabicSize ?? format.arabicSize
        let ink = Color(hex: WorldSky.of(sky).ink)
        // Dark words on Asr's amber, light words on the others.
        let isLight = WorldSky.of(sky).ink == 0xFFFFFF
        return ZStack(alignment: .top) {
            // Never a sun or a star behind an ayah.
            WorldStill(prayer: sky, showsLights: false)
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: size.height * band.top)
                VStack(spacing: meaning == nil ? 14 : ShareCardMeaningFit.spacing) {
                    Text(verbatim: text)
                        .font(QuranPalette.arabicFont(size: fontSize))
                        .lineSpacing(fontSize * 0.35)
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .environment(\.layoutDirection, .rightToLeft)
                        .quranSpeechLanguage("ar")
                        .shadow(color: Color.black.opacity(isLight ? 0.45 : 0), radius: 6, y: 2)
                    if let meaning {
                        // Whole and at its planned size: it takes the height it needs and is never cut.
                        Text(verbatim: meaning.text)
                            .font(.system(size: meaning.plan.meaningSize, weight: .medium))
                            .lineSpacing(ShareCardMeaningFit.meaningLineSpacing)
                            .foregroundStyle(ink.opacity(0.94))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .environment(\.layoutDirection, .leftToRight)
                            .shadow(color: Color.black.opacity(isLight ? 0.45 : 0), radius: 4, y: 1)
                    }
                    Text(verbatim: reference)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(isLight ? Color(hex: 0xFFE9B8) : ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let meaning {
                        Text(verbatim: meaning.credit)
                            .font(.system(size: ShareCardMeaningFit.creditSize, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.82))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .padding(ShareCardMeaningFit.panelPadding)
                .frame(height: size.height * (band.bottom - band.top))
                .background(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(isLight ? Color(hex: FSSkin.mihrab.palette.ground, opacity: 0.42) : Color.white.opacity(0.34))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                )
                .padding(.horizontal, ShareCardMeaningFit.panelMargin)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Five Skies")
                        .font(.system(size: 13, weight: .heavy))
                }
                .foregroundStyle(Color(hex: WorldStill.footInk(for: sky)))
                .padding(.bottom, size.height * 0.03)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// The "Share as image" sheet: a live preview, a sky, a format and the Share button.
struct ShareCardView: View {
    /// Above this many characters the card gets small text, so sharing as text is suggested.
    static let longAyahLength = 300

    let ayah: Ayah
    let sura: Sura

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var translations: TranslationStore
    @State private var includeMeaning = true
    @State private var sky: Prayer = .isha
    @State private var format: ShareCardFormat = .story
    @State private var shareImage: SkySharedImage?
    @State private var isRendering = false

    init(ayah: Ayah, sura: Sura) {
        self.ayah = ayah
        self.sura = sura
    }

    private var reference: String {
        "\(sura.transliteratedName) \(sura.number):\(ayah.number)"
    }

    private var isLong: Bool {
        ayah.displayText.count > Self.longAyahLength
    }

    /// The selected translation's text for this exact ayah, as the reader shows it
    /// (footnote markers removed by the reader's own function, nothing else changed).
    /// Nil when no translation for this ayah is on the device.
    private var meaningText: String? {
        guard let stored = translations.text(for: ayah.sura, aya: ayah.number) else { return nil }
        let shown = TranslationText.removingFootnotes(stored)
        return shown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : shown
    }

    /// The app's own credit line for the selected translation, as under the reader.
    private var meaningCredit: String? {
        guard let summary = translations.loaded?.summary else { return nil }
        return TranslationText.attribution(name: summary.name, authorName: summary.authorName)
    }

    /// The fit or drop decision for the chosen format. Nil when there is no meaning to show.
    private var meaningDecision: ShareCardMeaningFit.Decision? {
        guard let text = meaningText, let credit = meaningCredit else { return nil }
        return format.meaningDecision(arabic: ayah.displayText, meaning: text, credit: credit)
    }

    private var cardMeaning: ShareCardMeaning? {
        guard includeMeaning, let text = meaningText, let credit = meaningCredit,
              let plan = meaningDecision?.plan else { return nil }
        return ShareCardMeaning(text: text, credit: credit, plan: plan)
    }

    /// The same text the reader shows: ayah 1 without the basmala where it is a header.
    private var art: ShareCardArt {
        ShareCardArt(text: ayah.displayText, reference: reference, sky: sky, format: format, meaning: cardMeaning)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    preview
                    if isLong {
                        Text("This ayah is long. Sharing as text works better.")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MorePalette.goldLight)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("shareCardLongNote")
                    }
                    meaningChoice
                    swatches
                    formats
                    shareButton
                }
                .foregroundStyle(FSColor.text)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Share")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("shareCardTitle")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("shareCardDone")
                }
            }
        }
        .sheet(item: $shareImage) { item in
            QuranActivityView(items: [item.image])
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Preview

    private var preview: some View {
        let size = format.pointSize
        let height: CGFloat = 400
        let scale = min(height / size.height, 320 / size.width)
        return art
            .environment(\.ambientMotionEnabled, false)
            .environment(\.colorScheme, .dark)
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 22 * scale + 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22 * scale + 6, style: .continuous)
                    .strokeBorder(FSColor.hairline, lineWidth: 1)
            )
            .background {
                // Under the picture, so the shadow is not worked out from the whole card.
                RoundedRectangle(cornerRadius: 22 * scale + 6, style: .continuous)
                    .fsFill(Color.black, shadow: Color.black.opacity(0.4), radius: 18, y: 12)
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Card preview, \(reference)"))
            .accessibilityIdentifier("shareCardPreview")
    }

    // MARK: - Choices

    /// "Include the meaning": only when this ayah's meaning is on the device.
    @ViewBuilder
    private var meaningChoice: some View {
        if meaningText != nil, meaningCredit != nil {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $includeMeaning) {
                    Text("Include the meaning")
                        .font(.headline)
                        .foregroundStyle(FSColor.text)
                }
                .tint(FSColor.accent)
                .frame(minHeight: 44)
                .accessibilityIdentifier("shareIncludeMeaning")
                if includeMeaning, meaningDecision == ShareCardMeaningFit.Decision.tooLong {
                    Text("This ayah is too long to fit with its meaning.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("shareMeaningTooLongNote")
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(FSColor.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(FSColor.hairline, lineWidth: 1)
            )
        }
    }

    private var swatches: some View {
        VStack(alignment: .leading, spacing: 8) {
            MoreCaption(text: "Sky")
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                ForEach(Prayer.allCases) { prayer in
                    let selected = prayer == sky
                    Button {
                        sky = prayer
                    } label: {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: WorldSky.of(prayer).widgetColors,
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 44, height: 44)
                            .overlay(Circle().strokeBorder(selected ? FSColor.accent : FSColor.hairline, lineWidth: selected ? 3 : 1))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleButtonStyle(pressedScale: 0.92))
                    .accessibilityLabel(Text("\(prayer.displayName) sky"))
                    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
                    .accessibilityIdentifier("shareSky-\(prayer.rawValue)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var formats: some View {
        VStack(alignment: .leading, spacing: 8) {
            MoreCaption(text: "Format")
                .accessibilityAddTraits(.isHeader)
            FSAdaptiveStack(spacing: 8) {
                ForEach(ShareCardFormat.allCases) { item in
                    let selected = item == format
                    Button {
                        format = item
                    } label: {
                        Text(item.title)
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(selected ? FSColor.onAccent : FSColor.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                Capsule().fill(selected ? FSColor.accent : FSColor.panel)
                            )
                            .overlay(Capsule().strokeBorder(FSColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
                    .accessibilityIdentifier("shareFormat-\(item.rawValue)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shareButton: some View {
        Button(action: share) {
            Group {
                if isRendering {
                    ProgressView()
                        .tint(MorePalette.ink)
                } else {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.headline.weight(.heavy))
                }
            }
            .foregroundStyle(MorePalette.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(MorePalette.goldGradient))
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isRendering)
        .accessibilityIdentifier("shareCardShare")
    }

    private func share() {
        isRendering = true
        let card = art
        let pixels = format.pixelSize
        Task { @MainActor in
            await Task.yield()
            let image = SkyImageRenderer.render(card, pixels: pixels)
            isRendering = false
            if let image {
                shareImage = SkySharedImage(image: image)
            }
        }
    }
}
