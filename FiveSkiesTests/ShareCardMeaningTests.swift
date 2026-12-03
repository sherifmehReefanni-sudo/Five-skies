import XCTest
@testable import FiveSkies

/// The ayah share card with its meaning: the pure fit or drop decision.
/// Filler letters stand in for the texts; no scripture or translation text is typed here.
final class ShareCardMeaningTests: XCTestCase {
    private let credit = TranslationText.attribution(name: "Sample", authorName: nil)

    private func filler(_ count: Int) -> String {
        String(repeating: "x", count: count)
    }

    private func decide(
        arabic: Int,
        meaning: Int,
        width: CGFloat = 280,
        height: CGFloat = 297,
        base: CGFloat = 34
    ) -> ShareCardMeaningFit.Decision {
        ShareCardMeaningFit.decide(
            arabicCharacters: arabic,
            meaning: filler(meaning),
            credit: credit,
            width: width,
            height: height,
            baseArabicSize: base
        )
    }

    // MARK: - Line estimates

    func testLineCountIsAtLeastOne() {
        XCTAssertEqual(ShareCardMeaningFit.lineCount(units: 0, fontSize: 12, width: 280), 1)
        XCTAssertEqual(ShareCardMeaningFit.lineCount(text: "", fontSize: 12, width: 280), 1)
        XCTAssertEqual(ShareCardMeaningFit.lineCount(units: 10, fontSize: 12, width: 0), 1)
    }

    func testLineCountGrowsWithLengthAndSize() {
        let short = ShareCardMeaningFit.lineCount(text: filler(20), fontSize: 12, width: 280)
        let long = ShareCardMeaningFit.lineCount(text: filler(400), fontSize: 12, width: 280)
        let longBig = ShareCardMeaningFit.lineCount(text: filler(400), fontSize: 15, width: 280)
        XCTAssertEqual(short, 1)
        XCTAssertGreaterThan(long, short)
        XCTAssertGreaterThanOrEqual(longBig, long)
    }

    func testLineBreaksInTheTextCountAsLines() {
        let one = ShareCardMeaningFit.lineCount(text: filler(10), fontSize: 12, width: 280)
        let three = ShareCardMeaningFit.lineCount(text: [filler(10), filler(10), filler(10)].joined(separator: "\n"), fontSize: 12, width: 280)
        XCTAssertEqual(one, 1)
        XCTAssertEqual(three, 3)
    }

    func testFullWidthScriptsCountWider() {
        let wide = String(repeating: "\u{4E00}", count: 10)
        XCTAssertGreaterThan(ShareCardMeaningFit.widthUnits(wide), ShareCardMeaningFit.widthUnits(filler(10)))
    }

    // MARK: - Decision

    func testShortAyahFitsAtFullSize() {
        let decision = decide(arabic: 12, meaning: 30)
        XCTAssertEqual(
            decision,
            .fits(ShareCardMeaningFit.Plan(arabicSize: 34, meaningSize: ShareCardMeaningFit.maximumMeaningSize))
        )
    }

    func testMediumAyahFitsAtSmallerSizes() {
        guard let plan = decide(arabic: 90, meaning: 180).plan else {
            return XCTFail("A medium ayah should fit with its meaning")
        }
        XCTAssertLessThan(plan.arabicSize, 34)
        XCTAssertGreaterThanOrEqual(plan.arabicSize, ShareCardMeaningFit.minimumArabicSize)
        XCTAssertGreaterThanOrEqual(plan.meaningSize, ShareCardMeaningFit.minimumMeaningSize)
        XCTAssertLessThanOrEqual(plan.meaningSize, ShareCardMeaningFit.maximumMeaningSize)
    }

    func testVeryLongAyahDropsTheMeaning() {
        XCTAssertEqual(decide(arabic: 600, meaning: 1200), .tooLong)
        XCTAssertNil(decide(arabic: 600, meaning: 1200).plan)
    }

    func testLongMeaningAloneDropsTheMeaning() {
        XCTAssertEqual(decide(arabic: 10, meaning: 4000), .tooLong)
    }

    func testPlannedSizesNeverGoBelowTheMinimums() {
        for arabic in stride(from: 10, through: 400, by: 30) {
            for meaning in stride(from: 20, through: 900, by: 80) {
                if let plan = decide(arabic: arabic, meaning: meaning).plan {
                    XCTAssertGreaterThanOrEqual(plan.arabicSize, ShareCardMeaningFit.minimumArabicSize)
                    XCTAssertGreaterThanOrEqual(plan.meaningSize, ShareCardMeaningFit.minimumMeaningSize)
                }
            }
        }
    }

    func testAPlanAlwaysFitsItsOwnEstimate() {
        let width: CGFloat = 280
        let height: CGFloat = 297
        let fixed = ShareCardMeaningFit.spacing * 3 + ShareCardMeaningFit.referenceHeight
            + ShareCardMeaningFit.creditHeight(credit, width: width) + ShareCardMeaningFit.heightSafety
        for arabic in stride(from: 10, through: 300, by: 25) {
            for meaning in stride(from: 20, through: 600, by: 60) {
                guard let plan = decide(arabic: arabic, meaning: meaning, width: width, height: height).plan else { continue }
                let needed = ShareCardMeaningFit.arabicHeight(characters: arabic, fontSize: plan.arabicSize, width: width)
                    + ShareCardMeaningFit.meaningHeight(filler(meaning), fontSize: plan.meaningSize, width: width)
                XCTAssertLessThanOrEqual(needed + fixed, height)
            }
        }
    }

    func testMoreTextNeverTurnsADropIntoAFit() {
        var dropped = false
        for meaning in stride(from: 20, through: 3000, by: 20) {
            let fits = decide(arabic: 60, meaning: meaning).plan != nil
            if dropped {
                XCTAssertFalse(fits, "A longer meaning fitted after a shorter one was dropped")
            }
            if !fits {
                dropped = true
            }
        }
        XCTAssertTrue(dropped)
    }

    func testNoRoomMeansDrop() {
        XCTAssertEqual(decide(arabic: 10, meaning: 10, height: 40), .tooLong)
        XCTAssertEqual(decide(arabic: 10, meaning: 10, width: 0), .tooLong)
    }

    // MARK: - Formats

    func testPanelInnerSizeMatchesTheCardLayout() {
        let inner = ShareCardMeaningFit.panelInnerSize(cardSize: CGSize(width: 360, height: 640), band: (top: 0.14, bottom: 0.66))
        XCTAssertEqual(inner.width, 280, accuracy: 0.001)
        XCTAssertEqual(inner.height, 640 * 0.52 - 36, accuracy: 0.001)
    }

    func testEveryFormatFitsAShortAyahAndDropsAHugeOne() {
        for format in ShareCardFormat.allCases {
            let short = format.meaningDecision(arabic: filler(12), meaning: filler(30), credit: credit)
            let huge = format.meaningDecision(arabic: filler(900), meaning: filler(2500), credit: credit)
            XCTAssertNotNil(short.plan, format.rawValue)
            XCTAssertEqual(huge, .tooLong, format.rawValue)
        }
    }

    func testTheSquareHasLessRoomThanTheStory() {
        var storyOnly = false
        for meaning in stride(from: 20, through: 1500, by: 20) {
            let story = ShareCardFormat.story.meaningDecision(arabic: filler(60), meaning: filler(meaning), credit: credit).plan != nil
            let square = ShareCardFormat.square.meaningDecision(arabic: filler(60), meaning: filler(meaning), credit: credit).plan != nil
            XCTAssertFalse(square && !story, "The square fitted a meaning the story dropped")
            if story && !square {
                storyOnly = true
            }
        }
        XCTAssertTrue(storyOnly)
    }
}
