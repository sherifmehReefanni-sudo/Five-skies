import SwiftUI

/// The climb on the Learn page: a lantern for each lesson on a winding dotted line, lowest first.
/// The line turns gold up to the next lesson. Drawn on the evening sky of `WorldShot.learn`.
struct LearnPathView: View {
    let state: LessonPathState
    let layout: LearnPathLayout
    /// Filmed lessons whose words are not on this phone yet.
    let missing: Set<LessonKind>
    let open: (LessonKind) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            line
            VStack(spacing: 0) {
                Color.clear.frame(height: layout.topRoom)
                ForEach(Array(state.lessons.enumerated().reversed()), id: \.element) { index, lesson in
                    LearnLampRow(
                        lesson: lesson,
                        isLeft: layout.isLeft(index),
                        isDone: state.done.contains(lesson.rawValue),
                        isNext: state.next == lesson,
                        isMissing: missing.contains(lesson),
                        height: layout.rowHeight
                    ) {
                        open(lesson)
                    }
                    .id(lesson)
                }
                Color.clear.frame(height: LearnPathLayout.foot)
            }
            Text("Learn")
                .fsDisplayFont(size: 34, relativeTo: .largeTitle)
                .foregroundStyle(LessonInk.morningTitle)
                .padding(.leading, 24)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilitySortPriority(1)
        }
        .frame(width: layout.width, height: layout.groundY, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("learnPath")
    }

    private var line: some View {
        let points = layout.points
        let gold = state.goldStretches
        return ZStack(alignment: .topLeading) {
            ForEach(1..<points.count, id: \.self) { index in
                LearnStretch(from: points[index - 1], to: points[index])
                    .stroke(.white.opacity(0.5), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 13]))
                LearnGoldStretch(from: points[index - 1], to: points[index], isGold: index <= gold)
            }
        }
        .frame(width: layout.width, height: layout.groundY, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// One bend of the line, from lamp to lamp.
private struct LearnStretch: Shape {
    let from: CGPoint
    let to: CGPoint

    init(from: (x: Double, y: Double), to: (x: Double, y: Double)) {
        self.from = CGPoint(x: from.x, y: from.y)
        self.to = CGPoint(x: to.x, y: to.y)
    }

    func path(in rect: CGRect) -> Path {
        let middle = (from.y + to.y) / 2
        var path = Path()
        path.move(to: from)
        path.addCurve(to: to, control1: CGPoint(x: from.x, y: middle), control2: CGPoint(x: to.x, y: middle))
        return path
    }
}

private struct LearnGoldStretch: View {
    let from: (x: Double, y: Double)
    let to: (x: Double, y: Double)
    let isGold: Bool

    @Environment(\.motionEnabled) private var motion

    var body: some View {
        LearnStretch(from: from, to: to)
            .trim(from: 0, to: isGold ? 1 : 0)
            .stroke(LessonInk.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            .opacity(isGold ? 1 : 0)
            .animation(motion ? .easeInOut(duration: 1.3) : nil, value: isGold)
    }
}

/// A lamp with its name beside it. The whole row can be tapped.
private struct LearnLampRow: View {
    let lesson: LessonKind
    let isLeft: Bool
    let isDone: Bool
    let isNext: Bool
    let isMissing: Bool
    let height: Double
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.motionEnabled) private var motion

    private var lampWidth: CGFloat { isNext ? 104 : 74 }
    private var lineText: String {
        if isDone { return "Done" }
        return isMissing ? "Downloads when you are online" : lesson.line
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                if isLeft {
                    lamp.padding(.leading, CGFloat(LearnPathLayout.sideMargin) - lampWidth / 2)
                    label
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 0)
                    label
                    lamp.padding(.trailing, CGFloat(LearnPathLayout.sideMargin) - lampWidth / 2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CGFloat(height), maxHeight: CGFloat(height))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .animation(motion ? .spring(response: 0.6, dampingFraction: 0.7) : nil, value: isNext)
        .accessibilityLabel(Text(verbatim: lesson.title))
        .accessibilityValue(Text(verbatim: isNext ? "Next. \(lineText)" : lineText))
        .accessibilityIdentifier("lesson-\(lesson.rawValue)")
    }

    private var lamp: some View {
        AmbientTimeline(every: AmbientPace.drift) { time in
            WorldLantern(isLit: isDone || isNext)
                .frame(width: lampWidth, height: lampWidth * 1.3)
                .rotationEffect(.degrees(time.map(sway) ?? 0), anchor: .top)
        }
        .frame(width: lampWidth, height: lampWidth * 1.3)
        // The middle of the star, not of the frame, hangs on the line.
        .offset(y: -lampWidth * 0.05)
    }

    /// Each lamp swings a little on its own.
    private func sway(_ time: Double) -> Double {
        (MotionWave.breath(time, period: 5, offset: isLeft ? 0 : 0.4) - 0.5) * 5.2
    }

    private var label: some View {
        VStack(alignment: isLeft ? .leading : .trailing, spacing: 2) {
            Text(verbatim: lesson.title)
                .fsDisplayFont(size: isNext ? 26 : 20, relativeTo: .title3)
                .fsSkyText()
            Text(verbatim: lineText)
                .font(.subheadline)
                .fsSkyText(shadow: 0.7)
        }
        .multilineTextAlignment(isLeft ? .leading : .trailing)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 200, alignment: isLeft ? .leading : .trailing)
        .padding(isLeft ? .trailing : .leading, 16)
    }
}
