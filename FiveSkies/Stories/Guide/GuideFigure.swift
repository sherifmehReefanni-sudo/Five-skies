import Foundation

/// The small drawings a how-to step can show. The content picks one per section with the optional
/// `"figure": "<id>"` field; the app never chooses a drawing from the words of a step.
/// An id the app does not know, a missing id and "none" all mean no drawing.
enum GuideFigure: String, CaseIterable, Equatable, Sendable {
    case stand
    case raiseHands = "raise-hands"
    case bow
    case rise
    case prostrate
    case sit
    case salam
    case washHands = "wash-hands"
    case rinseMouth = "rinse-mouth"
    case rinseNose = "rinse-nose"
    case washFace = "wash-face"
    case washArms = "wash-arms"
    case wipeHead = "wipe-head"
    case wipeEars = "wipe-ears"
    case washFeet = "wash-feet"
    case intention

    /// The id that says "no drawing" out loud. Same result as leaving the field out.
    static let noneID = "none"

    /// Every id the content may send, in the order of the schema note, ending with "none".
    static var allIDs: [String] {
        allCases.map(\.rawValue) + [noneID]
    }

    /// Reads an id as sent. Spaces around it and capital letters are forgiven.
    init?(id: String?) {
        guard let id else { return nil }
        let cleaned = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let figure = GuideFigure(rawValue: cleaned) else { return nil }
        self = figure
    }

    /// What VoiceOver says for the drawing. Plain names of a posture or a body part, nothing more.
    var accessibilityLabel: String {
        "Figure: \(spokenName)"
    }

    var spokenName: String {
        switch self {
        case .stand: return "standing"
        case .raiseHands: return "raising the hands"
        case .bow: return "bowing"
        case .rise: return "rising"
        case .prostrate: return "prostrating"
        case .sit: return "sitting"
        case .salam: return "turning the head"
        case .washHands: return "washing the hands"
        case .rinseMouth: return "rinsing the mouth"
        case .rinseNose: return "rinsing the nose"
        case .washFace: return "washing the face"
        case .washArms: return "washing the arms"
        case .wipeHead: return "wiping the head"
        case .wipeEars: return "wiping the ears"
        case .washFeet: return "washing the feet"
        case .intention: return "intention"
        }
    }
}

extension StorySection {
    /// The drawing for this step, or nil when the content names none or names one the app does not have.
    var guideFigure: GuideFigure? {
        GuideFigure(id: figure)
    }
}
