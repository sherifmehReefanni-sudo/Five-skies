import Combine
import SwiftUI
import UIKit

// A light clock and battery over a sky, in the light skin.
//
// The window follows the skin, so in Iznik the system draws the status bar dark, also over a night
// sky, where it cannot be read. SwiftUI can only say otherwise from iOS 27 on
// (`toolbarColorScheme(_:for: .statusBar)`). Before that, a clear window above the app asks for the
// light style. It takes no touches, says nothing to VoiceOver, and exists only while a screen asks
// and no light page lies on top.

/// When the status bar has to be light. Pure, so it is unit tested.
enum FSStatusBarRule {
    /// The middle of the clock on every iPhone with this app sits above this line.
    static let clockLine: CGFloat = 44

    /// True while the sky, which ends `foot` points above the bottom of its view, is still behind
    /// the clock.
    static func skyIsBehindClock(bottom: CGFloat, foot: CGFloat) -> Bool {
        bottom - foot > clockLine
    }

    /// The dark skin has a light status bar already.
    static func asksForLight(skin: FSSkin, isOverSky: Bool, isCovered: Bool) -> Bool {
        !skin.isDark && isOverSky && !isCovered
    }
}

private struct FSStatusBarCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var fsStatusBarIsCovered: Bool {
        get { self[FSStatusBarCoveredKey.self] }
        set { self[FSStatusBarCoveredKey.self] = newValue }
    }
}

/// Who wants what of the status bar. Pure, so it is unit tested.
struct FSStatusBarRequests: Equatable {
    /// Screens with a sky behind the clock.
    private(set) var asking: Set<UUID> = []
    /// Light pages that cover them. The screen underneath is not told that it is covered, so the page
    /// has to say so itself.
    private(set) var blocking: Set<UUID> = []

    var wantsLight: Bool { !asking.isEmpty && blocking.isEmpty }

    mutating func set(_ id: UUID, asksForLight: Bool) {
        if asksForLight { asking.insert(id) } else { asking.remove(id) }
    }

    mutating func set(_ id: UUID, blocks: Bool) {
        if blocks { blocking.insert(id) } else { blocking.remove(id) }
    }

    /// The scene is gone and its screens with it. New ones ask again under new names.
    mutating func forgetAll() {
        asking = []
        blocking = []
    }
}

/// Keeps the clear window in step with the requests, and with the scene: iOS may drop the scene in
/// the background and connect a new one, and a window of the old scene is never seen again.
@MainActor
final class FSStatusBarDesk {
    static let shared = FSStatusBarDesk()

    private(set) var requests = FSStatusBarRequests()
    private var window: UIWindow?
    private var watches: Set<AnyCancellable> = []

    init(center: NotificationCenter = .default) {
        center.publisher(for: UIScene.didDisconnectNotification)
            .sink { [weak self] note in
                // Other scenes of the system, such as an external screen, are not ours.
                if let scene = note.object as? UIScene, scene.session.role != .windowApplication { return }
                self?.sceneWentAway()
            }
            .store(in: &watches)
        // Also the second chance when no scene was there yet at the first request.
        center.publisher(for: UIScene.didActivateNotification)
            .sink { [weak self] _ in self?.update() }
            .store(in: &watches)
    }

    func set(_ id: UUID, asksForLight: Bool) {
        requests.set(id, asksForLight: asksForLight)
        update()
    }

    func set(_ id: UUID, blocks: Bool) {
        requests.set(id, blocks: blocks)
        update()
    }

    private func sceneWentAway() {
        requests.forgetAll()
        update()
    }

    private func update() {
        guard requests.wantsLight else {
            discard()
            return
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let held = window?.windowScene, scenes.contains(held) { return }
        discard()
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return
        }
        let clear = FSStatusBarWindow(windowScene: scene)
        clear.windowLevel = .statusBar
        clear.backgroundColor = .clear
        clear.isUserInteractionEnabled = false
        clear.accessibilityElementsHidden = true
        clear.rootViewController = FSLightStatusBarController()
        // Shown, never made key: the app's own window keeps the keyboard.
        clear.isHidden = false
        window = clear
    }

    private func discard() {
        window?.isHidden = true
        window = nil
    }
}

private final class FSStatusBarWindow: UIWindow {
    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

private final class FSLightStatusBarController: UIViewController {
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }
}

private struct FSLightStatusBar: ViewModifier {
    let isOverSky: Bool

    @State private var id = UUID()
    @Environment(\.fsSkin) private var skin
    @Environment(\.fsStatusBarIsCovered) private var isCovered

    // Written out because the private @State above would make the memberwise init private.
    init(isOverSky: Bool) {
        self.isOverSky = isOverSky
    }

    private var asksForLight: Bool {
        FSStatusBarRule.asksForLight(skin: skin, isOverSky: isOverSky, isCovered: isCovered)
    }

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        // Swift 6.4 comes with Xcode 27, the first to know the status bar placement.
        if #available(iOS 27.0, *) {
            content.toolbarColorScheme(asksForLight ? ColorScheme.dark : nil, for: .statusBar)
        } else {
            withWindow(content)
        }
        #else
        withWindow(content)
        #endif
    }

    private func withWindow(_ content: Content) -> some View {
        content
            .onAppear {
                FSStatusBarDesk.shared.set(id, asksForLight: asksForLight)
            }
            .onChange(of: asksForLight) { _, now in
                FSStatusBarDesk.shared.set(id, asksForLight: now)
            }
            .onDisappear {
                FSStatusBarDesk.shared.set(id, asksForLight: false)
            }
    }
}

private struct FSPageBehindStatusBar: ViewModifier {
    @State private var id = UUID()

    // Written out because the private @State above would make the memberwise init private.
    init() {}

    func body(content: Content) -> some View {
        content
            .onAppear {
                FSStatusBarDesk.shared.set(id, blocks: true)
            }
            .onDisappear {
                FSStatusBarDesk.shared.set(id, blocks: false)
            }
    }
}

private struct FSSkyBehindStatusBar: ViewModifier {
    let foot: CGFloat

    @State private var isOverSky = true

    // Written out because the private @State above would make the memberwise init private.
    init(foot: CGFloat) {
        self.foot = foot
    }

    func body(content: Content) -> some View {
        let edge = foot
        content
            .onGeometryChange(for: Bool.self) { proxy in
                FSStatusBarRule.skyIsBehindClock(bottom: proxy.frame(in: .global).maxY, foot: edge)
            } action: { now in
                isOverSky = now
            }
            .modifier(FSLightStatusBar(isOverSky: isOverSky))
    }
}

extension View {
    /// On a full screen that is a sky from top to bottom (Qibla, the welcome, the adhan player):
    /// a light clock and battery in the light skin. Nothing changes in the dark one.
    func fsLightStatusBar(_ isOverSky: Bool = true) -> some View {
        modifier(FSLightStatusBar(isOverSky: isOverSky))
    }

    /// On a sky that scrolls under the status bar, such as Today's hero: light while the sky is behind
    /// the clock, dark again once the page is. `foot` is the height at the bottom that is not sky.
    func fsSkyBehindStatusBar(foot: CGFloat = 0) -> some View {
        modifier(FSSkyBehindStatusBar(foot: foot))
    }

    /// On a full screen cover whose top is the page and not a sky: the status bar goes back to the
    /// skin's own, also when the screen underneath has a sky.
    func fsPageBehindStatusBar() -> some View {
        modifier(FSPageBehindStatusBar())
    }

    /// While something light lies over the whole app (the opening moment), the screens below do not
    /// get to colour the status bar. It can only hold them back.
    func fsStatusBarCovered(_ isCovered: Bool) -> some View {
        transformEnvironment(\.fsStatusBarIsCovered) { covered in
            if isCovered {
                covered = true
            }
        }
    }
}
