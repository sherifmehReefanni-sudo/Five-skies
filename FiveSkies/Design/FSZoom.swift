import SwiftUI

// The zoom from a card to its screen, and back by dragging down. One pair per card:
//
//     @Namespace private var zoom
//     NavigationLink { DetailView().fsZoomDestination(id: item.id, in: zoom) }
//         label: { Card(item).fsZoomSource(id: item.id, in: zoom) }
//
// Use it for a card with a picture of its own, not for plain rows.

private struct FSZoomDestination<ID: Hashable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    @Environment(\.motionEnabled) private var motionEnabled

    init(id: ID, namespace: Namespace.ID) {
        self.id = id
        self.namespace = namespace
    }

    func body(content: Content) -> some View {
        if motionEnabled {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}

extension View {
    /// Marks the card a screen grows out of. `cornerRadius` is the card's own.
    func fsZoomSource<ID: Hashable>(
        id: ID,
        in namespace: Namespace.ID,
        cornerRadius: CGFloat = FSRadius.medium
    ) -> some View {
        matchedTransitionSource(id: id, in: namespace) { source in
            source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    /// Goes last on the screen that grows out of the card with the same `id`. With motion off the
    /// screen comes in the plain system way.
    func fsZoomDestination<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View {
        modifier(FSZoomDestination(id: id, namespace: namespace))
    }
}
