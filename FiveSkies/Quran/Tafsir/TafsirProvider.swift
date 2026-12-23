import Foundation

/// Where the Tafsir sheet gets its list and its commentary. Loaded on demand and never stored.
protocol TafsirProviding: Sendable {
    /// The English tafsirs on offer, in the API's order.
    func englishTafsirs() async throws -> [TafsirInfo]
    /// One ayah's commentary from one tafsir, as plain text.
    func commentary(tafsirID: Int, sura: Int, ayah: Int) async throws -> String
}

/// Failures the sheet shows as its error state.
enum TafsirError: Error, Equatable, Sendable {
    /// Not a real sura and ayah number.
    case invalidAyah
    /// The list held no English tafsir.
    case noEnglishTafsir
    /// The answer held no commentary for this ayah.
    case empty
}

/// Tafsir from the Quran Foundation Content API v4 through the Five Skies relay.
/// Both paths sit under the relay's allowed `resources/tafsirs` and `verses/` prefixes.
/// No cache: the sheet keeps answers in memory only while it is open.
struct RelayTafsirProvider: TafsirProviding {
    static let chapterRange = 1...114
    static let listPath = "/api/v4/resources/tafsirs?language=en"

    static func commentaryPath(tafsirID: Int, sura: Int, ayah: Int) -> String {
        "/api/v4/verses/by_key/\(sura):\(ayah)?tafsirs=\(tafsirID)"
    }

    private let client: any RelayFetching

    init(client: any RelayFetching) {
        self.client = client
    }

    func englishTafsirs() async throws -> [TafsirInfo] {
        let response = try await client.get(relativePath: Self.listPath, as: TafsirListResponse.self)
        let english = TafsirChoice.english(response.tafsirs)
        guard !english.isEmpty else { throw TafsirError.noEnglishTafsir }
        return english
    }

    func commentary(tafsirID: Int, sura: Int, ayah: Int) async throws -> String {
        guard Self.chapterRange.contains(sura), ayah >= 1, ayah <= 286 else {
            throw TafsirError.invalidAyah
        }
        let path = Self.commentaryPath(tafsirID: tafsirID, sura: sura, ayah: ayah)
        let response = try await client.get(relativePath: path, as: TafsirVerseResponse.self)
        guard let html = response.html(for: tafsirID) else { throw TafsirError.empty }
        let text = TafsirPlainText.from(html: html)
        guard !text.isEmpty else { throw TafsirError.empty }
        return text
    }
}

#if DEBUG
/// Made-up tafsirs for UI tests and previews (`-FSFakeTafsir`). No relay calls and no religious text.
struct FakeTafsirProvider: TafsirProviding {
    static let sampleText = "Sample commentary for testing."

    static let tafsirs: [TafsirInfo] = [
        TafsirInfo(id: 9001, name: "Sample Tafsir One", authorName: "Sample Author One", languageName: "english"),
        TafsirInfo(id: 9002, name: "Sample Tafsir Two", authorName: "Sample Author Two", languageName: "english")
    ]

    func englishTafsirs() async throws -> [TafsirInfo] {
        Self.tafsirs
    }

    func commentary(tafsirID: Int, sura: Int, ayah: Int) async throws -> String {
        Self.sampleText
    }
}
#endif

/// Picks the provider the app uses. Nil means no relay is configured: the sheet says it needs a
/// connection. Inside unit tests and `-FSFixedPhase` runs `RelayConfig.fromBundle()` gives nil, so no
/// network is ever used there; `-FSFakeTafsir` gives the fake, also under `-FSFixedPhase`, in debug builds only.
enum TafsirProviderFactory {
    #if DEBUG
    static let fakeArgument = "-FSFakeTafsir"
    #endif

    static func live(processInfo: ProcessInfo = .processInfo, bundle: Bundle = .main) -> (any TafsirProviding)? {
        #if DEBUG
        if processInfo.arguments.contains(fakeArgument) {
            return FakeTafsirProvider()
        }
        #endif
        guard let config = RelayConfig.fromBundle(bundle, processInfo: processInfo) else {
            return nil
        }
        return RelayTafsirProvider(client: RelayClient(config: config))
    }
}
