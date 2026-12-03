import Foundation

/// A place a charity's own appeals name. The titles come from the bundled list.
struct GiveRegion: Codable, Equatable, Identifiable {
    let id: String
    let title: String
}

/// One charity on the Give page. Every field comes from the bundled list; nothing about a
/// charity is written in code.
struct GiveCharity: Codable, Equatable, Identifiable {
    let id: String
    /// The name on the IRS list.
    let legalName: String
    /// The name people know it by.
    let displayName: String
    /// Its US tax number, shown so people can look it up themselves.
    let ein: String
    /// One neutral line on what it does.
    let summary: String
    /// Ids of the regions its own appeals name.
    let regions: [String]
    /// The charity's own page. Its donation page when `urlChecked` is true, its home page when not.
    let donationURL: String
    /// False when the donation page could not be opened during the check, so the home page is used.
    let urlChecked: Bool
    /// Charity Navigator score out of 100, when one was recorded.
    let charityNavigatorScore: Int?

    /// The link to open, or nil when it is not a plain https address.
    var url: URL? {
        GiveList.safeURL(donationURL)
    }

    /// True when the legal name adds something to the display name.
    var showsLegalName: Bool {
        legalName.caseInsensitiveCompare(displayName) != .orderedSame
    }
}

/// The bundled list behind the Give page.
struct GiveList: Codable, Equatable {
    let version: Int
    /// The day the list was last checked, as "2026-12-03".
    let listCheckedOn: String
    let regions: [GiveRegion]
    let charities: [GiveCharity]

    static let fileName = "give-list"
    static let fileExtension = "json"

    // MARK: Loading

    static func decode(_ data: Data) -> GiveList? {
        try? JSONDecoder().decode(GiveList.self, from: data)
    }

    /// The list shipped in the app, or nil when the file is missing or does not decode.
    static func bundled(in bundle: Bundle = .main) -> GiveList? {
        guard let url = bundle.url(forResource: fileName, withExtension: fileExtension),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return decode(data)
    }

    // MARK: Links

    /// A link is used only when it is https, names a host, and carries no query string and no
    /// fragment, so nothing that could track a visit is ever passed on.
    static func safeURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed) else { return nil }
        guard components.scheme?.lowercased() == "https" else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        guard components.query == nil, components.fragment == nil else { return nil }
        guard components.user == nil, components.password == nil else { return nil }
        return components.url
    }

    // MARK: What the page shows

    /// The charities with a usable link, in the order of the file.
    var shownCharities: [GiveCharity] {
        charities.filter { $0.url != nil }
    }

    /// The regions that at least one shown charity names, in the order of the file.
    var shownRegions: [GiveRegion] {
        let used = Set(shownCharities.flatMap { $0.regions })
        return regions.filter { used.contains($0.id) }
    }

    /// The shown charities for one region, or all of them when `regionID` is nil.
    func charities(in regionID: String?) -> [GiveCharity] {
        guard let regionID = regionID else { return shownCharities }
        return shownCharities.filter { $0.regions.contains(regionID) }
    }

    /// The region titles for a charity, in the order of the file's region list.
    func regionTitles(for charity: GiveCharity) -> [String] {
        regions.filter { charity.regions.contains($0.id) }.map { $0.title }
    }

    /// "December 3, 2026" from `listCheckedOn`, or nil when the date does not parse.
    var checkedOnText: String? {
        GiveList.longDate(from: listCheckedOn)
    }

    static func longDate(from text: String) -> String? {
        let utc = TimeZone(identifier: "UTC") ?? TimeZone.current
        let reader = DateFormatter()
        reader.locale = Locale(identifier: "en_US_POSIX")
        reader.timeZone = utc
        reader.dateFormat = "yyyy-MM-dd"
        reader.isLenient = false
        guard let date = reader.date(from: text) else { return nil }
        let writer = DateFormatter()
        writer.locale = Locale(identifier: "en_US")
        writer.timeZone = utc
        writer.dateFormat = "MMMM d, yyyy"
        return writer.string(from: date)
    }
}

/// The fixed interface words of the Give page, kept in one place so tests can read them.
enum GiveCopy {
    static let title = "Give"
    static let intro = "Charities that bring relief to people in need. Choose one and give on its own website."
    static let notice = "Five Skies does not collect or handle donations. Each link opens the charity's own website."
    static let allChip = "All"
    static let openDonationPage = "Open their donation page"
    static let openWebsite = "Open their website"
    static let homePageNote = "This opens the charity's home page. Look for its donate link there."
    static let openHint = "Opens Safari"
    static let chosenHeader = "How these were chosen"
    static let chosenLines = [
        "Each one is a registered US tax-exempt nonprofit found on the IRS list.",
        "None was on the US sanctions list on the date checked.",
        "The score shown is the charity's Charity Navigator score, where one was found.",
        "The EIN is the charity's US tax number. You can use it to look the charity up yourself."
    ]
    static let notEndorsement = "A listing is not an endorsement. Please do your own checking."
    static let tellUs = "Tell us if something here is wrong"
    static let loadFailed = "The list could not be loaded."

    static func checkedOn(_ date: String) -> String {
        "List last checked: \(date)."
    }

    static func score(_ value: Int) -> String {
        "Charity Navigator score: \(value)%"
    }

    static func ein(_ value: String) -> String {
        "EIN \(value)"
    }

    /// Everything the page can say in its own words, for the wording tests.
    static var allText: [String] {
        [title, intro, notice, allChip, openDonationPage, openWebsite, homePageNote, openHint,
         chosenHeader, notEndorsement, tellUs, loadFailed] + chosenLines
    }
}
