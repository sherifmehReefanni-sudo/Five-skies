import SwiftUI

/// One row on Today's ground: "Continue: Al-Baqara, ayah 45", for whichever of reading or listening
/// was last. Tapping opens the reader there. Shows nothing when there is nothing to continue.
/// With `-FSFixedPhase` it shows nothing, unless `-FSContinueSample` asks for a sample entry.
/// No timer of its own: it follows `now`, which Today already refreshes.
struct ContinueCard: View {
    let now: Date

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @ObservedObject private var store: ContinueStore
    @State private var tapCount = 0

    private let mode: ContinueCardMode

    init(now: Date, store: ContinueStore = .shared, mode: ContinueCardMode = ContinueCardMode()) {
        self.now = now
        _store = ObservedObject(wrappedValue: store)
        self.mode = mode
    }

    var body: some View {
        let entry = mode.displayedEntry(stored: store.entry(now: now), now: now)
        VStack(spacing: 0) {
            if let entry {
                row(entry)
                TodayRowLine()
            }
        }
        .sensoryFeedback(.selection, trigger: tapCount)
    }

    private func row(_ entry: ContinueEntry) -> some View {
        let suraName = quran.sura(entry.sura)?.transliteratedName
        let title = ContinueCardText.title(for: entry, suraName: suraName)
        let subtitle = ContinueCardText.subtitle(for: entry)
        return Button {
            tapCount += 1
            navigator.open(QuranReaderTarget(sura: entry.sura, aya: entry.ayah))
        } label: {
            FSRow(title, symbol: ContinueCardText.symbol(for: entry.kind), line: subtitle)
        }
        .buttonStyle(FSRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title). \(subtitle)"))
        .accessibilityHint(Text("Opens the Quran at this place"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("continueCard")
    }
}

/// When the card shows its stored entry, nothing, or the screenshot sample.
struct ContinueCardMode {
    static let sampleArgument = "-FSContinueSample"

    let isFixedPhase: Bool
    let wantsSample: Bool

    init(isFixedPhase: Bool, wantsSample: Bool) {
        self.isFixedPhase = isFixedPhase
        self.wantsSample = wantsSample
    }

    init(processInfo: ProcessInfo = .processInfo) {
        isFixedPhase = LaunchOptions(processInfo: processInfo).fixedPhase != nil
        wantsSample = processInfo.arguments.contains(Self.sampleArgument)
    }

    /// The sample for screenshots: Al-Baqara, ayah 45, reading.
    static func sample(now: Date) -> ContinueEntry {
        ContinueEntry(kind: .reading, sura: 2, ayah: 45, reciterName: nil, date: now)
    }

    func displayedEntry(stored: ContinueEntry?, now: Date) -> ContinueEntry? {
        // Like the other testing hooks, the sample only takes effect together with `-FSFixedPhase`.
        if isFixedPhase {
            return wantsSample ? Self.sample(now: now) : nil
        }
        return ContinueStore.visible(stored, now: now)
    }
}

/// The card's words, kept apart so tests can check them.
enum ContinueCardText {
    /// "Continue: Al-Baqara, ayah 45", or "Continue: Al-Baqara" without an ayah.
    /// Falls back to "Surah 2" while the Quran is still loading.
    static func title(for entry: ContinueEntry, suraName: String?) -> String {
        let name = suraName ?? "Surah \(entry.sura)"
        if let ayah = entry.ayah {
            return "Continue: \(name), ayah \(ayah)"
        }
        return "Continue: \(name)"
    }

    /// "Reading", or "Listening · <reciter>".
    static func subtitle(for entry: ContinueEntry) -> String {
        switch entry.kind {
        case .reading:
            return "Reading"
        case .listening:
            let reciter = entry.reciterName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return reciter.isEmpty ? "Listening" : "Listening \u{00B7} \(reciter)"
        }
    }

    static func symbol(for kind: ContinueKind) -> String {
        switch kind {
        case .reading:
            return "book.fill"
        case .listening:
            return "headphones"
        }
    }
}
