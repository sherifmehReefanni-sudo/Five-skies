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

/// What a paragraph is, from the `span` class sunnah.com put around it (Hisn al-Muslim).
/// Everything outside those spans, and every Bukhari and Muslim paragraph, is `.body`.
enum HadithBlockRole: String, Equatable, Sendable {
    case body
    case transliteration
    case translation
    /// `reference_label` and `hisn_english_reference`, kept together on one line.
    case reference
    /// `hisn_arabic_instructions` on the Arabic side.
    case arabicInstructions

    /// The small caption over the block: sunnah.com's own name for the part (Fable, Dec 1), or nil.
    var caption: String? {
        switch self {
        case .transliteration:
            return "Transliteration"
        case .translation:
            return "Translation"
        case .body, .reference, .arabicInstructions:
            return nil
        }
    }
}

/// One paragraph of hadith text.
struct HadithParagraph: Equatable, Sendable {
    var runs: [HadithRun]
    var role: HadithBlockRole = .body

    var plainText: String { runs.map(\.text).joined() }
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

    /// Fable, HANDOFF "Fable decision on the Hisn al-Muslim spans" (Dec 1, 2026): a `span` whose class
    /// is in this table becomes its own block with this role, in the order sent. A `span` with any other
    /// class, or none, stays inline and keeps its words. If a probe shows a new class in hisn, stop and ask.
    static let spanRoles: [String: HadithBlockRole] = [
        "transliteration": .transliteration,
        "translation": .translation,
        "reference_label": .reference,
        "hisn_english_reference": .reference,
        "hisn_arabic_instructions": .arabicInstructions,
    ]

    /// The role for a `class` attribute value: the first class name found in `spanRoles`, or nil.
    static func spanRole(forClass value: String?) -> HadithBlockRole? {
        guard let value else { return nil }
        let names = value.split(whereSeparator: { character in
            character.unicodeScalars.allSatisfy { HadithMarkup.isHTMLSpace($0) }
        })
        for name in names {
            if let role = spanRoles[String(name)] { return role }
        }
        return nil
    }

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
    /// Each text is parsed once: screens ask again on every redraw and get the kept answer.
    static func paragraphs(_ html: String) -> [HadithParagraph] {
        let key = NSString(string: html)
        // Checked byte for byte: two texts can count as equal and still differ in their characters.
        if let kept = parsed.object(forKey: key), kept.html.utf8.elementsEqual(html.utf8) {
            return kept.paragraphs
        }
        let paragraphs = parse(html)
        parsed.setObject(Parsed(html: html, paragraphs: paragraphs), forKey: key)
        return paragraphs
    }

    /// Reads the HTML from scratch, without the kept answers.
    static func parse(_ html: String) -> [HadithParagraph] {
        var parser = Parser(scalars: Array(html.unicodeScalars))
        return parser.run()
    }

    private final class Parsed {
        /// The text the paragraphs were read from.
        let html: String
        let paragraphs: [HadithParagraph]

        init(html: String, paragraphs: [HadithParagraph]) {
            self.html = html
            self.paragraphs = paragraphs
        }
    }

    /// In memory only. The system empties it when memory is short.
    private static let parsed: NSCache<NSString, Parsed> = {
        let cache = NSCache<NSString, Parsed>()
        cache.countLimit = 1_000
        return cache
    }()

    /// Plain text with paragraphs joined by a blank line. For chapter titles and short lines.
    static func plainText(_ html: String) -> String {
        paragraphs(html).map(\.plainText).joined(separator: "\n\n")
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
        /// The `class` attribute as written, or nil when there is none.
        var className: String? = nil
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
        /// One entry per open `span`: its block role, or nil for an inline span.
        var spanStack: [HadithBlockRole?] = []
        /// True right after a reference span closed and made a paragraph, with nothing since,
        /// so a following reference span joins that paragraph on the same line.
        var referenceJoinable = false
        /// Set when a reference paragraph was reopened: the next text gets one space before it
        /// unless either side already has whitespace there.
        var needsJoinSpace = false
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

        /// The role of the innermost open role span, or `.body`.
        private var currentRole: HadithBlockRole {
            for entry in spanStack.reversed() {
                if let role = entry { return role }
            }
            return .body
        }

        private mutating func handle(_ tag: Tag) {
            if tag.name == "span" {
                handleSpan(tag)
                return
            }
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

        /// A role span is its own block: the paragraph ends when it opens and when it closes, and the
        /// outer role comes back after it. Any other span changes nothing, as before.
        private mutating func handleSpan(_ tag: Tag) {
            if tag.closing {
                guard let entry = spanStack.last else { return }
                if let role = entry {
                    // The paragraph ends while it still carries this span's role.
                    let emitted = endParagraph()
                    spanStack.removeLast()
                    referenceJoinable = emitted && role == .reference
                } else {
                    spanStack.removeLast()
                }
                return
            }
            if tag.selfClosing { return }
            guard let role = HadithMarkup.spanRole(forClass: tag.className) else {
                spanStack.append(nil)
                return
            }
            if role == .reference, referenceJoinable, runs.isEmpty,
               let last = paragraphs.last, last.role == .reference {
                // Label then reference: one paragraph, on one line.
                paragraphs.removeLast()
                runs = last.runs
                needsJoinSpace = true
                afterSpace = true
                referenceJoinable = false
                spanStack.append(role)
                return
            }
            endParagraph()
            referenceJoinable = false
            spanStack.append(role)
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
            let className = closing ? nil : classAttribute(from: cursor, to: close)
            return Tag(name: String(name).lowercased(), closing: closing, selfClosing: selfClosing, end: close + 1, className: className)
        }

        /// The value of the `class` attribute between the tag name and its `>`, or nil.
        /// Values may be double quoted, single quoted or bare. Only `class` is read; nothing else is used.
        private func classAttribute(from start: Int, to close: Int) -> String? {
            var cursor = start
            while cursor < close {
                let scalar = scalars[cursor]
                if HadithMarkup.isHTMLSpace(scalar) || scalar == "/" {
                    cursor += 1
                    continue
                }
                var name = String.UnicodeScalarView()
                while cursor < close {
                    let current = scalars[cursor]
                    if HadithMarkup.isHTMLSpace(current) || current == "=" || current == "/" { break }
                    name.append(current)
                    cursor += 1
                }
                while cursor < close, HadithMarkup.isHTMLSpace(scalars[cursor]) {
                    cursor += 1
                }
                var value: String?
                if cursor < close, scalars[cursor] == "=" {
                    cursor += 1
                    while cursor < close, HadithMarkup.isHTMLSpace(scalars[cursor]) {
                        cursor += 1
                    }
                    var text = String.UnicodeScalarView()
                    if cursor < close, scalars[cursor] == "\"" || scalars[cursor] == "'" {
                        let quote = scalars[cursor]
                        cursor += 1
                        while cursor < close, scalars[cursor] != quote {
                            text.append(scalars[cursor])
                            cursor += 1
                        }
                        cursor += 1
                    } else {
                        while cursor < close, !HadithMarkup.isHTMLSpace(scalars[cursor]) {
                            text.append(scalars[cursor])
                            cursor += 1
                        }
                    }
                    value = String(text)
                }
                if name.isEmpty {
                    cursor += 1
                    continue
                }
                if String(name).lowercased() == "class" {
                    return value ?? ""
                }
            }
            return nil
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
            referenceJoinable = false
            if needsJoinSpace {
                needsJoinSpace = false
                let labelEndsInSpace = runs.last?.text.last?.isWhitespace ?? true
                let referenceStartsWithSpace = text.first?.isWhitespace ?? false
                if !labelEndsInSpace && !referenceStartsWithSpace {
                    appendRun(" ")
                }
            }
            appendRun(text)
        }

        private mutating func appendRun(_ text: String) {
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

        /// Ends the paragraph with the current role. True when a paragraph was added.
        @discardableResult
        private mutating func endParagraph() -> Bool {
            trimTrailingSpaces(includingNewlines: true)
            needsJoinSpace = false
            var emitted = false
            if !runs.isEmpty {
                paragraphs.append(HadithParagraph(runs: runs, role: currentRole))
                emitted = true
                referenceJoinable = false
            }
            runs = []
            afterSpace = true
            return emitted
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
