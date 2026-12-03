import XCTest
import SwiftUI
@testable import FiveSkies

// Round D1 declutter: the More groups, the Custom row logic and the shared sizes. Pure logic only.

final class DeclutterTests: XCTestCase {
    // MARK: - More groups

    func testEveryToolIsInExactlyOneGroup() {
        for tool in MoreTool.allCases {
            let homes = MoreGroup.allCases.filter { $0.tiles.contains(tool) }
            XCTAssertEqual(homes.count, 1, "\(tool.rawValue) should be in one group")
        }
    }

    func testGroupsHoldNoDuplicatesAndNothingExtra() {
        let ordered = MoreGroup.orderedTools
        XCTAssertEqual(ordered.count, MoreTool.allCases.count)
        XCTAssertEqual(Set(ordered), Set(MoreTool.allCases))
    }

    func testGroupOrderAndContents() {
        XCTAssertEqual(MoreGroup.allCases, [.prayer, .tools, .app])
        XCTAssertEqual(MoreGroup.prayer.tiles, [.tracker, .goals, .timetable, .hijriCalendar, .ramadan, .tasbih])
        XCTAssertEqual(MoreGroup.tools.tiles, [.zakat, .mosques, .halal, .themes, .give])
        XCTAssertEqual(MoreGroup.app.tiles, [.preferences, .glossary, .sources])
    }

    func testGroupOfMatchesTheLists() {
        for group in MoreGroup.allCases {
            for tool in group.tiles {
                XCTAssertEqual(MoreGroup.group(of: tool), group, tool.rawValue)
            }
        }
    }

    func testPositionsCountUpInDisplayOrder() {
        let positions = MoreGroup.orderedTools.map { MoreGroup.position(of: $0) }
        XCTAssertEqual(positions, Array(0..<MoreTool.allCases.count))
        XCTAssertEqual(MoreGroup.position(of: .tracker), 0)
    }

    func testOnlyTheAppGroupShowsTheTipRow() {
        XCTAssertFalse(MoreGroup.prayer.showsSupportRow)
        XCTAssertFalse(MoreGroup.tools.showsSupportRow)
        XCTAssertTrue(MoreGroup.app.showsSupportRow)
    }

    func testDeadTilesAreGone() {
        let names = Set(MoreTool.allCases.map(\.rawValue))
        for dead in ["hadith", "duas", "names", "stories"] {
            XCTAssertFalse(names.contains(dead), "\(dead) should have no tile")
        }
        XCTAssertEqual(MoreTool.allCases.count, 14)
    }

    /// The UI tests open tools by these identifiers, so the raw values must not change.
    func testTileNamesUsedByUITestsAreKept() {
        let names = Set(MoreTool.allCases.map(\.rawValue))
        let used = [
            "tracker", "goals", "tasbih", "zakat", "hijriCalendar", "timetable", "ramadan",
            "mosques", "halal", "themes", "preferences", "glossary", "give"
        ]
        for name in used {
            XCTAssertTrue(names.contains(name), "\(name) tile is missing")
        }
    }

    func testEveryToolAndGroupHasATitle() {
        for tool in MoreTool.allCases {
            XCTAssertFalse(tool.title.isEmpty)
            XCTAssertFalse(tool.symbol.isEmpty)
        }
        for group in MoreGroup.allCases {
            XCTAssertFalse(group.title.isEmpty)
        }
        XCTAssertEqual(Set(MoreTool.allCases.map(\.title)).count, MoreTool.allCases.count)
    }

    // MARK: - Listen: presets first, Custom behind one row

    func testCustomStartsClosedForEveryPreset() {
        for preset in ListenPreset.allCases {
            let modes = preset.applied(to: PlayModes())
            XCTAssertFalse(ListenModesDisclosure.startsOpen(preset: ListenPreset.matching(modes)), "\(preset)")
        }
    }

    func testCustomStartsOpenWhenNoPresetMatches() {
        var modes = PlayModes()
        modes.ayahRepeat = 5
        XCTAssertNil(ListenPreset.matching(modes))
        XCTAssertTrue(ListenModesDisclosure.startsOpen(preset: ListenPreset.matching(modes)))
    }

    func testSummaryNamesThePresetOrCustom() {
        for preset in ListenPreset.allCases {
            XCTAssertEqual(ListenModesDisclosure.summary(preset: preset), preset.title)
        }
        XCTAssertEqual(ListenModesDisclosure.summary(preset: nil), "Custom")
    }

    func testSpokenValueSaysWhetherTheModesShow() {
        XCTAssertEqual(ListenModesDisclosure.spokenValue(isCustom: false, isOpen: false), "Play modes hidden")
        XCTAssertEqual(ListenModesDisclosure.spokenValue(isCustom: false, isOpen: true), "Showing the play modes")
        XCTAssertTrue(ListenModesDisclosure.spokenValue(isCustom: true, isOpen: true).hasPrefix("On. "))
    }

    /// Opening or closing Custom is view state only: presets still leave the other fields alone.
    func testPresetsKeepSurahEndAndPauseForPrayer() {
        var modes = PlayModes()
        modes.surahEnd = .playNext
        modes.pausesForPrayer = false
        for preset in ListenPreset.allCases {
            let applied = preset.applied(to: modes)
            XCTAssertEqual(applied.surahEnd, .playNext)
            XCTAssertFalse(applied.pausesForPrayer)
        }
    }

    // MARK: - Shared sizes

    func testThreeCardRadiiInRisingOrder() {
        XCTAssertEqual(MoreMetrics.controlRadius, 14)
        XCTAssertEqual(MoreMetrics.cardRadius, 20)
        XCTAssertEqual(MoreMetrics.panelRadius, 28)
        XCTAssertLessThan(MoreMetrics.markRadius, MoreMetrics.controlRadius)
    }

    func testBigNumbersStopGrowingAtAccessibility2() {
        XCTAssertEqual(MoreMetrics.bigNumberLimit, DynamicTypeSize.accessibility2)
    }
}
