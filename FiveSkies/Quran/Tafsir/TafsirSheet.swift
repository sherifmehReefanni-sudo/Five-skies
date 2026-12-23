import SwiftUI

/// The Tafsir sheet behind the ayah toolbar's Tafsir button (round E3): one ayah's commentary from
/// an English tafsir, shown as plain text with the tafsir's name and author as the API gives them.
///
/// The list and the commentary load when the sheet opens and live only as long as it does. Only the
/// chosen tafsir's id is remembered ("tafsir.selectedID"). Suggested detents: `[.medium, .large]`.
struct TafsirSheet: View {
    /// "Surah name · Ayah n", from the lead (`AyahToolbarText.title`).
    let title: String
    let sura: Int
    let ayah: Int
    let provider: (any TafsirProviding)?

    private enum LoadState {
        case loading
        case loaded(String)
        case failed(String)
    }

    private let selectionStore: TafsirSelectionStore

    @State private var tafsirs: [TafsirInfo] = []
    @State private var selected: TafsirInfo?
    @State private var state: LoadState = .loading
    /// Bumped by Try again and by picking another tafsir; restarts the load.
    @State private var request = 0
    /// Bumped when the person picks another tafsir; drives the selection haptic.
    @State private var pickCount = 0

    static let needsConnectionLine = "Tafsir needs a connection"

    init(
        title: String,
        sura: Int,
        ayah: Int,
        provider: (any TafsirProviding)?,
        selectionStore: TafsirSelectionStore = TafsirSelectionStore()
    ) {
        self.title = title
        self.sura = sura
        self.ayah = ayah
        self.provider = provider
        self.selectionStore = selectionStore
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if provider != nil, let selected {
                    sourceCard(selected)
                }
                listenButton
                content
                if provider != nil, let selected {
                    Text(verbatim: selected.creditLine)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                        .accessibilityIdentifier("tafsirCredit")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
        .foregroundStyle(FSColor.text)
        .quranSkyBackground()
        .accessibilityIdentifier("tafsirSheet")
        .sensoryFeedback(.selection, trigger: pickCount)
        .task(id: request) {
            await load()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tafsir")
                .font(.title2.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tafsirTitle")
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MorePalette.secondaryText)
                .accessibilityIdentifier("tafsirSubtitle")
        }
    }

    /// The tafsir's name and author, and the menu to switch to another English tafsir.
    private func sourceCard(_ info: TafsirInfo) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: info.name)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(QuranPalette.gold)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tafsirName")
                if let author = info.displayAuthor {
                    Text(verbatim: author)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("tafsirAuthor")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if tafsirs.count > 1 {
                picker
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
    }

    private var picker: some View {
        Menu {
            ForEach(tafsirs) { info in
                Button {
                    choose(info)
                } label: {
                    if info.id == selected?.id {
                        Label(info.name, systemImage: "checkmark")
                    } else {
                        Text(verbatim: info.name)
                    }
                }
            }
        } label: {
            Text("Change")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(MorePalette.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(MorePalette.goldGradient))
                .contentShape(Capsule())
        }
        .accessibilityLabel("Choose a tafsir")
        .accessibilityIdentifier("tafsirPicker")
    }

    // MARK: - Listen

    private var narrationSource: String? {
        guard provider != nil, let selected else { return nil }
        return ListenMoreText.tafsirSourceID(tafsirID: selected.id, sura: sura, ayah: ayah)
    }

    /// Reads the commentary shown below, as published, one paragraph at a time. Built when
    /// tapped from the text on screen; no audio and no text is stored. The button leaves the
    /// screen while another tafsir loads or the sheet closes, and that stops the voice.
    @ViewBuilder
    private var listenButton: some View {
        if let source = narrationSource, case .loaded(let text) = state {
            ListenMoreButton(
                title: "Listen in English",
                identifier: "listen-tafsir",
                source: source,
                segments: ListenMoreText.tafsirSegments(text: text)
            )
        }
    }

    // MARK: - States

    @ViewBuilder
    private var content: some View {
        if provider == nil {
            messageCard(Self.needsConnectionLine, symbol: "wifi", identifier: "tafsirUnavailable")
        } else {
            switch state {
            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                        .tint(FSColor.accent)
                    Text("Loading tafsir")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: FSRadius.medium)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tafsirLoading")
            case .failed(let message):
                VStack(alignment: .leading, spacing: 14) {
                    Text(message)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        request += 1
                    } label: {
                        Text("Try again")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(MorePalette.ink)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(MorePalette.goldGradient))
                    }
                    .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
                    .accessibilityIdentifier("tafsirRetry")
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: FSRadius.medium)
                .accessibilityIdentifier("tafsirError")
            case .loaded(let text):
                TafsirParagraphs(paragraphs: TafsirPlainText.paragraphs(text), source: narrationSource)
                    .textSelection(.enabled)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .moreGlass(.dark, cornerRadius: FSRadius.medium)
                    .accessibilityIdentifier("tafsirText")
            }
        }
    }

    private func messageCard(_ text: String, symbol: String, identifier: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(QuranPalette.gold)
                .accessibilityHidden(true)
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Loading

    private func choose(_ info: TafsirInfo) {
        guard info.id != selected?.id else { return }
        selected = info
        selectionStore.save(id: info.id)
        pickCount += 1
        request += 1
    }

    @MainActor
    private func load() async {
        guard let provider else { return }
        state = .loading
        do {
            if tafsirs.isEmpty {
                let list = try await provider.englishTafsirs()
                guard !Task.isCancelled else { return }
                tafsirs = list
            }
            let current = selected.flatMap { chosen in tafsirs.first(where: { $0.id == chosen.id }) }
            guard let pick = current ?? TafsirChoice.resolve(in: tafsirs, savedID: selectionStore.savedID) else {
                throw TafsirError.noEnglishTafsir
            }
            selected = pick
            let text = try await provider.commentary(tafsirID: pick.id, sura: sura, ayah: ayah)
            guard !Task.isCancelled else { return }
            state = .loaded(text)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            state = .failed(Self.message(for: error))
        }
    }

    static func message(for error: Error) -> String {
        if let relay = error as? RelayError {
            switch relay {
            case .transport:
                return "No connection. Try again when you are online."
            case .rateLimited:
                return "Too many requests. Try again in a minute."
            case .notConfigured:
                return needsConnectionLine
            default:
                break
            }
        }
        if let tafsir = error as? TafsirError {
            switch tafsir {
            case .noEnglishTafsir:
                return "No English tafsir is available right now. Try again later."
            case .empty:
                return "No commentary was found for this ayah."
            case .invalidAyah:
                break
            }
        }
        return "The tafsir could not be loaded. Try again."
    }
}

/// The commentary one paragraph at a time, with a soft highlight behind the paragraph the
/// voice is reading. The strings shown are the same ones as before narration was added.
private struct TafsirParagraphs: View {
    /// Split by the sheet, not here: this view redraws while the voice moves on.
    let paragraphs: [String]
    /// The narration source of this commentary, or nil when it cannot be read aloud.
    let source: String?

    @ObservedObject private var narration = NarrationPlayer.shared

    var body: some View {
        let spokenID = source.flatMap { narration.currentSegmentID(for: $0) }
        return LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                Text(verbatim: paragraph)
                    .font(.body)
                    .lineSpacing(6)
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .narrationHighlight(spokenID == ListenMoreText.tafsirParagraphID(index))
            }
        }
    }
}
