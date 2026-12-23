import SwiftUI

/// Where a "Go to number" or a saved row leads.
struct HadithTarget: Hashable, Identifiable {
    let collection: String
    let collectionTitle: String
    let number: String

    var id: String { HadithBookmark.key(collection: collection, number: number) }
}

/// The Hadith home (H4, H8): Sahih al-Bukhari and Sahih Muslim, each with its hadith count as the API
/// gives it, "Continue where you left off", "Go to hadith number", then the saved hadith and the
/// sunnah.com credit. Pushed inside the Learn tab's NavigationStack.
struct HadithHomeView: View {
    let provider: (any HadithProviding)?

    /// English titles from the API, by collection name. Until loaded the plain fallback names show.
    @State private var titles: [String: String] = [:]
    /// Hadith counts as the API gives them, by collection name.
    @State private var counts: [String: Int] = [:]
    @State private var resume: [String: HadithResume] = [:]
    @State private var saved: [HadithBookmark] = []
    @State private var target: HadithTarget?

    init(provider: (any HadithProviding)?) {
        self.provider = provider
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Hadith", identifier: "hadithTitle")

                if let provider {
                    ForEach(HadithCatalog.shown, id: \.self) { name in
                        collectionCard(name: name, provider: provider)
                    }

                    // Sahih al-Bukhari's Book of Tafsir, by surah as sunnah.com groups it.
                    NavigationLink {
                        HadithTafsirPickerView(provider: provider, collectionTitle: title(HadithTafsirSource.collection))
                            .miniPlayer()
                    } label: {
                        HadithRowLabel(title: HadithTafsirCopy.homeTitle, detail: HadithTafsirCopy.entryCaption)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("hadithTafsirBySurah")

                    MoreCaption(text: "Saved")
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    if saved.isEmpty {
                        Text("Hadith you save show here.")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .accessibilityIdentifier("hadithSavedEmpty")
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(saved.enumerated()), id: \.element.id) { index, bookmark in
                                Button {
                                    target = HadithTarget(
                                        collection: bookmark.collection,
                                        collectionTitle: bookmark.collectionTitle,
                                        number: bookmark.number
                                    )
                                } label: {
                                    HadithRowLabel(title: bookmark.reference, detail: nil)
                                }
                                .buttonStyle(PressScaleButtonStyle())
                                .accessibilityIdentifier("hadithSaved-\(index)")
                            }
                        }
                    }
                } else {
                    HadithMessageCard(text: HadithCopy.needsConnection, symbol: "wifi", identifier: "hadithUnavailable")
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hadithHomeCredit")
                    .padding(.top, 8)
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hadithHome")
        .navigationDestination(item: $target) { destination in
            if let provider {
                HadithDetailView(
                    provider: provider,
                    collection: destination.collection,
                    collectionTitle: destination.collectionTitle,
                    number: destination.number
                )
                .miniPlayer()
            }
        }
        .onAppear {
            saved = provider?.savedHadith() ?? []
            refreshResume()
        }
        .task {
            await loadTitles()
        }
    }

    private func title(_ name: String) -> String {
        titles[name] ?? HadithCatalog.fallbackTitle(name)
    }

    private func collectionCard(name: String, provider: any HadithProviding) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                HadithBooksView(provider: provider, collection: name, collectionTitle: title(name))
                    .miniPlayer()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "books.vertical")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(FSColor.accentSmallText)
                        .frame(minWidth: 32)
                        .accessibilityHidden(true)
                    Text(verbatim: title(name))
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(FSColor.secondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithCollection-\(name)")

            if let count = counts[name] {
                Text(verbatim: HadithLibraryText.hadithCount(count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityIdentifier("hadithCount-\(name)")
            }

            if let last = resume[name] {
                HadithContinueRow(
                    reference: HadithLibraryText.reference(collectionTitle: title(name), number: last.number),
                    identifier: "hadithContinue-\(name)"
                ) {
                    target = HadithTarget(collection: name, collectionTitle: title(name), number: last.number)
                }
            }

            HadithGoToField(collection: name, collectionTitle: title(name), identifierPrefix: "hadithGoTo") { number in
                target = HadithTarget(collection: name, collectionTitle: title(name), number: number)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .accessibilityElement(children: .contain)
    }

    private func refreshResume() {
        guard let provider else { return }
        var found: [String: HadithResume] = [:]
        for name in HadithCatalog.shown {
            if let last = provider.lastOpened(collection: name) {
                found[name] = last
            }
        }
        resume = found
    }

    /// One collection call each, served from the device copy after the first time.
    @MainActor
    private func loadTitles() async {
        guard let provider else { return }
        for name in HadithCatalog.shown where titles[name] == nil {
            guard let info = try? await provider.collection(name) else { continue }
            guard !Task.isCancelled else { return }
            if let english = info.englishTitle {
                titles[name] = english
            }
            if let count = HadithLibraryText.availableCount(info) {
                counts[name] = count
            }
        }
    }
}
