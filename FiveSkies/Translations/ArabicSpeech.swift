import SwiftUI

/// Marks Arabic for VoiceOver, so it is read with an Arabic voice and not the phone's own language.
///
/// This works on the accessibility side only: it sets the spoken label or value of a view and never
/// touches the view that draws the text. The string goes in whole and comes out with the same
/// characters; the language is an attribute on top of it (`languageIdentifier`, the attribute
/// Apple documents for choosing the VoiceOver voice).
///
/// - One Arabic text on its own: `Text(verbatim: stored).arabicSpeech(stored)`
/// - Arabic and other words in one element (a button, a combined row):
///   `.accessibilityLabel(ArabicSpeech.text([.arabic(stored), .plain(meaning)]))`
enum ArabicSpeech {
    static let languageIdentifier = "ar"

    /// One piece of a spoken label. `plain` keeps the phone's own voice.
    enum Part: Equatable {
        case arabic(String)
        case plain(String)
    }

    /// The same characters, marked as Arabic for speech.
    static func marked(_ arabic: String) -> AttributedString {
        var spoken = AttributedString(arabic)
        spoken.languageIdentifier = languageIdentifier
        return spoken
    }

    /// The pieces in order with the separator between them. Only the Arabic pieces are marked.
    static func spoken(_ parts: [Part], separator: String = "\n") -> AttributedString {
        var result = AttributedString()
        for (index, part) in parts.enumerated() {
            if index > 0 {
                result += AttributedString(separator)
            }
            switch part {
            case let .arabic(text):
                result += marked(text)
            case let .plain(text):
                result += AttributedString(text)
            }
        }
        return result
    }

    /// `spoken` as a `Text`, for `.accessibilityLabel` and `.accessibilityValue`.
    static func text(_ parts: [Part], separator: String = "\n") -> Text {
        Text(spoken(parts, separator: separator))
    }
}

extension View {
    /// Speaks this view as `arabic`, with an Arabic voice. Pass the same string the view draws.
    /// Nothing about the drawing changes.
    func arabicSpeech(_ arabic: String) -> some View {
        accessibilityLabel(Text(ArabicSpeech.marked(arabic)))
    }
}
