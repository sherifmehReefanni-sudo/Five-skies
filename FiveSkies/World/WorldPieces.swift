import SwiftUI

/// The eight-pointed star the whole app is cut from: marks, tiles, lanterns, ayah numbers.
struct WorldStar: Shape {
    private static let points: [(Double, Double)] = [
        (17, 2), (21.4, 6.4), (27.6, 6.4), (27.6, 12.6), (32, 17), (27.6, 21.4), (27.6, 27.6), (21.4, 27.6),
        (17, 32), (12.6, 27.6), (6.4, 27.6), (6.4, 21.4), (2, 17), (6.4, 12.6), (6.4, 6.4), (12.6, 6.4)
    ]

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 34
        let origin = CGPoint(x: rect.midX - 17 * scale, y: rect.midY - 17 * scale)
        var path = Path()
        for (index, point) in Self.points.enumerated() {
            let place = CGPoint(x: origin.x + point.0 * scale, y: origin.y + point.1 * scale)
            if index == 0 { path.move(to: place) } else { path.addLine(to: place) }
        }
        path.closeSubpath()
        return path
    }
}

/// One fifth of a tile, a wedge from the middle. Fajr is the first, clockwise from the top.
struct WorldWedge: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center, radius: max(rect.width, rect.height),
            startAngle: .degrees(-90 + 72 * Double(index)), endAngle: .degrees(-90 + 72 * Double(index + 1)), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The five lines between the wedges.
private struct WorldSpokes: Shape {
    func path(in rect: CGRect) -> Path {
        let reach = max(rect.width, rect.height)
        var path = Path()
        for index in 0..<5 {
            let angle = Angle.degrees(-90 + 72 * Double(index)).radians
            path.move(to: CGPoint(x: rect.midX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX + CGFloat(cos(angle)) * reach, y: rect.midY + CGFloat(sin(angle)) * reach))
        }
        return path
    }
}

/// The tile of one day: a star with a coloured fifth for each prayer that was marked, and a small
/// bright star in the middle when all five are there. Purely a picture; give it its own label.
struct WorldTile: View {
    let done: Set<Prayer>
    var field: Color = .white.opacity(0.14)
    var line: Color = .white.opacity(0.7)
    var lineWidth: CGFloat = 1.2

    private var isComplete: Bool { done.count == Prayer.allCases.count }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                WorldStar().fill(field)
                ZStack {
                    ForEach(Array(Prayer.allCases.enumerated()), id: \.offset) { index, prayer in
                        if done.contains(prayer) {
                            WorldWedge(index: index).fill(Color(hex: WorldSky.of(prayer).tile))
                                .transition(.scale(scale: 0.2).combined(with: .opacity))
                        }
                    }
                    if !done.isEmpty {
                        WorldSpokes().stroke(Color(hex: 0x0B1030), lineWidth: max(side * 0.03, 0.6))
                    }
                    if isComplete {
                        WorldStar().fill(.white).frame(width: side * 0.42, height: side * 0.42)
                        Circle().fill(Color(hex: 0x12399E)).frame(width: side * 0.15, height: side * 0.15)
                    }
                }
                .frame(width: side, height: side)
                .clipShape(WorldStar())
                WorldStar().stroke(line, style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A hanging lantern on the Learn path. Lit ones glow. Purely a picture.
struct WorldLantern: View {
    let isLit: Bool

    var body: some View {
        GeometryReader { proxy in
            let unit = proxy.size.width / 60
            ZStack {
                if isLit {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(hex: 0xFFC76E, opacity: 0.75), Color(hex: 0xFFB04A, opacity: 0)],
                            center: .center, startRadius: 58 * unit * 0.2, endRadius: 58 * unit))
                        .frame(width: 116 * unit, height: 116 * unit)
                        .position(x: 30 * unit, y: 42 * unit)
                }
                Path { path in
                    path.move(to: CGPoint(x: 30 * unit, y: -14 * unit))
                    path.addLine(to: CGPoint(x: 30 * unit, y: 8 * unit))
                    path.move(to: CGPoint(x: 22 * unit, y: 14 * unit))
                    path.addLine(to: CGPoint(x: 30 * unit, y: 6 * unit))
                    path.addLine(to: CGPoint(x: 38 * unit, y: 14 * unit))
                    path.move(to: CGPoint(x: 30 * unit, y: 70 * unit))
                    path.addLine(to: CGPoint(x: 30 * unit, y: 76 * unit))
                }
                .stroke(Color(hex: 0xFFE3AE), style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round, lineJoin: .round))
                ZStack {
                    if isLit {
                        WorldStar().fill(RadialGradient(
                            stops: [
                                .init(color: Color(hex: 0xFFF6DA), location: 0),
                                .init(color: Color(hex: 0xFFC76E), location: 0.45),
                                .init(color: Color(hex: 0xE07A2C), location: 1)
                            ],
                            center: .center, startRadius: 0, endRadius: 29 * unit))
                    } else {
                        WorldStar().fill(Color(hex: 0x2B1A3D, opacity: 0.86))
                    }
                    WorldStar().stroke(Color(hex: 0xFFE3AE), style: StrokeStyle(lineWidth: 2.4 * unit, lineJoin: .round))
                    WorldStar()
                        .stroke(isLit ? Color(hex: 0x8A3E12) : Color(hex: 0xFFE3AE, opacity: 0.5), lineWidth: 1.4 * unit)
                        .frame(width: 35 * unit, height: 35 * unit)
                }
                .frame(width: 58.5 * unit, height: 58.5 * unit)
                .position(x: 30 * unit, y: 42 * unit)
            }
        }
        .aspectRatio(60.0 / 78.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Gives a little under the finger. Still with motion off.
private struct WorldPressed: ViewModifier {
    let isPressed: Bool
    let scale: CGFloat

    func body(content: Content) -> some View {
        PressScaleLabel(label: content, isPressed: isPressed, pressedScale: scale)
    }
}

/// Big soft buttons that stand on a sky or in a lantern.
struct WorldButtonStyle: ButtonStyle {
    var fill: Color
    var ink: Color
    var isWide = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, 24)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: 52)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .modifier(WorldPressed(isPressed: configuration.isPressed, scale: 0.95))
    }
}

/// A round button for a single symbol on a sky.
struct WorldRoundButtonStyle: ButtonStyle {
    var fill: Color = Color(hex: 0x140A28, opacity: 0.45)
    var ink: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(ink)
            .frame(minWidth: 48, minHeight: 48)
            .background(fill, in: Circle())
            .contentShape(Circle())
            .modifier(WorldPressed(isPressed: configuration.isPressed, scale: 0.9))
    }
}
