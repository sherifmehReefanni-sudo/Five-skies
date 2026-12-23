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
    let controls: OwnAudioControls

    func body(content: Content) -> some View {
        content
            .onAppear { AudioScreenControls.shared.appeared(controls) }
            .onDisappear { AudioScreenControls.shared.disappeared(controls) }
            .onChange(of: controls) { old, new in
                AudioScreenControls.shared.disappeared(old)
                AudioScreenControls.shared.appeared(new)
            }
    }
}

extension View {
    /// Marks a view that has its own controls for a sound: the mini player stays away while it is
    /// on the screen.
    func ownAudioControls(_ controls: OwnAudioControls) -> some View {
        modifier(OwnAudioControlsModifier(controls: controls))
    }
}

/// When a small looping animation beside a sound may run. Pure.
enum AudioMotion {
    static func animates(isPlaying: Bool, isOnScreen: Bool, ambientMotion: Bool, isLowPower: Bool) -> Bool {
        isPlaying && isOnScreen && ambientMotion && !isLowPower
    }
}

/// Follows the iPhone's Low Power Mode.
@MainActor
final class LowPowerMode: ObservableObject {
    static let shared = LowPowerMode()

    @Published private(set) var isOn = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isOn = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}
