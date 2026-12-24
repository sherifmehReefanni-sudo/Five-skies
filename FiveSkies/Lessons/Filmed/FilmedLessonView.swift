import SwiftUI

/// A lesson with a filmed person: one step at a time, the film on top, what to do and what to say
/// under it, and two short games at the end. All words come from `LessonContent`.
@MainActor
struct FilmedLessonView: View {
    private enum Page: Equatable {
        case steps, games, end
    }

    private let lesson: FilmedLesson
    private let content: LessonContent
    private let progress: (Double) -> Void
    private let finish: () -> Void

    @AppStorage(LessonPerson.storageKey) private var person: LessonPerson = .male
    @StateObject private var film = LessonFilmPlayer()
    @State private var run: LessonRun
    @State private var step = 0
    @State private var page = Page.steps
    @State private var isNear = false
    @State private var showsSteps = false
    @State private var lastPour = Date.distantPast
    @State private var pours = 0

    @Environment(\.motionEnabled) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(WorldSparks.self) private var sparks

    /// `lesson` has at least one step (`LessonContent.lesson`).
    init(lesson: FilmedLesson, content: LessonContent, progress: @escaping (Double) -> Void, finish: @escaping () -> Void) {
        self.lesson = lesson
        self.content = content
        self.progress = progress
        self.finish = finish
        _run = State(initialValue: LessonRun(lesson: lesson, content: content))
    }

    private var media: LessonMedia { LessonMedia(lesson: lesson.id, person: person) }
    private var now: LessonStep { lesson.steps[step] }
    private var isLast: Bool { step == lesson.steps.count - 1 }

    /// The next step's words come up from below.
    private var rise: AnyTransition {
        motion ? .asymmetric(insertion: .opacity.combined(with: .offset(y: 18)), removal: .identity) : .identity
    }

    var body: some View {
        GeometryReader { proxy in
            switch page {
            case .steps:
                VStack(spacing: 0) {
                    filmArea
                        .frame(height: proxy.size.height * (typeSize.isAccessibilitySize ? 0.32 : 0.46))
                    LessonStepPane(
                        step: now,
                        content: content,
                        person: person,
                        said: run.said[step],
                        say: say
                    )
                    .id(step)
                    .transition(rise)
                    bar
                }
            case .games:
                LessonGamesView(lesson: lesson, content: content, media: media, width: proxy.size.width) {
                    page = .end
                }
            case .end:
                LessonEndView(title: lesson.endTitle, line: lesson.endLine, finish: finish)
            }
        }
        .background(LessonInk.wood)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(weight: .light), trigger: run)
        .sensoryFeedback(.selection, trigger: step)
        .sheet(isPresented: $showsSteps) {
            LessonStepsSheet(lesson: lesson, media: media, run: run, current: step) { index in
                showsSteps = false
                show(index)
            }
        }
        .onAppear { progress(run.fraction(at: step)) }
        .onChange(of: page) { _, page in
            film.stop()
            if page == .end { progress(1) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { film.resume() } else { film.pause() }
        }
        .onDisappear { film.stop() }
        .task(id: "\(step)-\(person.rawValue)") { await prepareNext() }
    }

    // MARK: - Moving through the steps

    private func show(_ index: Int) {
        guard lesson.steps.indices.contains(index) else { return }
        isNear = false
        withAnimation(motion ? .easeOut(duration: 0.38) : nil) {
            step = index
        }
        // In the same update, so the new still is never seen before its movement.
        startFilm(for: index)
        progress(run.fraction(at: index))
    }

    private func goOn() {
        if !isLast {
            show(step + 1)
        } else if lesson.order != nil || !content.rounds(of: lesson).isEmpty {
            page = .games
        } else {
            page = .end
        }
    }

    private func startFilm(for index: Int) {
        if motion, let clip = lesson.steps[index].clip {
            film.play(media.clip(clip))
        } else {
            film.rest()
        }
    }

    private func follow(_ next: LessonPerson) {
        guard next != person else { return }
        person = next
        if motion, let clip = now.clip {
            film.play(LessonMedia(lesson: lesson.id, person: next).clip(clip))
        }
    }

    private func prepareNext() async {
        await LessonPictures.prepare(media.closeUp(now.still))
        guard !isLast else { return }
        let next = lesson.steps[step + 1]
        await LessonPictures.prepare(media.still(next.still))
        if motion, let clip = next.clip {
            await film.prepare(media.clip(clip))
        }
    }

    // MARK: - What a tap does

    private func say(_ line: Int) {
        if run.say(line: line, step: step) {
            progress(run.fraction(at: step))
        }
    }

    /// A tap on the film pours water where there is something to wash, and plays the movement again.
    private func touchFilm(at place: CGPoint?) {
        isNear = false
        guard now.washCount > 0 else {
            startFilm(for: step)
            return
        }
        // One pour at a time, however fast the taps come.
        guard Date.now.timeIntervalSince(lastPour) > 0.42 else { return }
        lastPour = .now
        if let place {
            sparks.burst(at: place, colors: LessonInk.drops, count: 14, speed: 130, radius: 5, gravity: 620, life: 0.9, kind: .drop)
        }
        startFilm(for: step)
        if run.wash(step: step) {
            pours += 1
            progress(run.fraction(at: step))
        }
    }

    // MARK: - The film

    private var filmArea: some View {
        LessonFilmView(
            media: media,
            still: now.still,
            previous: step > 0 ? lesson.steps[step - 1].still : nil,
            isNear: isNear,
            film: film
        )
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [LessonInk.wood.opacity(0), LessonInk.wood], startPoint: .top, endPoint: .bottom)
                .frame(height: 64)
        }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .global) { place in
            touchFilm(at: place)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(person.spoken). \(now.title)"))
        .accessibilityValue(Text(verbatim: washLine))
        .accessibilityAddTraits(now.washCount > 0 ? [.isImage, .isButton] : .isImage)
        .accessibilityAction { touchFilm(at: nil) }
        .accessibilityIdentifier("lessonFilm")
        .overlay(alignment: .topLeading) { who.padding(10) }
        .overlay(alignment: .bottom) { tools.padding(12) }
    }

    private var washLine: String {
        now.washCount > 0 ? "\(run.washed[step]) of \(now.washCount) times" : ""
    }

    private var who: some View {
        HStack(spacing: 0) {
            ForEach(LessonPerson.allCases) { choice in
                Button {
                    follow(choice)
                } label: {
                    Text(verbatim: choice.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(choice == person ? LessonInk.onGold : .white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(choice == person ? LessonInk.cream : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == person ? .isSelected : [])
                .accessibilityIdentifier("lessonPerson-\(choice.rawValue)")
            }
        }
        .padding(3)
        .background(LessonInk.overFilm, in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.selection, trigger: person)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Who to follow")
    }

    private var tools: some View {
        ViewThatFits(in: .horizontal) {
            toolRow(showsWords: true)
            toolRow(showsWords: false)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func toolRow(showsWords: Bool) -> some View {
        HStack(spacing: 8) {
            if now.washCount > 0 {
                tally
            }
            Spacer(minLength: 0)
            if now.clip != nil, now.washCount == 0, motion {
                Button {
                    isNear = false
                    startFilm(for: step)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .modifier(LessonFilmTool())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Play the movement again")
                .accessibilityIdentifier("lessonReplay")
            }
            Button {
                film.rest()
                isNear.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isNear ? "minus.magnifyingglass" : "plus.magnifyingglass")
                    if showsWords {
                        Text(verbatim: isNear ? "Whole view" : "Look closer")
                            .lineLimit(1)
                    }
                }
                .modifier(LessonFilmTool())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: isNear ? "Whole view" : "Look closer"))
            .accessibilityIdentifier("lessonLookCloser")
        }
    }

    /// The drops fill as each time is washed. VoiceOver hears it from the film.
    private var tally: some View {
        let isDone = run.washed[step] >= now.washCount
        return HStack(spacing: 7) {
            Text(verbatim: isDone ? "Done" : now.tapLabel ?? "Tap")
                .lineLimit(1)
                .padding(.trailing, 2)
            ForEach(0..<now.washCount, id: \.self) { index in
                let isOn = index < run.washed[step]
                Image(systemName: "drop.fill")
                    .foregroundStyle(isOn ? LessonInk.water : LessonInk.cream.opacity(0.4))
                    .scaleEffect(isOn ? 1.2 : 1)
            }
        }
        .animation(motion ? .spring(response: 0.35, dampingFraction: 0.5) : nil, value: pours)
        .modifier(LessonFilmTool())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - The bar

    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                backButton
                allButton.frame(maxWidth: .infinity)
                nextButton.fixedSize()
            }
            VStack(spacing: 4) {
                allButton
                HStack(spacing: 10) {
                    backButton
                    nextButton.frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background(LessonInk.wood)
    }

    private var backButton: some View {
        Button {
            show(step - 1)
        } label: {
            Image(systemName: "chevron.left")
        }
        .buttonStyle(WorldRoundButtonStyle(fill: LessonInk.faintButton, ink: .white))
        .disabled(step == 0)
        .opacity(step == 0 ? 0.35 : 1)
        .accessibilityLabel("Previous step")
        .accessibilityIdentifier("lessonBack")
    }

    private var allButton: some View {
        Button {
            showsSteps = true
        } label: {
            Text(verbatim: "Step \(step + 1) of \(lesson.steps.count)")
                .font(.subheadline.weight(.semibold))
                .underline(color: LessonInk.gold.opacity(0.4))
                .foregroundStyle(LessonInk.body)
                .monospacedDigit()
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows all steps")
        .accessibilityIdentifier("lessonAllSteps")
    }

    private var nextButton: some View {
        let isReady = run.isReady(step)
        return Button(isLast ? "Try it yourself" : "Next") {
            goOn()
        }
        .buttonStyle(WorldButtonStyle(
            fill: isReady ? LessonInk.gold : LessonInk.button,
            ink: isReady ? LessonInk.onGold : LessonInk.cream
        ))
        .animation(motion ? .easeOut(duration: 0.35) : nil, value: isReady)
        .accessibilityIdentifier("lessonNext")
    }
}

/// The dark pill of a control that stands on the film.
private struct LessonFilmTool: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(minWidth: 44, minHeight: 44)
            .background(LessonInk.overFilm, in: Capsule())
            .contentShape(Capsule())
    }
}

/// Every step as a list, to jump to one.
private struct LessonStepsSheet: View {
    let lesson: FilmedLesson
    let media: LessonMedia
    let run: LessonRun
    let current: Int
    let open: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    Text("All steps")
                        .fsDisplayFont(size: 25, relativeTo: .title2)
                        .foregroundStyle(LessonInk.cream)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 12)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(lesson.steps.indices, id: \.self) { index in
                        row(index)
                            .id(index)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 18)
            }
            .accessibilityIdentifier("lessonSteps")
            .onAppear { proxy.scrollTo(current, anchor: .center) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(LessonInk.wood)
        .environment(\.colorScheme, .dark)
    }

    private func row(_ index: Int) -> some View {
        let step = lesson.steps[index]
        return Button {
            open(index)
        } label: {
            HStack(spacing: 14) {
                LessonPicture(name: media.still(step.still))
                    .frame(width: 58, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: step.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(LessonInk.cream)
                    Text(verbatim: step.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(LessonInk.quiet)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if run.isComplete(index) {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(LessonInk.gold)
                        .accessibilityLabel("Done")
                }
            }
            .padding(6)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(index == current ? LessonInk.card : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityAddTraits(index == current ? .isSelected : [])
        .accessibilityIdentifier("lessonStep-\(index)")
    }
}
