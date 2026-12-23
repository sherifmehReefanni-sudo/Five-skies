import SwiftUI

/// One step of a guide: its drawing (when the content names one), "3 of 9", the heading in
/// the display font, the paragraphs and their reference chips. The card keeps its size and the
/// text scrolls inside it, so the largest text sizes still fit.
struct GuideStepCard: View {
    let section: StorySection
    let index: Int
    let count: Int
    /// The id of the heading or paragraph being read aloud, or nil.
    let spokenID: String?
    let data: QuranData
    let hadithProvider: (any HadithProviding)?
    let onOpen: (QuranReaderTarget) -> Void

    @Environment(\.motionEnabled) private var motionEnabled

    init(
        section: StorySection,
        index: Int,
        count: Int,
        spokenID: String?,
        data: QuranData,
        hadithProvider: (any HadithProviding)?,
        onOpen: @escaping (QuranReaderTarget) -> Void
    ) {
        self.section = section
        self.index = index
        self.count = count
        self.spokenID = spokenID
        self.data = data
        self.hadithProvider = hadithProvider
        self.onOpen = onOpen
    }

    private var headingID: String {
        NarrationText.storyHeadingID(section: index)
    }

    private func paragraphID(_ paragraph: Int) -> String {
        NarrationText.storyParagraphID(section: index, paragraph: paragraph)
    }

    /// True when the part being read aloud belongs to this card.
    private func isOnThisCard(_ id: String) -> Bool {
        if id == headingID { return true }
        return section.paragraphs.indices.contains { paragraphID($0) == id }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let figure = section.guideFigure {
                        GuideFigureView(figure: figure)
                            .frame(height: 148)
                            .frame(maxWidth: .infinity)
                    }

                    Text(verbatim: GuidePresentation.cardText(index: index, count: count))
                        .font(.caption.weight(.bold))
                        .tracking(2.5)
                        .textCase(.uppercase)
                        .foregroundStyle(FSColor.accentSmallText)
                        .accessibilityLabel(Text(verbatim: GuidePresentation.spokenCardText(index: index, count: count)))
                        .accessibilityIdentifier("guideStepCount-\(index)")

                    if let heading = section.heading, !heading.isEmpty {
                        Text(verbatim: heading)
                            .fsDisplayFont(size: 36, relativeTo: .largeTitle)
                            .foregroundStyle(FSColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("guideHeading-\(index)")
                            .narrationHighlight(spokenID == headingID)
                            .id(headingID)
                    }

                    ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { paragraphIndex, paragraph in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: paragraph.text)
                                .font(.title3)
                                .lineSpacing(7)
                                .foregroundStyle(FSColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("guideParagraph-\(index)-\(paragraphIndex)")
                                .narrationHighlight(spokenID == paragraphID(paragraphIndex))
                                .id(paragraphID(paragraphIndex))
                            if !paragraph.refs.isEmpty {
                                StoryRefChips(
                                    refs: paragraph.refs,
                                    data: data,
                                    hadithProvider: hadithProvider,
                                    onOpen: onOpen,
                                    identifierPrefix: "guide-\(index)-\(paragraphIndex)"
                                )
                            }
                        }
                    }
                }
                .padding(FSCardPadding.roomy)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: spokenID) { _, id in
                follow(id, proxy)
            }
        }
        .background(shape.fill(FSColor.panel))
        .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        .clipShape(shape)
        .accessibilityIdentifier("guideStepCard-\(index)")
    }

    /// Keeps the part being read aloud in view inside the card.
    private func follow(_ id: String?, _ proxy: ScrollViewProxy) {
        guard let id, isOnThisCard(id) else { return }
        if motionEnabled {
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(id, anchor: .center)
            }
        } else {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}

/// The last card of a guide: a calm ornament, then "Start again" and "Done".
struct GuideCompletionCard: View {
    /// The guide's own title, from the content.
    let title: String
    let onRestart: () -> Void
    let onDone: () -> Void

    @State private var revealed = false

    init(title: String, onRestart: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.title = title
        self.onRestart = onRestart
        self.onDone = onDone
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.large, style: .continuous)
        return ScrollView {
            VStack(spacing: 20) {
                FSRosette()
                    .stroke(FSColor.accent, lineWidth: 1.5)
                    .frame(width: 96, height: 96)
                    .padding(.top, 28)
                    .accessibilityHidden(true)
                    .fsRise(revealed: revealed)

                Text(verbatim: "You have reached the end")
                    .fsDisplayFont(size: 34, relativeTo: .largeTitle)
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("guideCompleteTitle")

                if !title.isEmpty {
                    Text(verbatim: title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(verbatim: "This guide is now marked as read. You can go through it again any time.")
                    .font(.body)
                    .foregroundStyle(FSColor.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 12) {
                    Button(action: onDone) {
                        Text(verbatim: "Done")
                            .font(.title3.weight(.heavy))
                            .foregroundStyle(FSColor.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .background(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous).fill(FSColor.accent))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("guideDone")

                    Button(action: onRestart) {
                        Label {
                            Text(verbatim: "Start again")
                        } icon: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous).fill(FSColor.ground))
                        .overlay(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous).strokeBorder(FSColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("guideStartAgain")
                }
                .padding(.top, 8)
            }
            .padding(FSCardPadding.roomy)
            .frame(maxWidth: .infinity)
        }
        .background(shape.fill(FSColor.panel))
        .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
        .clipShape(shape)
        .accessibilityIdentifier("guideComplete")
        .onAppear {
            revealed = true
        }
    }
}

/// Progress as a row of small diamonds, one per step, filled up to the step on screen.
/// Long guides get a plain bar. VoiceOver reads it as "Card 3 of 9".
struct GuideProgressOrnaments: View {
    /// The step on screen; equal to `count` on the completion card.
    let index: Int
    let count: Int

    var body: some View {
        Group {
            if GuideOrnaments.usesMarks(count: count) {
                HStack(spacing: 7) {
                    ForEach(0..<count, id: \.self) { step in
                        Rectangle()
                            .fill(step <= index ? FSColor.accent : FSColor.hairline)
                            .frame(width: step == index ? 10 : 7, height: step == index ? 10 : 7)
                            .rotationEffect(.degrees(45))
                            .frame(width: 12, height: 14)
                    }
                }
            } else {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(FSColor.hairline)
                        Capsule()
                            .fill(FSColor.accent)
                            .frame(width: geometry.size.width * CGFloat(GuideOrnaments.fraction(index: index, count: count)))
                    }
                }
                .frame(height: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier("guideProgress")
    }

    private var label: String {
        index >= count ? "All \(count) cards done" : GuidePresentation.spokenCardText(index: index, count: count)
    }
}
