import SwiftUI

/// Two short games after the last step: put the pictures in order, then match the words. A wrong tap
/// says so and nothing more; nothing is scored.
struct LessonGamesView: View {
    let media: LessonMedia
    let width: CGFloat
    let finish: () -> Void

    private let order: LessonOrder?
    private let rounds: [LessonRound]
    /// Titles of the pictures, for VoiceOver.
    private let titles: [Int: String]
    @State private var isOrdering: Bool
    @State private var round = 0

    init(lesson: FilmedLesson, content: LessonContent, media: LessonMedia, width: CGFloat, finish: @escaping () -> Void) {
        self.media = media
        self.width = width
        self.finish = finish
        order = lesson.order
        rounds = content.rounds(of: lesson)
        titles = Dictionary(lesson.steps.map { ($0.still, $0.title) }, uniquingKeysWith: { first, _ in first })
        _isOrdering = State(initialValue: lesson.order != nil)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                Group {
                    if isOrdering, let order {
                        LessonOrderGame(order: order, media: media, titles: titles, cardWidth: (width - 46) / 2) {
                            if rounds.isEmpty { finish() } else { isOrdering = false }
                        }
                    } else if rounds.indices.contains(round) {
                        LessonMatchGame(
                            round: rounds[round], media: media, title: titles[rounds[round].still] ?? "",
                            pictureWidth: min(width * 0.6, 240)
                        ) {
                            if round + 1 < rounds.count { round += 1 } else { finish() }
                        }
                        .id(round)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The question over a game and the line that answers each tap.
private struct LessonGameWords: View {
    let title: String
    let line: String

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: title)
                .fsDisplayFont(size: 25, relativeTo: .title2)
                .foregroundStyle(LessonInk.cream)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: line)
                .font(.body)
                .foregroundStyle(LessonInk.body)
                .frame(minHeight: 48, alignment: .top)
                .accessibilityIdentifier("lessonGameLine")
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: line) { _, line in
            AccessibilityNotification.Announcement(line).post()
        }
    }
}

private struct LessonOrderGame: View {
    let order: LessonOrder
    let media: LessonMedia
    let titles: [Int: String]
    let cardWidth: CGFloat
    let goOn: () -> Void

    @State private var placed = 0
    /// Wrong taps for each picture.
    @State private var misses: [Int: Int] = [:]
    @State private var line = "What comes first?"
    @State private var centers: [Int: CGPoint] = [:]

    @Environment(\.motionEnabled) private var motion
    @Environment(WorldSparks.self) private var sparks

    private var isDone: Bool { placed == order.stills.count }

    var body: some View {
        let cards = order.mixed
        VStack(spacing: 12) {
            LessonGameWords(title: order.ask, line: line)
            VStack(spacing: 10) {
                ForEach(Array(stride(from: 0, to: cards.count, by: 2)), id: \.self) { start in
                    HStack(spacing: 10) {
                        ForEach(start..<min(start + 2, cards.count), id: \.self) { index in
                            card(cards[index].still, place: cards[index].place)
                        }
                    }
                }
            }
            if isDone {
                Button("Next", action: goOn)
                    .buttonStyle(WorldButtonStyle(fill: LessonInk.gold, ink: LessonInk.onGold))
                    .padding(.top, 6)
                    .accessibilityIdentifier("lessonGameNext")
            }
        }
        .sensoryFeedback(.success, trigger: placed)
        .sensoryFeedback(.warning, trigger: misses)
    }

    private func card(_ still: Int, place: Int) -> some View {
        let isPlaced = place < placed
        return Button {
            tap(place)
        } label: {
            LessonPicture(name: media.still(still))
                .frame(width: cardWidth, height: cardWidth)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(LessonInk.gold, lineWidth: isPlaced ? 3 : 0)
                }
                .overlay(alignment: .topTrailing) {
                    Text(verbatim: String(place + 1))
                        .font(.headline)
                        .foregroundStyle(LessonInk.onGold)
                        .frame(width: 38, height: 38)
                        .background(LessonInk.gold, in: Circle())
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .scaleEffect(isPlaced ? 1 : 0.01)
                        .opacity(isPlaced ? 1 : 0)
                        .padding(10)
                }
                .modifier(LessonShake(turns: motion ? CGFloat(misses[place] ?? 0) : 0))
        }
        .buttonStyle(PressScaleButtonStyle())
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center in
            centers[place] = center
        }
        .accessibilityLabel(Text(verbatim: titles[still] ?? "Picture"))
        .accessibilityValue(Text(verbatim: isPlaced ? "Number \(place + 1)" : ""))
        .accessibilityIdentifier("lessonOrder-\(place)")
    }

    private func tap(_ place: Int) {
        guard place >= placed else { return }
        guard place == placed else {
            line = "Not yet. Something comes before this."
            withAnimation(motion ? .linear(duration: 0.32) : nil) { misses[place, default: 0] += 1 }
            return
        }
        withAnimation(motion ? .spring(response: 0.4, dampingFraction: 0.6) : nil) { placed += 1 }
        line = isDone ? "That is the order." : "Yes. What comes next?"
        if let center = centers[place] {
            sparks.burst(at: center, colors: LessonInk.sparks, count: 20, speed: 220, radius: 6)
        }
    }
}

private struct LessonMatchGame: View {
    let round: LessonRound
    let media: LessonMedia
    let title: String
    let pictureWidth: CGFloat
    let goOn: () -> Void

    @State private var isFound = false
    /// Wrong taps for each answer.
    @State private var misses: [String: Int] = [:]
    @State private var line = "Tap the words that belong to this position."
    @State private var center = CGPoint.zero
    @ScaledMetric(relativeTo: .title2) private var arabicSize: CGFloat = 26

    @Environment(\.motionEnabled) private var motion
    @Environment(WorldSparks.self) private var sparks

    var body: some View {
        VStack(spacing: 12) {
            LessonGameWords(title: "What do you say here?", line: line)
            LessonPicture(name: media.still(round.still))
                .frame(width: pictureWidth, height: pictureWidth)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .global)
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { now in
                    center = now
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityAddTraits(.isImage)
            VStack(spacing: 9) {
                ForEach(round.choices) { choice in
                    row(choice)
                }
            }
            if isFound {
                Button("Next", action: goOn)
                    .buttonStyle(WorldButtonStyle(fill: LessonInk.gold, ink: LessonInk.onGold))
                    .padding(.top, 6)
                    .accessibilityIdentifier("lessonGameNext")
            }
        }
        .sensoryFeedback(.success, trigger: isFound)
        .sensoryFeedback(.warning, trigger: misses)
    }

    private func row(_ choice: LessonWord) -> some View {
        let isRight = isFound && choice.id == round.right.id
        return Button {
            tap(choice)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                LessonArabic(text: choice.arabic, size: arabicSize)
                LessonTransliteration(text: choice.transliteration)
            }
        }
        .buttonStyle(LessonCardStyle(isSaid: isRight))
        .modifier(LessonShake(turns: motion ? CGFloat(misses[choice.id] ?? 0) : 0))
        .accessibilityLabel(ArabicSpeech.text([.arabic(choice.arabic), .plain(choice.transliteration)]))
        .accessibilityIdentifier("lessonChoice-\(choice.id)")
    }

    private func tap(_ choice: LessonWord) {
        guard !isFound else { return }
        guard choice.id == round.right.id else {
            line = "Those words belong to another position."
            withAnimation(motion ? .linear(duration: 0.32) : nil) { misses[choice.id, default: 0] += 1 }
            return
        }
        withAnimation(motion ? .easeOut(duration: 0.3) : nil) { isFound = true }
        line = choice.translation
        sparks.burst(at: center, colors: LessonInk.sparks, count: 20, speed: 220, radius: 6)
    }
}

/// A short shake of the head, once for each whole turn.
private struct LessonShake: GeometryEffect {
    var turns: CGFloat

    var animatableData: CGFloat {
        get { turns }
        set { turns = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(turns * 4 * .pi), y: 0))
    }
}

/// The end of a filmed lesson: its lamp, lit, to hang on the path.
struct LessonEndView: View {
    let title: String
    let line: String
    let finish: () -> Void

    @State private var isLit = false
    @State private var center = CGPoint.zero
    @Environment(\.motionEnabled) private var motion
    @Environment(WorldSparks.self) private var sparks

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    WorldLantern(isLit: true)
                        .frame(width: min(150, proxy.size.width * 0.42))
                        .scaleEffect(isLit || !motion ? 1 : 0.2, anchor: .top)
                        .opacity(isLit || !motion ? 1 : 0)
                        .padding(.vertical, 36)
                        .onGeometryChange(for: CGPoint.self) { proxy in
                            let frame = proxy.frame(in: .global)
                            return CGPoint(x: frame.midX, y: frame.midY)
                        } action: { now in
                            center = now
                        }
                    Text(verbatim: title)
                        .fsDisplayFont(size: 25, relativeTo: .title2)
                        .foregroundStyle(LessonInk.cream)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("lessonEndTitle")
                    Text(verbatim: line)
                        .font(.body)
                        .foregroundStyle(LessonInk.body)
                    Button("Hang it on the path", action: finish)
                        .buttonStyle(WorldButtonStyle(fill: LessonInk.gold, ink: LessonInk.onGold))
                        .padding(.top, 8)
                        .accessibilityIdentifier("lessonFinish")
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sensoryFeedback(.success, trigger: isLit)
        .task {
            withAnimation(motion ? .spring(response: 0.6, dampingFraction: 0.6) : nil) { isLit = true }
            guard motion else { return }
            try? await Task.sleep(for: .seconds(0.16))
            guard !Task.isCancelled else { return }
            sparks.burst(at: center, colors: LessonInk.sparks + [LessonInk.water], count: 46, speed: 300, radius: 7, gravity: 120, life: 1.5)
        }
    }
}
