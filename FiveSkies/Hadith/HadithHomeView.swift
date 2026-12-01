import SwiftUI

/// Where a "Go to number" or a saved row leads.
struct HadithTarget: Hashable, Identifiable {
    let collection: String
    let collectionTitle: String
    let number: String

    var id: String { HadithBookmark.key(collection: collection, number: number) }
}

/// The Hadith home (H4, H8): Sahih al-Bukhari and Sahih Muslim, "Go to number" for each, the saved
/// hadith, and the sunnah.com credit. Pushed inside the Learn tab's NavigationStack.
struct HadithHomeView: View {
    let provider: (any HadithProviding)?

    /// English titles from the API, by collection name. Until loaded the plain fallback names show.
    @State private var titles: [String: String] = [:]
    @State private var numbers: [String: String] = [:]
    @State private var invalid: Set<String> = []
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

                    MoreCaption(text: "Saved")
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    if saved.isEmpty {
                        Text("Hadith you save show here.")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .accessibilityIdentifier("hadithSavedEmpty")
                    } else {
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
                } else {
                    HadithMessageCard(text: HadithCopy.needsConnection, symbol: "wifi", identifier: "hadithUnavailable")
                }

                HadithSourceLink(url: HadithLinks.site, identifier: "hadithHomeCredit")
                    .padding(.top, 8)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .quranSkyBackground()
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
            }
        }
        .onAppear {
            saved = provider?.savedHadith() ?? []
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
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "books.vertical")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(QuranPalette.gold)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    Text(verbatim: title(name))
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(MorePalette.secondaryText)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("hadithCollection-\(name)")

            Text("Go to number")
                .font(.caption.weight(.heavy))
                .foregroundStyle(MorePalette.secondaryText)
            HStack(spacing: 10) {
                TextField("Number", text: numberBinding(name))
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { open(name) }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .moreGlass(.light, cornerRadius: 14)
                    .accessibilityLabel(Text(verbatim: "Hadith number in \(title(name))"))
                    .accessibilityIdentifier("hadithGoToField-\(name)")
                Button {
                    open(name)
                } label: {
                    Text("Open")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(MorePalette.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(MorePalette.goldGradient))
                }
                .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
                .disabled(trimmedNumber(name).isEmpty)
                .accessibilityIdentifier("hadithGoToOpen-\(name)")
            }
            if invalid.contains(name) {
                Text(HadithError.invalidNumber.userMessage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hadithGoToInvalid-\(name)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: 22)
        .accessibilityElement(children: .contain)
    }

    private func numberBinding(_ name: String) -> Binding<String> {
        Binding(
            get: { numbers[name] ?? "" },
            set: { value in
                numbers[name] = value
                invalid.remove(name)
            }
        )
    }

    private func trimmedNumber(_ name: String) -> String {
        (numbers[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func open(_ name: String) {
        let number = trimmedNumber(name)
        guard !number.isEmpty else { return }
        guard HadithPaths.isValidSegment(number) else {
            invalid.insert(name)
            return
        }
        invalid.remove(name)
        target = HadithTarget(collection: name, collectionTitle: title(name), number: number)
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
        }
    }
}
