import SwiftUI
import UIKit

// A light clock and battery over a sky, in the light skin.
//
// The window follows the skin, so in Iznik the system draws the status bar dark, also over a night
// sky, where it cannot be read. SwiftUI can only say otherwise from iOS 27 on
// (`toolbarColorScheme(_:for: .statusBar)`). Before that, a clear window above the app asks for the
// light style. It takes no touches, says nothing to VoiceOver, and exists only while a screen asks.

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

/// Keeps the clear window while at least one screen asks for the light style.
@MainActor
final class FSStatusBarDesk {
    static let shared = FSStatusBarDesk()

    private(set) var asking: Set<UUID> = []
    private var window: UIWindow?

    func set(_ id: UUID, asksForLight: Bool) {
        if asksForLight {
            asking.insert(id)
        } else {
            asking.remove(id)
        }
        update()
    }

    private func update() {
        guard !asking.isEmpty else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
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
