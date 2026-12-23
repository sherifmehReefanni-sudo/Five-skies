import SwiftUI

/// Opens a small popover with the plain meaning of a word, and a link to the full glossary
/// (plan N3), when the view is tapped.
private struct ExplainsTermModifier: ViewModifier {
    let term: GlossaryTerm

    @State private var isShowing = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture {
                isShowing = true
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Explains this word"))
            .accessibilityAction {
                isShowing = true
            }
            .popover(isPresented: $isShowing) {
                GlossaryPopover(term: term)
            }
    }
}

extension View {
    /// Makes the whole view open the plain meaning of `term` on tap.
    func explainsTerm(_ term: GlossaryTerm) -> some View {
        modifier(ExplainsTermModifier(term: term))
    }

    /// As above; leaves the view unchanged when `term` is nil.
    @ViewBuilder
    func explainsTerm(_ term: GlossaryTerm?) -> some View {
        if let term = term {
            modifier(ExplainsTermModifier(term: term))
        } else {
            self
        }
    }
}

/// The compact popover: the word, its meaning, and a link to every word.
private struct GlossaryPopover: View {
    let term: GlossaryTerm

    @State private var showsGlossary = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: term.title)
                .font(.headline.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: term.meaning)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showsGlossary = true
            } label: {
                HStack(spacing: 4) {
                    Text("More words")
                    Image(systemName: "chevron.right")
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(MorePalette.gold)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("explainMoreWords")
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("explainPopover-\(term.rawValue)")
        .presentationCompactAdaptation(.popover)
        .sheet(isPresented: $showsGlossary) {
            GlossarySheet()
        }
    }
}

/// The glossary in its own navigation stack, for opening from a popover.
private struct GlossarySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GlossaryView()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .accessibilityIdentifier("glossaryDone")
                    }
                }
        }
    }
}
