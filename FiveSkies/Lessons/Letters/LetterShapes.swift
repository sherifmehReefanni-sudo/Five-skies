import SwiftUI

// Letters are never mirrored, whatever the direction of the page: a mirrored ba is not a letter.
// (Shapes mirror by themselves in a right to left layout unless they say otherwise.)

/// The shape ba, ta and tha share.
struct LetterBowl: Shape {
    var inset: CGFloat = 28

    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        let map = LetterMap(size: rect.size, inset: inset)
        var path = Path()
        path.move(to: map.place(LetterOutline.start))
        for curve in LetterOutline.curves {
            path.addQuadCurve(
                to: map.place(CGPoint(x: curve[2], y: curve[3])),
                control: map.place(CGPoint(x: curve[0], y: curve[1]))
            )
        }
        path.closeSubpath()
        return path
    }
}

/// The part of the pen's line that light has reached. Stroke it wide and use it as a mask on the shape.
struct LetterStream: Shape {
    var poured: CGFloat

    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    var animatableData: CGFloat {
        get { poured }
        set { poured = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let map = LetterMap(size: rect.size)
        var path = Path()
        for (index, point) in LetterSpine.points.enumerated() {
            if index == 0 { path.move(to: map.place(point)) } else { path.addLine(to: map.place(point)) }
        }
        return path.trimmedPath(from: 0, to: min(max(poured, 0), 1))
    }
}

/// One dot, filling its frame.
struct LetterDotShape: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / (2 * LetterDot.reach)
        var path = Path()
        for (index, corner) in LetterDot.corners.enumerated() {
            let place = CGPoint(x: rect.midX + corner.x * scale, y: rect.midY + corner.y * scale)
            if index == 0 { path.move(to: place) } else { path.addLine(to: place) }
        }
        path.closeSubpath()
        return path
    }
}

/// Light, from cream at the top to amber.
private var letterLight: LinearGradient {
    LinearGradient(colors: [HandsOnInk.lightTop, HandsOnInk.lightBottom], startPoint: .top, endPoint: .bottom)
}

/// The shape with as much light in it as was poured.
struct LetterBowlPicture: View {
    let poured: CGFloat
    /// Points for one letter unit, as `LetterMap` gives it.
    let scale: CGFloat

    var body: some View {
        ZStack {
            LetterBowl().fill(HandsOnInk.gold.opacity(0.16))
            LetterBowl().stroke(HandsOnInk.gold.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            LetterBowl()
                .fill(letterLight)
                .mask {
                    LetterStream(poured: poured)
                        .stroke(style: StrokeStyle(lineWidth: LetterSpine.width * scale, lineCap: .butt, lineJoin: .round))
                }
                .shadow(color: HandsOnInk.lightBottom.opacity(0.85), radius: poured >= 1 ? 22 : 13)
        }
    }
}

/// A dot that springs from where it was tapped to its place on the letter.
struct LetterDotPicture: View {
    let from: CGPoint?
    let to: CGPoint
    let side: CGFloat

    @Environment(\.motionEnabled) private var motion
    @State private var hasArrived = false

    var body: some View {
        let start = motion ? (from ?? to) : to
        LetterDotShape()
            .fill(letterLight)
            .frame(width: side, height: side)
            .shadow(color: HandsOnInk.lightBottom.opacity(0.85), radius: 10)
            .position(hasArrived ? to : start)
            .onAppear {
                withAnimation(motion ? .spring(response: 0.45, dampingFraction: 0.7) : nil) {
                    hasArrived = true
                }
            }
    }
}

/// A dot on the wrong side: it drops away.
struct LetterStrayDot: View {
    let at: CGPoint
    let side: CGFloat

    @State private var hasFallen = false

    var body: some View {
        LetterDotShape()
            .fill(HandsOnInk.gold)
            .frame(width: side, height: side)
            .position(x: at.x, y: at.y + (hasFallen ? 170 : 0))
            .opacity(hasFallen ? 0 : 1)
            .onAppear {
                withAnimation(.easeIn(duration: 0.6)) {
                    hasFallen = true
                }
            }
    }
}

/// The bright spot that shows where to slide: it runs from the end of the light to the left end.
/// At rest it waits where the light ends.
struct LetterGuide: View {
    let map: LetterMap
    let poured: CGFloat

    var body: some View {
        AmbientTimeline(every: AmbientPace.streak) { time in
            let run = time.map { MotionWave.fraction($0 * 0.32) } ?? 0
            let start = max(poured, 0.06)
            let place = LetterSpine.point(at: start + (0.97 - start) * CGFloat(run))
            Circle()
                .fill(Color.white)
                .frame(width: 22, height: 22)
                .opacity(time == nil ? 0.9 : 0.9 * sin(run * Double.pi))
                .position(map.place(place))
        }
        .ambientMotionWhileOnScreen()
    }
}

/// One finished letter with its name, for the row of three at the end.
struct LetterFigure: View {
    let letter: LessonLetter

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let map = LetterMap(size: proxy.size, inset: 2)
                ZStack {
                    LetterBowl(inset: 2).fill(letterLight)
                    ForEach(0..<letter.dotCount, id: \.self) { index in
                        LetterDotShape()
                            .fill(letterLight)
                            .frame(width: 2 * LetterDot.reach * map.scale, height: 2 * LetterDot.reach * map.scale)
                            .position(map.place(letter.dots[index]))
                    }
                }
                .shadow(color: HandsOnInk.lightBottom.opacity(0.6), radius: 9)
            }
            .aspectRatio(0.9, contentMode: .fit)
            Text(verbatim: letter.name)
                .fsDisplayFont(size: 22, relativeTo: .title3)
                .foregroundStyle(HandsOnInk.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(letter.name). \(letter.dotsInWords)."))
    }
}
