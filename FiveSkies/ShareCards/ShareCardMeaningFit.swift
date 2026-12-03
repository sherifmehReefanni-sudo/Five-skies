import CoreGraphics
import Foundation

/// Pure rule for the ayah share card: does the ayah fit together with its whole meaning?
/// The meaning is never cut. When both cannot fit at the smallest sizes allowed here,
/// the card is made without the meaning and the share screen says so.
///
/// The heights are estimates on the safe side (they assume wider letters and taller lines
/// than the fonts really have), because the text cannot be measured outside a view.
enum ShareCardMeaningFit {
    /// The font sizes a card with a meaning is drawn at.
    struct Plan: Equatable {
        let arabicSize: CGFloat
        let meaningSize: CGFloat
    }

    enum Decision: Equatable {
        case fits(Plan)
        case tooLong

        var plan: Plan? {
            if case .fits(let plan) = self {
                return plan
            }
            return nil
        }
    }

    // MARK: - Sizes allowed

    /// The Arabic is never planned below this on a card that carries a meaning.
    static let minimumArabicSize: CGFloat = 13
    static let maximumMeaningSize: CGFloat = 15
    /// The meaning is never drawn below this (30 pixels on the shared image).
    static let minimumMeaningSize: CGFloat = 10
    /// How many sizes are tried between the largest and the smallest.
    static let steps = 8

    // MARK: - Layout shared with `ShareCardArt`

    static let panelPadding: CGFloat = 18
    static let panelMargin: CGFloat = 22
    /// Space between the lines of the panel when it carries a meaning.
    static let spacing: CGFloat = 10
    static let meaningLineSpacing: CGFloat = 2
    static let referenceHeight: CGFloat = 19
    static let creditSize: CGFloat = 10

    // MARK: - Estimates

    /// Amiri Quran lines are about 2.45 times the font size; the card adds 0.35 of spacing.
    static let arabicLineFactor: CGFloat = 2.8
    /// Average width of an Arabic letter as a share of the font size (isolated forms, so high).
    static let arabicCharacterWidth: CGFloat = 0.5
    static let latinLineFactor: CGFloat = 1.22
    static let latinCharacterWidth: CGFloat = 0.56
    /// Full width scripts (Chinese, Japanese, Korean and similar).
    static let wideCharacterWidth: CGFloat = 1.05
    /// Lines never fill completely because words wrap whole.
    static let wrapSlack: CGFloat = 1.08
    static let heightSafety: CGFloat = 4

    /// The width of `text` in units of the font size, for the meaning and credit lines.
    static func widthUnits(_ text: String) -> CGFloat {
        var units: CGFloat = 0
        for scalar in text.unicodeScalars {
            units += scalar.value >= 0x2E80 ? wideCharacterWidth : latinCharacterWidth
        }
        return units
    }

    /// How many lines a run of `units` takes at `fontSize` in `width`. At least one.
    static func lineCount(units: CGFloat, fontSize: CGFloat, width: CGFloat) -> Int {
        guard width > 0, units > 0 else { return 1 }
        let lines = (units * fontSize * wrapSlack / width).rounded(.up)
        return max(1, Int(lines))
    }

    /// Lines for a text that may hold line breaks of its own.
    static func lineCount(text: String, fontSize: CGFloat, width: CGFloat) -> Int {
        var total = 0
        for part in text.split(separator: "\n", omittingEmptySubsequences: false) {
            total += lineCount(units: widthUnits(String(part)), fontSize: fontSize, width: width)
        }
        return max(1, total)
    }

    static func arabicHeight(characters: Int, fontSize: CGFloat, width: CGFloat) -> CGFloat {
        let lines = lineCount(units: CGFloat(max(0, characters)) * arabicCharacterWidth, fontSize: fontSize, width: width)
        return CGFloat(lines) * fontSize * arabicLineFactor
    }

    static func meaningHeight(_ meaning: String, fontSize: CGFloat, width: CGFloat) -> CGFloat {
        let lines = lineCount(text: meaning, fontSize: fontSize, width: width)
        return CGFloat(lines) * (fontSize * latinLineFactor + meaningLineSpacing)
    }

    static func creditHeight(_ credit: String, width: CGFloat) -> CGFloat {
        let lines = lineCount(text: credit, fontSize: creditSize, width: width)
        return CGFloat(lines) * (creditSize * latinLineFactor).rounded(.up)
    }

    // MARK: - Decision

    /// Tries the sizes from largest to smallest and returns the first at which the Arabic,
    /// the whole meaning, the reference and the credit fit in a box of `width` by `height`.
    static func decide(
        arabicCharacters: Int,
        meaning: String,
        credit: String,
        width: CGFloat,
        height: CGFloat,
        baseArabicSize: CGFloat
    ) -> Decision {
        guard width > 0, height > 0 else { return .tooLong }
        let fixed = spacing * 3 + referenceHeight + creditHeight(credit, width: width) + heightSafety
        let available = height - fixed
        guard available > 0 else { return .tooLong }
        let topArabic = max(baseArabicSize, minimumArabicSize)
        for step in 0...steps {
            let t = CGFloat(steps - step) / CGFloat(steps)
            let arabicSize = minimumArabicSize + (topArabic - minimumArabicSize) * t
            let meaningSize = minimumMeaningSize + (maximumMeaningSize - minimumMeaningSize) * t
            let needed = arabicHeight(characters: arabicCharacters, fontSize: arabicSize, width: width)
                + meaningHeight(meaning, fontSize: meaningSize, width: width)
            if needed <= available {
                return .fits(Plan(arabicSize: arabicSize, meaningSize: meaningSize))
            }
        }
        return .tooLong
    }

    /// The inside of the card's text panel for a card of `cardSize` whose panel spans
    /// `band` (fractions of the height).
    static func panelInnerSize(cardSize: CGSize, band: (top: CGFloat, bottom: CGFloat)) -> CGSize {
        CGSize(
            width: cardSize.width - 2 * panelMargin - 2 * panelPadding,
            height: cardSize.height * (band.bottom - band.top) - 2 * panelPadding
        )
    }
}
