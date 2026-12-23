import SwiftUI

/// Controls that a screen shows itself, so the mini player does not show a second set.
enum OwnAudioControls: Hashable, Sendable {
    /// The recitation: a screen with its own play and stop buttons for it.
    case recitation
    /// The narrator, while it reads `source`.
    case narration(source: String)
}

/// Counts the controls on the screen now.
@MainActor
final class AudioScreenControls: ObservableObject {
    static let shared = AudioScreenControls()

    @Published private var counts: [OwnAudioControls: Int] = [:]

    init() {}

    func appeared(_ controls: OwnAudioControls) {
        counts[controls, default: 0] += 1
    }

    func disappeared(_ controls: OwnAudioControls) {
        let left = (counts[controls] ?? 0) - 1
        counts[controls] = left > 0 ? left : nil
    }

    func isOnScreen(_ controls: OwnAudioControls) -> Bool {
        counts[controls] != nil
    }
}

private struct OwnAudioControlsModifier: ViewModifier {
    /// Nil while the screen has no controls to offer.
    let controls: OwnAudioControls?

    func body(content: Content) -> some View {
        content
            .onAppear { appeared(controls) }
            .onDisappear { disappeared(controls) }
            .onChange(of: controls) { old, new in
                disappeared(old)
                appeared(new)
            }
    }

    private func appeared(_ controls: OwnAudioControls?) {
        if let controls { AudioScreenControls.shared.appeared(controls) }
    }

    private func disappeared(_ controls: OwnAudioControls?) {
        if let controls { AudioScreenControls.shared.disappeared(controls) }
    }
}

extension View {
    /// Marks a view that has its own controls for a sound: the mini player stays away while it is
    /// on the screen and `isOn`. Pass `isOn` false whenever the screen cannot stop that sound itself.
    func ownAudioControls(_ controls: OwnAudioControls, isOn: Bool = true) -> some View {
        modifier(OwnAudioControlsModifier(controls: isOn ? controls : nil))
    }
}
