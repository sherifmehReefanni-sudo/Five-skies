import XCTest
@testable import FiveSkies

// The Give page: the bundled list, its links and the region filter. Pure logic only.

final class GiveTests: XCTestCase {
    /// EINs of the organisations still left out on the owner's decision. Three of the first seven
    /// (13-3433452, 13-5660870 and 93-1057665) were added on his decision of December 23, 2026.
    private let excludedEINs: Set<String> = [
        "95-4453134", "20-2714426", "31-1628040", "87-2410117"
    ]

    private func bundledList() throws -> GiveList {
        let bundle = Bundle(for: AppSettings.self)
        let url = try XCTUnwrap(bundle.url(forResource: GiveList.fileName, withExtension: GiveList.fileExtension))
        return try XCTUnwrap(GiveList.decode(try Data(contentsOf: url)))
    }

    private func sample() -> GiveList {
        GiveList(
            version: 1,
            listCheckedOn: "2026-12-03",
            regions: [
                GiveRegion(id: "north", title: "North"),
                GiveRegion(id: "south", title: "South"),
                GiveRegion(id: "unused", title: "Unused")
            ],
            charities: [
                GiveCharity(
                    id: "one", legalName: "One Inc.", displayName: "One", ein: "00-0000001",
                    summary: "First.", regions: ["north"], donationURL: "https://one.example/donate/",
                    urlChecked: true, charityNavigatorScore: 90
                ),
                GiveCharity(
                    id: "two", legalName: "Two", displayName: "Two", ein: "00-0000002",
                    summary: "Second.", regions: ["south", "north"], donationURL: "https://two.example/",
                    urlChecked: false, charityNavigatorScore: nil
                ),
                GiveCharity(
                    id: "bad", legalName: "Bad", displayName: "Bad", ein: "00-0000003",
                    summary: "Third.", regions: ["south"], donationURL: "https://bad.example/give?source=app",
                    urlChecked: true, charityNavigatorScore: 80
                )
            ]
        )
    }

    // MARK: - The bundled list

    func testBundledListDecodes() throws {
        let list = try bundledList()
        XCTAssertEqual(list.version, 1)
        XCTAssertEqual(list.listCheckedOn, "2026-12-03")
        XCTAssertEqual(list.checkedOnText, "December 3, 2026")
        XCTAssertFalse(list.charities.isEmpty)
        XCTAssertEqual(list.shownCharities.count, list.charities.count, "every entry should have a usable link")
    }

    func testEveryLinkIsHTTPSWithNoQueryString() throws {
        for charity in try bundledList().charities {
            let components = try XCTUnwrap(URLComponents(string: charity.donationURL), charity.id)
            XCTAssertEqual(components.scheme, "https", charity.id)
            XCTAssertNil(components.query, charity.id)
            XCTAssertNil(components.fragment, charity.id)
            XCTAssertFalse(charity.donationURL.contains("?"), charity.id)
            XCTAssertFalse((components.host ?? "").isEmpty, charity.id)
            XCTAssertNotNil(charity.url, charity.id)
        }
    }

    func testTheFourAddedByTheOwnerAreListed() throws {
        let byEIN = Dictionary(uniqueKeysWithValues: try bundledList().charities.map { ($0.ein, $0) })
        let hosts = [
            "13-3433452": "www.doctorswithoutborders.org",
            "13-5660870": "help.rescue.org",
            "93-1057665": "www.pcrf.net",
            "36-4476244": "www.zakat.org"
        ]
        for (ein, host) in hosts {
            XCTAssertEqual(byEIN[ein]?.url?.host, host, "\(ein) should link to the charity's own US site")
        }
    }

    /// An entry whose donation page was not opened links to the home page, as the note under it says.
    func testUncheckedEntriesLinkToAHomePage() throws {
        for charity in try bundledList().charities where !charity.urlChecked {
            XCTAssertEqual(charity.url?.path, "/", charity.id)
        }
    }

    func testNoneOfTheExcludedOrganisationsIsListed() throws {
        XCTAssertEqual(excludedEINs.count, 4)
        for charity in try bundledList().charities {
            XCTAssertFalse(excludedEINs.contains(charity.ein), charity.id)
        }
    }

    func testEntriesAreCompleteAndUnique() throws {
        let list = try bundledList()
        let regionIDs = Set(list.regions.map { $0.id })
        XCTAssertEqual(regionIDs.count, list.regions.count)
        XCTAssertEqual(Set(list.charities.map { $0.id }).count, list.charities.count)
        XCTAssertEqual(Set(list.charities.map { $0.ein }).count, list.charities.count)
        for charity in list.charities {
            XCTAssertFalse(charity.legalName.isEmpty, charity.id)
            XCTAssertFalse(charity.displayName.isEmpty, charity.id)
            XCTAssertFalse(charity.summary.isEmpty, charity.id)
            XCTAssertFalse(charity.regions.isEmpty, charity.id)
            XCTAssertNotNil(charity.ein.range(of: "^[0-9]{2}-[0-9]{7}$", options: .regularExpression), charity.id)
            for region in charity.regions {
                XCTAssertTrue(regionIDs.contains(region), "\(charity.id) names an unknown region \(region)")
            }
            if let score = charity.charityNavigatorScore {
                XCTAssertTrue((0...100).contains(score), charity.id)
            }
        }
    }

    func testEveryShownRegionOfTheBundledListHasACharity() throws {
        let list = try bundledList()
        XCTAssertFalse(list.shownRegions.isEmpty)
        for region in list.shownRegions {
            XCTAssertFalse(list.charities(in: region.id).isEmpty, region.id)
        }
        XCTAssertEqual(list.charities(in: nil).count, list.shownCharities.count)
    }

    /// The list makes no religious ruling: the word may appear only inside an organisation's own name.
    func testSummariesMakeNoZakatClaim() throws {
        for charity in try bundledList().charities {
            XCTAssertFalse(charity.summary.lowercased().contains("zakat"), charity.id)
        }
    }

    // MARK: - Links

    func testSafeURLRule() {
        XCTAssertNotNil(GiveList.safeURL("https://example.org/donate/"))
        XCTAssertNotNil(GiveList.safeURL("  https://example.org/  "))
        XCTAssertNil(GiveList.safeURL("http://example.org/donate/"))
        XCTAssertNil(GiveList.safeURL("https://example.org/donate?utm_source=app"))
        XCTAssertNil(GiveList.safeURL("https://example.org/donate#form"))
        XCTAssertNil(GiveList.safeURL("mailto:someone@example.org"))
        XCTAssertNil(GiveList.safeURL("https:///donate"))
        XCTAssertNil(GiveList.safeURL(""))
    }

    // MARK: - Region filter

    func testEntryWithAnUnsafeLinkIsNotShown() {
        let list = sample()
        XCTAssertEqual(list.shownCharities.map { $0.id }, ["one", "two"])
    }

    func testRegionFilter() {
        let list = sample()
        XCTAssertEqual(list.charities(in: nil).map { $0.id }, ["one", "two"])
        XCTAssertEqual(list.charities(in: "north").map { $0.id }, ["one", "two"])
        XCTAssertEqual(list.charities(in: "south").map { $0.id }, ["two"])
        XCTAssertTrue(list.charities(in: "unused").isEmpty)
        XCTAssertTrue(list.charities(in: "nowhere").isEmpty)
    }

    func testChipsComeFromRegionsInUseInFileOrder() {
        let list = sample()
        XCTAssertEqual(list.shownRegions.map { $0.id }, ["north", "south"])
        XCTAssertEqual(list.regionTitles(for: list.charities[1]), ["North", "South"])
    }

    func testLegalNameShowsOnlyWhenItDiffers() {
        let list = sample()
        XCTAssertTrue(list.charities[0].showsLegalName)
        XCTAssertFalse(list.charities[1].showsLegalName)
    }

    func testDateText() {
        XCTAssertEqual(GiveList.longDate(from: "2026-12-03"), "December 3, 2026")
        XCTAssertNil(GiveList.longDate(from: "soon"))
    }

    func testDecodeRejectsBrokenData() {
        XCTAssertNil(GiveList.decode(Data("{}".utf8)))
        XCTAssertNil(GiveList.decode(Data()))
    }

    // MARK: - Wording

    func testPageSaysItHandlesNoMoney() {
        XCTAssertEqual(
            GiveCopy.notice,
            "Five Skies does not collect or handle donations. Each link opens the charity's own website."
        )
        XCTAssertEqual(GiveCopy.notEndorsement, "A listing is not an endorsement. Please do your own checking.")
        XCTAssertEqual(GiveCopy.checkedOn("December 3, 2026"), "List last checked: December 3, 2026.")
    }

    /// The page stays apart from the tip jar and gives no ruling.
    func testPageWordsStayApartFromTipsAndRulings() {
        for text in GiveCopy.allText {
            let lower = text.lowercased()
            XCTAssertFalse(lower.contains("tip"), text)
            XCTAssertFalse(lower.contains("zakat"), text)
            XCTAssertFalse(lower.contains("\u{2014}"), text)
        }
    }

    func testGiveTileSitsInToolsAwayFromTheTipRow() {
        XCTAssertEqual(MoreTool.give.rawValue, "give")
        XCTAssertEqual(MoreTool.give.title, "Give")
        XCTAssertEqual(MoreGroup.group(of: .give), .tools)
        XCTAssertFalse(MoreGroup.tools.showsSupportRow)
    }
}
