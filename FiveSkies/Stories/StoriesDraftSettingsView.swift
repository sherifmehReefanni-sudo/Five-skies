import SwiftUI

/// The owner's switch for unreviewed stories, with a few facts about the copy on this phone.
/// Shown as a sheet from Learn (long press on the line under the title) and from the Stories screen.
/// A Settings row can push it too: `StoriesDraftSettingsView(showsDone: false)`.
struct StoriesDraftSettingsView: View {
    let showsDone: Bool

    @ObservedObject private var store = StoriesStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var isChecking = false

    init(showsDone: Bool) {
        self.showsDone = showsDone
    }

    private var showDraftsBinding: Binding<Bool> {
        Binding(
            get: { store.showDrafts },
            set: { on in
                store.setShowDrafts(on)
                if on {
                    Task { await check() }
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MoreScreenTitle(text: "Draft content", identifier: "storiesDraftSettingsTitle")

                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: showDraftsBinding) {
                        Text("Show draft content")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(FSColor.text)
                    }
                    .tint(FSColor.accent)
                    .frame(minHeight: 44)
                    .disabled(store.launchedWithDrafts)
                    .accessibilityIdentifier("storiesShowDraftsToggle")
                    Text("Stories and lessons that a scholar has not reviewed yet. For checking only. Leave this off on any phone that is not yours.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: FSRadius.medium)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(statusLines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FSColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moreGlass(.dark, cornerRadius: FSRadius.medium)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("storiesDraftStatus")

                Button {
                    Task { await check() }
                } label: {
                    Text(isChecking ? "Checking" : "Check for new content")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .moreGlass(.light, cornerRadius: FSRadius.medium)
                }
                .buttonStyle(PressScaleButtonStyle())
                .disabled(isChecking || !store.isConnected)
                .accessibilityIdentifier("storiesCheckNow")

                if store.document != nil {
                    Button {
                        store.removeSavedCopy()
                    } label: {
                        Text("Remove the copy on this phone")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.text)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .moreGlass(.dark, cornerRadius: FSRadius.medium)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("storiesRemoveCopy")
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("storiesDraftSettings")
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(FSColor.accentSmallText)
                    .accessibilityIdentifier("storiesDraftSettingsDone")
                }
            }
        }
    }

    private var statusLines: [String] {
        StoriesStatusText.lines(
            document: store.document,
            isConnected: store.isConnected,
            lastChecked: store.lastChecked,
            launchedWithDrafts: store.launchedWithDrafts
        )
    }

    @MainActor
    private func check() async {
        guard !isChecking else { return }
        isChecking = true
        await store.refresh(force: true)
        isChecking = false
    }
}

/// Plain facts about the saved copy, for the owner. No story text.
enum StoriesStatusText {
    static func lines(
        document: StoriesDocument?,
        isConnected: Bool,
        lastChecked: Date?,
        launchedWithDrafts: Bool
    ) -> [String] {
        var lines: [String] = []
        if !isConnected {
            lines.append("No relay is set up in this build.")
        }
        if let document {
            lines.append(document.reviewed ? "Reviewed by a scholar." : StoriesGate.draftBanner)
            if !document.updated.isEmpty {
                lines.append("Content date: \(document.updated)")
            }
            lines.append("Stories on this phone: \(document.storyCount)")
            let bad = document.invalidRefCount()
            if bad > 0 {
                lines.append("References that cannot open: \(bad)")
            }
        } else {
            lines.append("No stories are saved on this phone.")
        }
        if let lastChecked {
            lines.append("Last checked: \(lastChecked.formatted(date: .abbreviated, time: .shortened))")
        }
        if launchedWithDrafts {
            lines.append("Drafts are on for this run by a launch setting.")
        }
        return lines
    }
}
