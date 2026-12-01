import Foundation

/// A piece of hadith text with one style.
struct HadithRun: Equatable, Sendable {
    var text: String
    var bold: Bool
    var italic: Bool
    /// From `sup`: shown raised and small, in the same place.
    var superscript: Bool

    init(_ text: String, bold: Bool = false, italic: Bool = false, superscript: Bool = false) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.superscript = superscript
    }
}

/// One paragraph of hadith text.
struct HadithParagraph: Equatable, Sendable {
    var runs: [HadithRun]

    var plainText: String { runs.map(\.text).joined() }

    /// The paragraph with bold and italic as inline presentation intents.
    var attributed: AttributedString {
        var result = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty {
                piece.inlinePresentationIntent = intent
            }
            result.append(piece)
        }
        return result
    }
}

/// Reads the small HTML in sunnah.com bodies, chapter titles and intros (Fable answer 3).
/// Pure Swift: no web view and no HTML importer. Words are never changed, trimmed inside or
/// reordered. Only the whitespace HTML itself collapses is collapsed, and paragraph ends are trimmed.
enum HadithMarkup {
    /// What a known tag does.
    enum Rule: Equatable, Sendable {
        /// Ends the paragraph.
        case paragraph
        /// Starts a new line inside the paragraph.
        case lineBreak
        case bold
        case italic
        /// Keeps the inner words and drops the address.
        case link
        /// Raised and small, same characters in the same place (`sup`).
        case superscript
        /// Content dropped entirely and never interpreted.
        case skipContent
    }

    /// The allow list. Every tag not listed here is dropped and its inner text kept, in order.
    /// Tag probe (Nov 30): Bukhari and Muslim use p, br, a and i. `sup` is Hisn al-Muslim footnote numbers.
    /// Block tags (F2) are paragraph breaks. `td` and `th` end a paragraph too, so table cells never merge.
    static let rules: [String: Rule] = [
        "p": .paragraph,
        "br": .lineBreak,
        "b": .bold,
        "strong": .bold,
        "i": .italic,
        "em": .italic,
        "a": .link,
        "sup": .superscript,
        // F2: block tags end the paragraph, so two blocks never run their words together.
        "div": .paragraph,
        "li": .paragraph,
        "ul": .paragraph,
        "ol": .paragraph,
        "blockquote": .paragraph,
        "table": .paragraph,
        "tr": .paragraph,
        "td": .paragraph,
        "th": .paragraph,
        "h1": .paragraph,
        "h2": .paragraph,
        "h3": .paragraph,
        "h4": .paragraph,
        "h5": .paragraph,
        "h6": .paragraph,
        "script": .skipContent,
        "style": .skipContent,
    ]

    /// Named entities we decode. Any other named entity stays exactly as written.
    static let namedEntities: [String: String] = [
        "amp": "&",
        "lt": "<",
        "gt": ">",
        "quot": "\"",
        "apos": "'",
        "nbsp": "\u{00A0}",
        "hellip": "\u{2026}",
        "ndash": "\u{2013}",
        "mdash": "\u{2014}",
        "lsquo": "\u{2018}",
        "rsquo": "\u{2019}",
        "ldquo": "\u{201C}",
        "rdquo": "\u{201D}",
    ]

    /// The HTML as paragraphs of styled runs. Empty paragraphs are left out.
    static func paragraphs(_ html: String) -> [HadithParagraph] {
        var parser = Parser(scalars: Array(html.unicodeScalars))
        return parser.run()
    }

    /// Plain text with paragraphs joined by a blank line. For chapter titles and short lines.
    static func plainText(_ html: String) -> String {
        paragraphs(html).map(\.plainText).joined(separator: "\n\n")
    }

    /// The whole text as one attributed string, paragraphs joined by a blank line.
    static func attributed(_ html: String) -> AttributedString {
        var result = AttributedString()
        for (index, paragraph) in paragraphs(html).enumerated() {
            if index > 0 {
                result.append(AttributedString("\n\n"))
            }
            result.append(paragraph.attributed)
        }
        return result
    }

    /// Decodes numeric (`&#65;`, `&#x41;`) and the named entities above. Anything else stays as written.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let scalars = Array(text.unicodeScalars)
        var output = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == "&", let found = entity(in: scalars, at: index) {
                output.append(contentsOf: found.text.unicodeScalars)
                index = found.end
            } else {
                output.append(scalar)
                index += 1
            }
        }
        return String(output)
    }

    /// Reads one entity starting at `&`. Returns its text and the index after `;`, or nil.
    private static func entity(in scalars: [Unicode.Scalar], at start: Int) -> (text: String, end: Int)? {
        var index = start + 1
        var name = String.UnicodeScalarView()
        while index < scalars.count, scalars[index] != ";" {
            let scalar = scalars[index]
            let isNameScalar = scalar == "#" || isASCIILetterOrDigit(scalar)
            guard isNameScalar, name.count < 32 else { return nil }
            name.append(scalar)
            index += 1
        }
        guard index < scalars.count, scalars[index] == ";", !name.isEmpty else { return nil }
        let raw = String(name)
        let end = index + 1
        if raw.hasPrefix("#") {
            let digits = raw.dropFirst()
            let value: UInt32?
            if digits.hasPrefix("x") || digits.hasPrefix("X") {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits, radix: 10)
            }
            guard let value, value != 0, let decoded = Unicode.Scalar(value) else { return nil }
            return (text: String(Character(decoded)), end: end)
        }
        guard let decoded = namedEntities[raw] else { return nil }
        return (text: decoded, end: end)
    }

    static func isASCIILetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 48...57, 65...90, 97...122:
            return true
        default:
            return false
        }
    }

    static func isASCIILetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 65...90, 97...122:
            return true
        default:
            return false
        }
    }

    /// The whitespace HTML collapses: space, tab, line feed, form feed, carriage return.
    static func isHTMLSpace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x20, 0x09, 0x0A, 0x0C, 0x0D:
            return true
        default:
            return false
        }
    }

    // MARK: - Parser

    private struct Tag {
        let name: String
        let closing: Bool
        let selfClosing: Bool
        let end: Int
    }

    private struct Parser {
        let scalars: [Unicode.Scalar]
        var index = 0
        var pending = String.UnicodeScalarView()
        var paragraphs: [HadithParagraph] = []
        var runs: [HadithRun] = []
        var boldDepth = 0
        var italicDepth = 0
        var superDepth = 0
        /// True at a paragraph or line start and after a collapsed space, so the next space is dropped.
        var afterSpace = true

        init(scalars: [Unicode.Scalar]) {
            self.scalars = scalars
        }

        mutating func run() -> [HadithParagraph] {
            while index < scalars.count {
                let scalar = scalars[index]
                if scalar == "<" {
                    if let end = commentEnd(at: index) {
                        flushText()
                        index = end
                        continue
                    }
                    if let tag = readTag(at: index) {
                        flushText()
                        index = tag.end
                        handle(tag)
                        continue
                    }
                }
                pending.append(scalar)
                index += 1
            }
            flushText()
            endParagraph()
            return paragraphs
        }

        // MARK: Tags

        private mutating func handle(_ tag: Tag) {
            guard !tag.name.isEmpty, let rule = HadithMarkup.rules[tag.name] else { return }
            switch rule {
            case .paragraph:
                endParagraph()
            case .lineBreak:
                lineBreak()
            case .bold:
                if tag.closing {
                    boldDepth = max(0, boldDepth - 1)
                } else if !tag.selfClosing {
                    boldDepth += 1
                }
            case .italic:
                if tag.closing {
                    italicDepth = max(0, italicDepth - 1)
                } else if !tag.selfClosing {
                    italicDepth += 1
                }
            case .superscript:
                if tag.closing {
                    superDepth = max(0, superDepth - 1)
                } else if !tag.selfClosing {
                    superDepth += 1
                }
            case .link:
                break
            case .skipContent:
                if !tag.closing && !tag.selfClosing {
                    skipRawText(until: tag.name)
                }
            }
        }

        /// `<!-- ... -->`: returns the index after it (or the end when it is never closed).
        private func commentEnd(at start: Int) -> Int? {
            guard matches("<!--", at: start) else { return nil }
            var cursor = start + 4
            while cursor < scalars.count {
                if matches("-->", at: cursor) {
                    return cursor + 3
                }
                cursor += 1
            }
            return scalars.count
        }

        /// A tag starting at `<`, or nil when the `<` is plain text.
        private func readTag(at start: Int) -> Tag? {
            var cursor = start + 1
            guard cursor < scalars.count else { return nil }
            // Declarations such as <!DOCTYPE> and processing instructions are dropped.
            if scalars[cursor] == "!" || scalars[cursor] == "?" {
                guard let close = closeIndex(from: cursor) else { return nil }
                return Tag(name: "", closing: false, selfClosing: true, end: close + 1)
            }
            var closing = false
            if scalars[cursor] == "/" {
                closing = true
                cursor += 1
            }
            guard cursor < scalars.count, HadithMarkup.isASCIILetter(scalars[cursor]) else { return nil }
            var name = String.UnicodeScalarView()
            while cursor < scalars.count {
                let scalar = scalars[cursor]
                guard HadithMarkup.isASCIILetterOrDigit(scalar) || scalar == "-" || scalar == ":" else { break }
                name.append(scalar)
                cursor += 1
            }
            guard let close = closeIndex(from: cursor) else { return nil }
            let selfClosing = close > start && scalars[close - 1] == "/"
            return Tag(name: String(name).lowercased(), closing: closing, selfClosing: selfClosing, end: close + 1)
        }

        /// The index of the `>` that ends a tag, skipping quoted attribute values.
        private func closeIndex(from start: Int) -> Int? {
            var cursor = start
            var quote: Unicode.Scalar?
            while cursor < scalars.count {
                let scalar = scalars[cursor]
                if let open = quote {
                    if scalar == open { quote = nil }
                } else if scalar == "\"" || scalar == "'" {
                    quote = scalar
                } else if scalar == ">" {
                    return cursor
                }
                cursor += 1
            }
            return nil
        }

        /// Skips everything up to and including `</name>` (case ignored), as HTML does for script and style.
        private mutating func skipRawText(until name: String) {
            let closer = "</" + name
            var cursor = index
            while cursor < scalars.count {
                if matches(closer, at: cursor, ignoringCase: true) {
                    let after = cursor + closer.unicodeScalars.count
                    if after >= scalars.count || !HadithMarkup.isASCIILetterOrDigit(scalars[after]) {
                        index = (closeIndex(from: after) ?? (scalars.count - 1)) + 1
                        return
                    }
                }
                cursor += 1
            }
            index = scalars.count
        }

        private func matches(_ text: String, at start: Int, ignoringCase: Bool = false) -> Bool {
            let needle = Array(text.unicodeScalars)
            guard start + needle.count <= scalars.count else { return false }
            for offset in 0..<needle.count {
                var left = scalars[start + offset]
                var right = needle[offset]
                if ignoringCase {
                    left = Self.lowered(left)
                    right = Self.lowered(right)
                }
                if left != right { return false }
            }
            return true
        }

        private static func lowered(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
            if (65...90).contains(scalar.value), let lower = Unicode.Scalar(scalar.value + 32) {
                return lower
            }
            return scalar
        }

        // MARK: Text

        /// Collapses HTML whitespace in the pending text, decodes entities and appends it.
        private mutating func flushText() {
            guard !pending.isEmpty else { return }
            var collapsed = String.UnicodeScalarView()
            var lastWasSpace = afterSpace
            for scalar in pending {
                if HadithMarkup.isHTMLSpace(scalar) {
                    if !lastWasSpace {
                        collapsed.append(" ")
                        lastWasSpace = true
                    }
                } else {
                    collapsed.append(scalar)
                    lastWasSpace = false
                }
            }
            pending = String.UnicodeScalarView()
            guard !collapsed.isEmpty else { return }
            afterSpace = lastWasSpace
            append(HadithMarkup.decodeEntities(String(collapsed)))
        }

        private mutating func append(_ text: String) {
            guard !text.isEmpty else { return }
            let bold = boldDepth > 0
            let italic = italicDepth > 0
            let superscript = superDepth > 0
            if let last = runs.last, last.bold == bold, last.italic == italic, last.superscript == superscript {
                runs[runs.count - 1].text += text
            } else {
                runs.append(HadithRun(text, bold: bold, italic: italic, superscript: superscript))
            }
        }

        private mutating func lineBreak() {
            trimTrailingSpaces(includingNewlines: false)
            guard !runs.isEmpty else { return }
            append("\n")
            afterSpace = true
        }

        private mutating func endParagraph() {
            trimTrailingSpaces(includingNewlines: true)
            if !runs.isEmpty {
                paragraphs.append(HadithParagraph(runs: runs))
            }
            runs = []
            afterSpace = true
        }

        /// Removes the collapsed spaces (and our own line breaks) at the end of the paragraph.
        private mutating func trimTrailingSpaces(includingNewlines: Bool) {
            while let last = runs.last {
                var text = last.text
                while let tail = text.unicodeScalars.last, tail == " " || (includingNewlines && tail == "\n") {
                    text.unicodeScalars.removeLast()
                }
                if text.isEmpty {
                    runs.removeLast()
                } else {
                    runs[runs.count - 1].text = text
                    return
                }
            }
        }
    }
}
