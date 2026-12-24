import SwiftUI
import UIKit

/// The hands-on letters lesson: pour light into one shape from right to left, then make it ba, ta
/// and tha with dots. Fills the space it is given, inside the dark opening of a lantern.
struct LettersLessonView: View {
    private let progress: (Double) -> Void
    private let finish: () -> Void

    @Environment(\.motionEnabled) private var motion
    @Environment(WorldSparks.self) private var sparks: WorldSparks?

    @State private var lesson = LettersLesson()
    /// The last touch of this slide, in letter units.
    @State private var lastTouch: CGPoint?
    @GestureState private var isTouching = false
    /// Where each dot of this letter was tapped, in the stage. Nil when VoiceOver placed it.
    @State private var taps: [CGPoint?] = []
    @State private var stray: CGPoint?
    @State private var misses = 0
    @State private var missed = false
    @State private var dotsPlaced = 0
    @State private var wordsHeight: CGFloat = 0
    @AccessibilityFocusState private var titleFocused: Bool

    init(progress: @escaping (Double) -> Void, finish: @escaping () -> Void) {
        self.progress = progress
        self.finish = finish
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                Group {
                    if lesson.step == .review {
                        review
                    } else {
                        stage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The words scroll when large text needs more than half of the space.
                ScrollView {
                    HandsOnWords(
                        title: LettersLessonText.title(lesson, missed: missed),
                        detail: LettersLessonText.detail(lesson, missed: missed),
                        focus: $titleFocused
                    )
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        wordsHeight = height
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .frame(height: min(max(wordsHeight, 108), proxy.size.height * 0.5))
                button
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: Int(lesson.poured * 18))
        .sensoryFeedback(.impact(weight: .medium), trigger: dotsPlaced)
        .sensoryFeedback(.warning, trigger: misses)
        .sensoryFeedback(trigger: lesson.step) { _, step in
            switch step {
            case .shape, .named: return .success
            case .pour, .dots, .review: return nil
            }
        }
        .onChange(of: lesson.progress) { _, value in
            progress(value)
        }
        .onChange(of: lesson.step) { _, step in
            missed = false
            if step != .pour { titleFocused = true }
        }
        .onChange(of: isTouching) { _, isDown in
            if !isDown { lastTouch = nil }
        }
    }

    private var button: some View {
        ZStack {
            if let title = LettersLessonText.button(lesson) {
                HandsOnButton(title: title, identifier: "lettersLessonNext", action: goOn)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    private func goOn() {
        guard lesson.step != .review else {
            finish()
            return
        }
        taps = []
        stray = nil
        withAnimation(motion ? .easeOut(duration: 0.3) : nil) {
            lesson.next()
        }
    }

    // MARK: - The letter

    private var stage: some View {
        GeometryReader { proxy in
            let map = LetterMap(size: proxy.size)
            let side = max(2 * LetterDot.reach * map.scale, 22)
            ZStack {
                LetterBowlPicture(poured: lesson.poured, scale: map.scale)
                if lesson.step == .pour, !isTouching {
                    LetterGuide(map: map, poured: lesson.poured)
                }
                if case .dots(let letter) = lesson.step {
                    Circle()
                        .stroke(HandsOnInk.gold.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6, 8]))
                        .frame(width: max(250 * map.scale, 60), height: max(250 * map.scale, 60))
                        .position(map.place(letter.target))
                }
                if let letter = lesson.letter {
                    ForEach(0..<min(lesson.placed, letter.dotCount), id: \.self) { index in
                        LetterDotPicture(
                            from: taps.indices.contains(index) ? taps[index] : nil,
                            to: map.place(letter.dots[index]),
                            side: side
                        )
                    }
                    .id(letter)
                }
                if let stray, motion {
                    LetterStrayDot(at: stray, side: side)
                        .id(misses)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(slide(on: map, middle: middle(of: proxy.frame(in: .global))))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: stageLabel))
            .accessibilityValue(Text(verbatim: stageValue))
            .accessibilityHint(Text(verbatim: stageHint))
            .accessibilityAddTraits(.isImage)
            .accessibilityAction {
                pourByAction(middle: middle(of: proxy.frame(in: .global)))
            }
            .accessibilityActions {
                if case .dots = lesson.step {
                    Button("Put a dot above") { place(below: false, at: nil) }
                    Button("Put a dot below") { place(below: true, at: nil) }
                }
            }
            .accessibilityIdentifier("lettersLessonStage")
        }
    }

    private func middle(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    /// One gesture for the whole stage: a slide pours light, a tap places a dot.
    private func slide(on map: LetterMap, middle: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, state, _ in
                state = true
            }
            .onChanged { value in
                guard lesson.step == .pour else { return }
                let point = map.unit(value.location)
                lesson.pour(from: lastTouch, to: point, reach: 46 / map.scale)
                lastTouch = point
                celebrateIfFull(at: middle)
            }
            .onEnded { value in
                guard case .dots = lesson.step else { return }
                place(below: map.unit(value.location).y > LetterOutline.base, at: value.location)
            }
    }

    private func pourByAction(middle: CGPoint) {
        guard lesson.step == .pour else { return }
        withAnimation(motion ? .easeInOut(duration: 0.5) : nil) {
            lesson.pourAQuarter()
        }
        celebrateIfFull(at: middle)
    }

    /// Called right after pouring, and pouring stops when the shape is full, so this runs once.
    /// No sparks later: near a letter they could be taken for dots.
    private func celebrateIfFull(at middle: CGPoint) {
        guard lesson.step == .shape else { return }
        sparks?.burst(at: middle, colors: [HandsOnInk.gold, .white], count: 26, speed: 210)
    }

    private func place(below: Bool, at point: CGPoint?) {
        guard case .dots = lesson.step else { return }
        if lesson.placeDot(below: below) {
            missed = false
            taps.append(point)
            dotsPlaced += 1
        } else {
            missed = true
            stray = point
            misses += 1
            let words = LettersLessonText.title(lesson, missed: true) + ". " + LettersLessonText.detail(lesson, missed: true)
            UIAccessibility.post(notification: .announcement, argument: words)
        }
    }

    // MARK: - For VoiceOver

    private var stageLabel: String {
        if case .named(let letter) = lesson.step { return letter.name }
        return "The letter shape"
    }

    private var stageValue: String {
        switch lesson.step {
        case .pour: return "\(Int((lesson.poured * 100).rounded())) percent filled with light"
        case .shape: return "Filled with light, no dots"
        case .dots(let letter): return "\(lesson.placed) of \(letter.dotCount) dots placed"
        case .named(let letter): return letter.dotsInWords
        case .review: return ""
        }
    }

    private var stageHint: String {
        switch lesson.step {
        case .pour: return "Double tap to pour light into the next part, from right to left"
        case .dots: return "Use the actions to put a dot above or below"
        case .shape, .named, .review: return ""
        }
    }

    // MARK: - All three

    /// From right to left, the way they are read: ba, ta, tha.
    private var review: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(LessonLetter.allCases.reversed()) { letter in
                LetterFigure(letter: letter)
                    .accessibilitySortPriority(Double(LessonLetter.allCases.count - letter.rawValue))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}
