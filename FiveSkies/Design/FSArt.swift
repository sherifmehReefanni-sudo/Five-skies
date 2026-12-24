import SwiftUI

/// Drawn marks that belong to no single component: original geometry, no assets, no lettering. The
/// eight-pointed star the app is cut from is `WorldStar`, in the World folder.
enum FSArt {
    /// The tick used by every done mark. Stroke it with round caps; trim it to draw it.
    struct Tick: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.53))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.73, y: rect.minY + rect.height * 0.35))
            return path
        }
    }
}
