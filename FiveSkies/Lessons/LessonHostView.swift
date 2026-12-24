import SwiftUI

/// Where a lesson sits inside the lantern screen. The background cuts the opening and the page puts
/// the lesson in it, both from here.
struct LessonFrame: Equatable {
    let isFilmed: Bool

    static let barHeight: CGFloat = 48

    var side: CGFloat { isFilmed ? 10 : 18 }
    /// Between the bar and the opening.
    var gap: CGFloat { isFilmed ? 8 : 14 }

    /// A filmed lesson ends above the home indicator, a hands-on one reaches a little under it.
    func bottom(inset: CGFloat) -> CGFloat { isFilmed ? max(inset, 10) : 22 }

    func hole(in stage: WorldStage) -> WorldHole {
        let top = stage.topInset + Double(Self.barHeight + gap)
        let height = max(stage.height - top - Double(bottom(inset: CGFloat(stage.bottomInset))), 20)
        return WorldHole(
            midX: stage.width / 2, midY: top + height / 2, halfWidth: stage.width / 2 - Double(side), halfHeight: height / 2)
    }
}

/// One lesson, full screen, inside the lantern that closed over the sky: a close button, a line that
/// shows how far it has come, and the lesson in the opening.
@MainActor
struct LessonHostView: View {
    let lesson: LessonKind
    let bottomInset: CGFloat
    @Binding var progress: Double
    /// True when the lesson was finished, false when it was only closed.
    let close: (Bool) -> Void

    private var frame: LessonFrame { LessonFrame(isFilmed: lesson.isFilmed) }

    var body: some View {
        VStack(spacing: frame.gap) {
            bar
            opening
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, frame.side)
        }
        .padding(.bottom, frame.bottom(inset: bottomInset))
        .ignoresSafeArea(.container, edges: .bottom)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close(false) }
        .accessibilityIdentifier("lesson")
    }

    private var bar: some View {
        HStack(spacing: 16) {
            Button {
                close(false)
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(WorldRoundButtonStyle(fill: LessonInk.wood.opacity(0.85), ink: .white))
            .accessibilityLabel("Close the lesson")
            .accessibilityIdentifier("lessonClose")
            LessonProgressLine(progress: progress)
        }
        .padding(.leading, 18)
        .padding(.trailing, 24)
        .frame(height: LessonFrame.barHeight)
    }

    @ViewBuilder
    private var opening: some View {
        switch lesson {
        case .letters:
            LettersLessonView(progress: { progress = $0 }, finish: { close(true) })
        case .ayah:
            FinishAyahLessonView(progress: { progress = $0 }, finish: { close(true) })
        case .wudu, .prayer:
            FilmedLessonDoor(lesson: lesson, progress: { progress = $0 }, finish: { close(true) })
        }
    }
}

private struct LessonProgressLine: View {
    let progress: Double

    @Environment(\.motionEnabled) private var motion

    var body: some View {
        let share = min(max(progress, 0), 1)
        Capsule()
            .fill(LessonInk.wood.opacity(0.85))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(LessonInk.gold)
                        .frame(width: proxy.size.width * CGFloat(share))
                }
            }
            .clipShape(Capsule())
            .frame(height: 10)
            .animation(motion ? .easeOut(duration: 0.6) : nil, value: share)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lesson progress")
            .accessibilityValue(Text(verbatim: "\(Int((share * 100).rounded())) percent"))
            .accessibilityIdentifier("lessonProgress")
    }
}

/// Which words the app has for the filmed lessons.
@MainActor
enum LessonLibrary {
    static func availability(of lesson: LessonKind, in stories: StoriesStore) -> LessonAvailability {
        #if DEBUG
        if let sample = LessonSample.launched {
            return .of(lesson.rawValue, content: sample, showDrafts: true, relayReviewed: nil)
        }
        #endif
        return .of(
            lesson.rawValue, content: stories.document?.lessons,
            showDrafts: stories.showDrafts, relayReviewed: stories.relayReviewed)
    }
}

/// Opens the filmed lesson, or says that its words are not on this phone yet and gets them.
private struct FilmedLessonDoor: View {
    private struct Held {
        let lesson: FilmedLesson
        let content: LessonContent
    }

    let lesson: LessonKind
    let progress: (Double) -> Void
    let finish: () -> Void

    @ObservedObject private var stories: StoriesStore
    /// Kept from the first moment, so words that arrive during a lesson do not change it.
    @State private var held: Held?
    @State private var isChecking = false
    @State private var hasChecked = false

    init(lesson: LessonKind, progress: @escaping (Double) -> Void, finish: @escaping () -> Void) {
        self.lesson = lesson
        self.progress = progress
        self.finish = finish
        let stories = StoriesStore.shared
        _stories = ObservedObject(wrappedValue: stories)
        _held = State(initialValue: Self.held(lesson, in: stories))
    }

    private static func held(_ lesson: LessonKind, in stories: StoriesStore) -> Held? {
        guard case .ready(let filmed, let content) = LessonLibrary.availability(of: lesson, in: stories) else { return nil }
        return Held(lesson: filmed, content: content)
    }

    var body: some View {
        if let held {
            FilmedLessonView(lesson: held.lesson, content: held.content, progress: progress, finish: finish)
        } else {
            notHereYet
                .task { await check() }
                .onChange(of: stories.document?.lessons) { _, _ in
                    held = Self.held(lesson, in: stories)
                }
        }
    }

    private var notHereYet: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    Text(verbatim: lesson.title)
                        .fsDisplayFont(size: 27, relativeTo: .title)
                        .foregroundStyle(LessonInk.cream)
                        .accessibilityAddTraits(.isHeader)
                    Text("This lesson downloads when you are online.")
                        .foregroundStyle(LessonInk.body)
                        .accessibilityIdentifier("lessonMissing")
                    if hasChecked, !isChecking {
                        Text(stories.relayReviewed == false && !stories.showDrafts
                            ? "This lesson is still being checked. Please come back later."
                            : "It is not here yet. Check your connection, or try again later.")
                            .foregroundStyle(LessonInk.quiet)
                    }
                    Button {
                        Task { await check() }
                    } label: {
                        HStack(spacing: 10) {
                            if isChecking {
                                ProgressView().tint(LessonInk.onGold)
                            }
                            Text(verbatim: isChecking ? "Downloading" : "Try again")
                        }
                    }
                    .buttonStyle(WorldButtonStyle(fill: LessonInk.gold, ink: LessonInk.onGold))
                    .disabled(isChecking)
                    .padding(.top, 8)
                    .accessibilityIdentifier("lessonRetry")
                }
                .font(.body)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(28)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func check() async {
        guard !isChecking else { return }
        isChecking = true
        await stories.refresh(force: true)
        isChecking = false
        hasChecked = true
        held = Self.held(lesson, in: stories)
    }
}
