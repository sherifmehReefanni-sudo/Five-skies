import SwiftUI

// Glass goes on controls that float over content, never on content itself: no cards, no rows, no text
// panels. The system already draws it on navigation bars, tab bars, toolbars and sheets.

private struct FSGlassControl<S: Shape>: ViewModifier {
    let shape: S
    let isInteractive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // Reduce Transparency and Increase Contrast are handled by the system's glass.
            content.glassEffect(Glass.regular.interactive(isInteractive), in: shape)
        } else {
            content
                .background(
                    shape.fsFill(FSColor.panel, shadow: FSSkin.mihrab.ground.opacity(0.18), radius: 8, y: 3)
                )
                .overlay(shape.stroke(FSColor.hairline, lineWidth: 1).allowsHitTesting(false))
        }
    }
}

/// Holds several floating glass controls that sit close together, so the system draws them in one
/// pass and lets them melt into each other. Before iOS 26 it changes nothing.
struct FSGlassGroup<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

extension View {
    /// The background of a control that floats over content: the system's glass on iOS 26 and later,
    /// a solid panel with a hairline before. Give the control its padding and 44 points first, then
    /// this, last. `isInteractive` makes the glass answer to touch; pass false for a label.
    func fsGlassControl<S: Shape>(in shape: S = Capsule(), isInteractive: Bool = true) -> some View {
        modifier(FSGlassControl(shape: shape, isInteractive: isInteractive))
    }
}

#if DEBUG
struct FSGlass_Previews: PreviewProvider {
    static var previews: some View {
        FSGlassGroup {
            HStack(spacing: 12) {
                Text("Go to").padding(.horizontal, 18).frame(minHeight: 44).fsGlassControl()
                Image(systemName: "gearshape").frame(width: 44, height: 44).fsGlassControl(in: Circle())
            }
        }
        .padding(40)
        .background(FSArt.Lattice().stroke(FSColor.accent, lineWidth: 1))
        .environment(\.fsSkin, .iznik)
    }
}
#endif
