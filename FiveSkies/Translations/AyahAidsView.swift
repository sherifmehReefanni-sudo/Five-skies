import SwiftUI

/// The reading aids under an ayah (FABLE R1, Nov 28): its transliteration, then its meaning, as
/// Quran Foundation gives them. The one shared place every screen uses, so no screen shows the
/// Arabic alone. Each line follows its switch in the Reading sheet, so the user can still turn
/// them off. Credits go once per screen with `AyahAidsCredits`.
struct AyahAidsView: View {
    let sura: Int
    let ayah: Int
    /// Previews may shorten the drawing (never the string), like the Arabic above them.
    var lineLimit: Int? = nil
    /// Shows `AyahAidsNotice` under this ayah. Only for screens with a single ayah; screens
    /// with a list place one `AyahAidsNotice` themselves, once.
    var showsNotice: Bool = false

    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsNotice {
                AyahAidsNotice()
            }
            if let line = translations.transliteration(for: sura, aya: ayah) {
                AyahTransliterationText(text: line)
                    .lineLimit(lineLimit)
            }
            if showsTranslation, let meaning = translations.text(for: sura, aya: ayah) {
                AyahTranslationText(text: meaning)
                    .lineLimit(lineLimit)
            } else if showsTranslation, translations.isDownloadingAny {
                Text("Downloading the meaning")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
            }
        }
    }
}

/// An ayah's stored Arabic, whole, then its aids. For screens other than the reader, which
/// draws its own Arabic for follow-along and uses `AyahAidsView` under it.
struct QuranAyahWithAids: View {
    let ayah: Ayah
    var arabicSize: CGFloat = 26
    var lineLimit: Int? = nil
    /// See `AyahAidsView.showsNotice`.
    var showsNotice: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: ayah.displayText)
                .font(QuranPalette.arabicFont(size: arabicSize))
                .lineSpacing(arabicSize * 0.5)
                .foregroundStyle(QuranPalette.arabicText)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: lineLimit == nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
                .quranSpeechLanguage("ar")
                .arabicSpeech(ayah.displayText)
                // No word of an ayah is ever broken in the middle.
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            AyahAidsView(sura: ayah.sura, ayah: ayah.number, lineLimit: lineLimit, showsNotice: showsNotice)
        }
    }
}

/// The credit lines for the aids shown on a screen.
struct AyahAidsCredits: View {
    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation

    var body: some View {
        VStack(spacing: 6) {
            TransliterationAttributionFooter()
            if showsTranslation, let loaded = translations.loaded {
                TranslationAttributionFooter(summary: loaded.summary, needsRefresh: translations.needsRefresh(loaded.summary))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Missing aids (round D1)

/// Pure rules for the reading aids that are switched on but not on the device.
/// An aid the user turned off in the Reading sheet never counts as missing.
enum ReadingAidsGap {
    enum Notice: Equatable {
        case none
        case missing(meaning: Bool, transliteration: Bool)
        case downloading
        case failed
    }

    /// What the one notice of a screen shows. Nothing when no relay is set up (tests,
    /// screenshots), because then nothing can be downloaded.
    static func notice(
        connected: Bool,
        meaningOn: Bool,
        meaningReady: Bool,
        transliterationOn: Bool,
        transliterationReady: Bool,
        downloading: Bool,
        failed: Bool
    ) -> Notice {
        guard connected else { return .none }
        let meaning = meaningOn && !meaningReady
        let transliteration = transliterationOn && !transliterationReady
        guard meaning || transliteration else { return .none }
        if downloading {
            return .downloading
        }
        if failed {
            return .failed
        }
        return .missing(meaning: meaning, transliteration: transliteration)
    }

    static func message(meaning: Bool, transliteration: Bool) -> String {
        if meaning && transliteration {
            return "Meaning and transliteration are not downloaded yet."
        }
        if meaning {
            return "The meaning is not downloaded yet."
        }
        return "The transliteration is not downloaded yet."
    }

    static let downloadingMessage = "Downloading"
    static let failedMessage = "Could not download. Check your connection and try again."

    enum Step: Equatable {
        /// First run never happened: turn both aids on and download them.
        case fullSetup
        case meaning
        case transliteration
    }

    /// What a screen may fetch when it opens. After the first-run setup, only the aids
    /// that are still switched on; the switches themselves are never changed.
    static func steps(setupDone: Bool, meaningOn: Bool, transliterationOn: Bool) -> [Step] {
        guard setupDone else { return [.fullSetup] }
        var steps: [Step] = []
        if meaningOn {
            steps.append(.meaning)
        }
        if transliterationOn {
            steps.append(.transliteration)
        }
        return steps
    }
}

extension TranslationStore {
    /// Downloads the reading aids that are switched on but missing, and changes no switch.
    /// Only when the first-run setup has never run does it do that setup (`turnOnReadingAids`).
    /// Kept here, not in TranslationStore.swift, because of round D1 file ownership.
    @MainActor
    func fillMissingReadingAids(defaults readingDefaults: UserDefaults = .standard) async {
        let meaningOn = readingDefaults.object(forKey: ReadingPreferences.showsTranslationKey) as? Bool
            ?? ReadingPreferences.defaultShowsTranslation
        let steps = ReadingAidsGap.steps(
            setupDone: readingDefaults.bool(forKey: Self.readingAidsSetupKey),
            meaningOn: meaningOn,
            transliterationOn: showsTransliteration
        )
        if steps.contains(.fullSetup) {
            await turnOnReadingAids(defaults: readingDefaults)
            if isConnected {
                readingDefaults.set(true, forKey: Self.readingAidsSetupKey)
            }
            return
        }
        // Load what is already on the device first, so a copy downloaded earlier is used.
        await start()
        if steps.contains(.meaning), isConnected {
            let hasSelected = selectedID.map { isDownloaded($0) } ?? false
            if !hasSelected {
                if let first = downloaded.first {
                    select(first.id)
                } else {
                    await loadCatalog()
                    if let info = Self.defaultEnglish(in: catalog) {
                        // `download` itself does nothing while this one is already downloading.
                        download(info)
                    }
                }
            }
        }
        if steps.contains(.transliteration) {
            await ensureTransliteration()
        }
    }
}

/// One calm line for a screen whose aids are switched on but not downloaded, with a button
/// that gets them. Place it once per screen, not under every ayah.
struct AyahAidsNotice: View {
    @EnvironmentObject private var translations: TranslationStore
    @AppStorage(ReadingPreferences.showsTranslationKey) private var showsTranslation: Bool = ReadingPreferences.defaultShowsTranslation
    @State private var isWorking = false

    init() {}

    private var isDownloading: Bool {
        if isWorking || translations.isDownloadingAny {
            return true
        }
        if case .some(.downloading) = translations.transliterationActivity {
            return true
        }
        return false
    }

    private var hasFailed: Bool {
        if case .some(.failed) = translations.transliterationActivity {
            return true
        }
        if case .failed = translations.catalogState {
            return true
        }
        return translations.activity.values.contains { value in
            if case .failed = value {
                return true
            }
            return false
        }
    }

    private var notice: ReadingAidsGap.Notice {
        let meaningReady = translations.loaded != nil
            || (translations.selectedID.map { translations.isDownloaded($0) } ?? false)
        return ReadingAidsGap.notice(
            connected: translations.isConnected,
            meaningOn: showsTranslation,
            meaningReady: meaningReady,
            transliterationOn: translations.showsTransliteration,
            transliterationReady: translations.transliterationSummary != nil,
            downloading: isDownloading,
            failed: hasFailed
        )
    }

    var body: some View {
        switch notice {
        case .none:
            EmptyView()
        case .downloading:
            HStack(spacing: 10) {
                ProgressView()
                    .tint(FSColor.accent)
                Text(ReadingAidsGap.downloadingMessage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("aidsNoticeDownloading")
        case .missing(let meaning, let transliteration):
            row(text: ReadingAidsGap.message(meaning: meaning, transliteration: transliteration), button: "Get them")
        case .failed:
            row(text: ReadingAidsGap.failedMessage, button: "Try again")
        }
    }

    private func row(text: String, button: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(verbatim: text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
            Button {
                get()
            } label: {
                Text(verbatim: button)
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(MorePalette.gold)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("aidsNoticeGet")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aidsNotice")
    }

    private func get() {
        guard !isWorking else { return }
        isWorking = true
        Task { @MainActor in
            await translations.fillMissingReadingAids()
            isWorking = false
        }
    }
}
