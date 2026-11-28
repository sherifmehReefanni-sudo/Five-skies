import XCTest
@testable import FiveSkies

/// Prophets in the Quran: names and verse ranges only, checked against the bundled text.
final class ProphetsTests: XCTestCase {
    func testFifteenEntriesInFablesOrder() {
        let names = ProphetsManifest.entries.map(\.name)
        XCTAssertEqual(names, [
            "Adam", "Nuh", "Hud", "Salih", "Ibrahim", "Lut", "Yusuf", "Shuayb",
            "Ayyub", "Yunus", "Musa", "Dawud", "Sulayman", "Zakariyya and Yahya", "Maryam and Isa",
        ])
        XCTAssertEqual(ProphetsManifest.entries.count, 15)
        XCTAssertEqual(Set(names).count, names.count)
        // The UI test opens Musa as row 10.
        XCTAssertEqual(ProphetsManifest.entries[10].name, "Musa")
    }

    func testEveryRangeIsInTheBundledText() throws {
        let data = try QuranBundle.load()
        for entry in ProphetsManifest.entries {
            XCTAssertFalse(entry.passages.isEmpty, entry.name)
            for range in entry.passages {
                XCTAssertTrue(range.isValid(in: data), "\(entry.name) \(range.reference) is not in the bundled text")
                XCTAssertGreaterThanOrEqual(range.first, 1, "\(entry.name) \(range.reference)")
                XCTAssertLessThanOrEqual(range.first, range.last, "\(entry.name) \(range.reference)")
                XCTAssertNotNil(data.ayah(range.start), "\(entry.name) \(range.reference)")
                XCTAssertNotNil(data.ayah(AyahRef(sura: range.sura, aya: range.last)), "\(entry.name) \(range.reference)")
            }
            XCTAssertEqual(Set(entry.passages).count, entry.passages.count, entry.name)
        }
    }

    func testPassagesAreExactlyFablesList() {
        let lists = ProphetsManifest.entries.map { $0.passages.map(\.reference) }
        XCTAssertEqual(lists, [
            ["2:30-39", "7:11-25", "20:115-123"],
            ["11:25-49", "71:1-28"],
            ["11:50-60"],
            ["11:61-68"],
            ["6:74-83", "21:51-70", "37:83-113", "14:35-41", "2:124-132"],
            ["11:77-83"],
            ["12:1-111"],
            ["11:84-95"],
            ["21:83-84", "38:41-44"],
            ["21:87-88", "37:139-148"],
            ["28:3-43", "20:9-98", "18:60-82"],
            ["38:17-26", "21:78-80"],
            ["27:15-44", "38:30-40"],
            ["19:2-15", "3:37-41"],
            ["19:16-36", "3:42-59"],
        ])
    }

    func testNamesArePlainASCIIWithoutApostrophes() {
        for entry in ProphetsManifest.entries {
            for text in [entry.name, entry.englishName ?? "", entry.displayName] {
                XCTAssertTrue(text.unicodeScalars.allSatisfy { $0.isASCII }, text)
                XCTAssertFalse(text.contains("'"), text)
                XCTAssertFalse(text.contains("\u{2019}"), text)
                XCTAssertFalse(text.contains("\u{2014}"), text)
            }
        }
    }

    func testDisplayNames() {
        let byName = Dictionary(uniqueKeysWithValues: ProphetsManifest.entries.map { ($0.name, $0) })
        XCTAssertEqual(byName["Musa"]?.displayName, "Musa (Moses)")
        XCTAssertEqual(byName["Hud"]?.displayName, "Hud")
        XCTAssertNil(byName["Hud"]?.englishName)
        XCTAssertNil(byName["Salih"]?.englishName)
        XCTAssertNil(byName["Shuayb"]?.englishName)
        XCTAssertNil(byName["Adam"]?.englishName)
        XCTAssertEqual(byName["Maryam and Isa"]?.displayName, "Maryam and Isa (Mary and Jesus)")
    }

    func testIntroFooterAndTitleCopy() {
        XCTAssertEqual(ProphetsManifest.title, "Prophets in the Quran")
        XCTAssertEqual(ProphetsManifest.intro, "The Quran's own telling, passage by passage.")
        XCTAssertEqual(ProphetsManifest.footer, "Passages chosen by the app. The Quran tells these stories in more places.")
        for text in [ProphetsManifest.title, ProphetsManifest.intro, ProphetsManifest.footer] {
            XCTAssertFalse(text.contains("\u{2014}"), text)
            XCTAssertFalse(text.contains("\u{2013}"), text)
            XCTAssertTrue(text.unicodeScalars.allSatisfy { $0.isASCII }, text)
        }
        XCTAssertFalse(ProphetsManifest.title.contains("Stories"))
    }

    func testCountText() {
        XCTAssertEqual(ProphetsManifest.passageCountText(1), "1 passage")
        XCTAssertEqual(ProphetsManifest.passageCountText(3), "3 passages")
        XCTAssertEqual(ProphetsManifest.ayahCountText(1), "1 ayah")
        XCTAssertEqual(ProphetsManifest.ayahCountText(41), "41 ayahs")
        XCTAssertEqual(AyahRange(sura: 28, first: 3, last: 43).refs.count, 41)
    }
}
