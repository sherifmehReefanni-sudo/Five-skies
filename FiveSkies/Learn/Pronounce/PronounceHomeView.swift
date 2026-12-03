import SwiftUI

/// Remembers the last ayah practised, so the Learn entry opens where the person left off.
enum PronounceLastAyah {
    static let suraKey = "pronounce.lastSura"
    static let ayahKey = "pronounce.lastAyah"

    /// A real sura and ayah number for this data, however stale the saved numbers are.
    static func clamped(sura: Int, ayah: Int, suraCounts: [Int]) -> (sura: Int, ayah: Int) {
        guard !suraCounts.isEmpty else { return (sura: 1, ayah: 1) }
        let safeSura = min(max(sura, 1), suraCounts.count)
        let count = max(suraCounts[safeSura - 1], 1)
        return (sura: safeSura, ayah: min(max(ayah, 1), count))
    }
}

/// Pronunciation practice from the Learn tab: pick a surah and an ayah, then practise it.
/// Pushed inside the Learn tab's NavigationStack, so it has no stack of its own.
struct PronounceHomeView: View {
    let data: QuranData
    let pauseRecitation: (() -> Void)?

    @AppStorage(PronounceLastAyah.suraKey) private var savedSura = 1
    @AppStorage(PronounceLastAyah.ayahKey) private var savedAyah = 1
    @State private var practising: Ayah?

    init(data: QuranData, pauseRecitation: (() -> Void)? = nil) {
        self.data = data
        self.pauseRecitation = pauseRecitation
    }

    private var place: (sura: Int, ayah: Int) {
        PronounceLastAyah.clamped(sura: savedSura, ayah: savedAyah, suraCounts: data.suras.map(\.ayahCount))
    }

    private var suraName: String {
        data.sura(place.sura)?.transliteratedName ?? "Surah \(place.sura)"
    }

    private var chosenAyah: Ayah? {
        data.ayah(AyahRef(sura: place.sura, aya: place.ayah))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    MoreCaption(text: "Learn")
                    MoreScreenTitle(text: PronounceText.title, identifier: "pronounceTitle")
                    Text(PronounceCardModel.learn.caption)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                pickers

                if let ayah = chosenAyah {
                    VStack(alignment: .leading, spacing: 14) {
                        QuranAyahWithAids(ayah: ayah, lineLimit: 4, showsNotice: true)
                        Button {
                            pauseRecitation?()
                            practising = ayah
                        } label: {
                            Label(PronounceText.entryLabel, systemImage: PronounceCardModel.learn.symbol)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FSAccentButtonStyle())
                        .accessibilityIdentifier("pronounceStart")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fsCard()
                }

                AyahAidsCredits()
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("pronounceHome")
        .sheet(item: $practising) { ayah in
            PronouncePracticeView(
                ayah: ayah,
                title: AyahToolbarText.title(
                    suraName: data.sura(ayah.sura)?.transliteratedName ?? "Surah \(ayah.sura)",
                    ayah: ayah.number
                ),
                pauseRecitation: pauseRecitation
            )
            .presentationDetents([.large])
        }
    }

    private var pickers: some View {
        let current = place
        let count = max(data.sura(current.sura)?.ayahCount ?? 1, 1)
        return VStack(alignment: .leading, spacing: 10) {
            pickerRow(title: "Surah", identifier: "pronounceSurah") {
                Picker("Surah", selection: Binding(
                    get: { current.sura },
                    set: { newValue in
                        savedSura = newValue
                        savedAyah = 1
                    }
                )) {
                    ForEach(data.suras) { sura in
                        Text(verbatim: "\(sura.number). \(sura.transliteratedName)").tag(sura.number)
                    }
                }
                .pickerStyle(.menu)
                .tint(FSColor.accent)
            }
            FSHairline()
            pickerRow(title: "Ayah", identifier: "pronounceAyah") {
                Picker("Ayah", selection: Binding(
                    get: { current.ayah },
                    set: { savedAyah = $0 }
                )) {
                    ForEach(Array(1...count), id: \.self) { number in
                        Text(verbatim: String(number)).tag(number)
                    }
                }
                .pickerStyle(.menu)
                .tint(FSColor.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard()
    }

    private func pickerRow<Control: View>(
        title: String,
        identifier: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: title)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.text)
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier(identifier)
    }
}
