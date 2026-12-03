import SwiftUI

/// "Words used in the app": every glossary term A to Z with its plain meaning, searchable.
/// Has no NavigationStack of its own; push it, or wrap it in one for a sheet.
struct GlossaryView: View {
    @State private var query = ""

    init() {}

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    MoreScreenTitle(text: "Words used in the app", identifier: "glossary")
                    Text("Plain meanings of the words you will see in Five Skies. Where a word has a dotted line under it, tap it to see its meaning.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    GlossaryNarrationNotice()
                }
                .padding(.bottom, 4)

                let sections = GlossaryTerm.sections(matching: query)
                if sections.isEmpty {
                    Text("No words match your search.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .padding(.top, 8)
                        .accessibilityIdentifier("glossaryEmpty")
                } else {
                    ForEach(sections) { section in
                        MoreCaption(text: section.letter)
                            .padding(.top, 6)
                            .padding(.leading, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(section.terms) { term in
                            GlossaryRow(term: term)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .moreSkyBackground(.more)
        .background(GlossaryRecitationLink())
        .onDisappear {
            // A definition being read stops when the glossary closes.
            let player = NarrationPlayer.shared
            if let source = player.sourceID, source.hasPrefix(ListenMoreText.glossarySourcePrefix) {
                player.stop()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search words"
        )
    }
}

/// One word and its meaning on a glass card. The text is read by VoiceOver as one element;
/// the small speaker beside it reads the meaning aloud in English.
private struct GlossaryRow: View {
    let term: GlossaryTerm

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: term.title)
                    .font(.headline.weight(.heavy))
                Text(verbatim: term.meaning)
                    .font(.subheadline)
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("glossary-\(term.rawValue)")
            GlossaryListenButton(term: term)
        }
        .foregroundStyle(FSColor.text)
        .multilineTextAlignment(.leading)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.light, cornerRadius: 18)
    }
}

/// The speaker on a glossary row: reads that word's meaning (never the word itself, which is
/// a transliteration) with the iPhone voice. Tap again to stop.
private struct GlossaryListenButton: View {
    let term: GlossaryTerm

    @ObservedObject private var player = NarrationPlayer.shared

    var body: some View {
        let source = ListenMoreText.glossarySourceID(term.rawValue)
        let segments = ListenMoreText.glossarySegments(meaning: term.meaning)
        let isActive = player.isActive(for: source)
        if !segments.isEmpty {
            Button {
                if isActive {
                    player.stop()
                } else {
                    player.play(source: source, segments: segments)
                }
            } label: {
                Image(systemName: isActive ? "stop.fill" : "speaker.wave.2")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: isActive ? "Stop" : "Listen to the definition"))
            .accessibilityIdentifier("listen-glossary-\(term.rawValue)")
        }
    }
}

/// The player's one line when no English voice is installed, shown once at the top.
private struct GlossaryNarrationNotice: View {
    @ObservedObject private var player = NarrationPlayer.shared

    var body: some View {
        if let notice = player.notice {
            Text(verbatim: notice)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("glossaryNarrationNotice")
        }
    }
}

/// Hands the app's recitation player to the narrator, so the two never play together
/// (the same link the shared Listen button makes).
private struct GlossaryRecitationLink: View {
    @EnvironmentObject private var recitation: ListenPlayer

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                NarrationPlayer.shared.attach(recitation: recitation)
            }
    }
}
