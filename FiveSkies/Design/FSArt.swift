import SwiftUI

/// The front door to the drawn ornament: original geometry, no assets, no lettering. Every item is a
/// `Shape`, so it scales to any size, takes any token colour and is only worked out again when its
/// size changes. Stroke the line work with a thin line; fill the closed ones.
///
/// Where it belongs: on a hero, at the edge of a screen, or as a small mark. Never as a pattern
/// behind text people read.
enum FSArt {
    /// A band of stars and polygons between two rules. Stroke it, 18 to 36 points tall.
    typealias Band = FSGirihBand
    /// One pointed arch, closed along the foot. Fill, stroke or clip with it.
    typealias Arch = FSPointedArch
    /// A row of pointed arches, for the edge where a sky or a hero meets the page.
    typealias Arcade = FSArchRow
    /// A large rosette of 8, 12 or 16 folds, for a corner of a hero. Stroke it.
    typealias Rosette = FSFoldRosette

    /// The eight point star of the tile work, as one closed outline. Fill or stroke it.
    struct Star: Shape {
        var points: Int = 8

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let radius = min(rect.width, rect.height) / 2
            guard radius > 0 else { return path }
            FSOrnamentGeometry.addStar(
                to: &path,
                center: CGPoint(x: rect.midX, y: rect.midY),
                outer: radius,
                inner: radius * FSOrnamentGeometry.starInnerRatio(points: points, skip: 2),
                points: points
            )
            return path
        }
    }

    /// Stars and crosses: eight point stars that touch tip to tip, so the gaps between them become
    /// pointed crosses. A whole number of stars fits the width. Stroke it.
    struct Lattice: Shape {
        /// The width each star aims for.
        var cell: CGFloat = 44

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let columns = FSTileLayout.count(width: rect.width, target: cell)
            guard columns > 0, rect.height > 0, cell > 6 else { return path }
            let side = rect.width / CGFloat(columns)
            let rows = Int((rect.height / side).rounded(.up))
            let radius = side / 2
            let inner = radius * FSOrnamentGeometry.starInnerRatio(points: 8, skip: 2)
            for row in 0..<max(1, rows) {
                for column in 0..<columns {
                    FSOrnamentGeometry.addStar(
                        to: &path,
                        center: CGPoint(
                            x: rect.minX + side * (CGFloat(column) + 0.5),
                            y: rect.minY + side * (CGFloat(row) + 0.5)
                        ),
                        outer: radius,
                        inner: inner,
                        points: 8
                    )
                }
            }
            return path
        }
    }

    /// Arches one inside another, like the niche of a mihrab. Stroke it.
    struct Niche: Shape {
        var arches: Int = 3

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let count = max(1, arches)
            let step = rect.width * 0.5 / CGFloat(count + 1)
            for index in 0..<count {
                let inset = step * CGFloat(index)
                let frame = CGRect(
                    x: rect.minX + inset,
                    y: rect.minY + inset * 1.3,
                    width: rect.width - inset * 2,
                    height: rect.height - inset * 1.3
                )
                guard frame.width > 2, frame.height > 2 else { break }
                path.addPath(FSPointedArch().path(in: frame))
            }
            return path
        }
    }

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

#if DEBUG
struct FSArt_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                FSArt.Star().fill(FSColor.accent).frame(width: 40, height: 40)
                FSArt.Rosette(folds: 16).stroke(FSColor.accent, lineWidth: 1).frame(width: 90, height: 90)
                FSArt.Niche().stroke(FSColor.accent, lineWidth: 1).frame(width: 70, height: 100)
            }
            FSArt.Band().stroke(FSColor.accent, lineWidth: 1).frame(height: 28)
            FSArt.Lattice().stroke(FSColor.accent, lineWidth: 1).frame(height: 120)
        }
        .padding(20)
        .fsGround()
        .environment(\.fsSkin, .iznik)
    }
}
#endif
