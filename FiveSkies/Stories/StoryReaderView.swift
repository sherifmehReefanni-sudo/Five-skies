import SwiftUI

/// One story, set for long reading: title, then each section with its heading, its paragraphs, and
/// under each paragraph the references it rests on. The reader remembers the furthest section
/// reached and offers "Mark as read" at the end.
///
/// Items of the "howto" collection open as a step by step guide instead (`GuideStepsView`),
/// with a button in the bar to switch between the steps and this long reading view.
struct StoryReaderView: View {
    let collectionID: String
    let story: Story
    let data: QuranData
    let hadithProvider: (any HadithProviding)?
    let onOpen: (QuranReaderTarget) -> Void

    @ObservedObject private var store = StoriesStore.shared
    /// Reads the story aloud in English with the iPhone voice (FiveSkies/Narration).
    @ObservedObject private var narration = NarrationPlayer.shared
    @Environment(\.motionEnabled) private var motionEnabled
    @State private var didResume = false
    /// Guides only: true when the reader prefers the long reading view over the steps.
    @AppStorage(GuidePresentation.longFormKey) private var guideLongForm = false

    init(
        collectionID: String,
        story: Story,
        data: QuranData,
        hadithProvider: (any HadithProviding)?,
        onOpen: @escaping (QuranReaderTarget) -> Void
    ) {
        self.collectionID = collectionID
        self.story = story
        self.data = data
        self.hadithProvider = hadithProvider
        self.onOpen = onOpen
    }

    private var progress: StoryProgress {
        store.progress(collection: collectionID, story: story.id, sectionCount: story.sections.count)
    }

    private var reviewed: Bool {
        store.document?.reviewed ?? false
    }

    private var narrationSource: String {
        NarrationText.storySourceID(collection: collectionID, story: story.id)
    }

    /// The id of the title, heading or paragraph being read aloud, or nil.
    private var spokenID: String? {
        narration.currentSegmentID(for: narrationSource)
    }

    /// True for how-to items, which can be shown a step at a time.
    private var isGuide: Bool {
        GuidePresentation.isGuide(collectionID: collectionID, story: story)
    }

    var body: some View {
        Group {
            if isGuide && !guideLongForm {
                GuideStepsView(
                    collectionID: collectionID,
                    story: story,
                    data: data,
                    hadithProvider: hadithProvider,
                    onOpen: onOpen
                )
                // Fresh content with more or fewer cards starts the steps over with the new count.
                .id(story.sections.count)
                // Outside the id, so the screen stays on while the steps are swapped.
                .modifier(GuideKeepAwake())
            } else {
                longForm
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isGuide {
                    Button {
                        guideLongForm.toggle()
                    } label: {
                        Text(verbatim: guideLongForm ? "Step view" : "Reading view")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                    }
                    .accessibilityHint(Text(verbatim: guideLongForm ? "Shows one step at a time" : "Shows the whole guide as one page"))
                    .accessibilityIdentifier("guideModeToggle")
                }
            }
        }
    }

    /// The long reading view: every section on one page.
    private var longForm: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    header

                    ForEach(Array(story.sections.enumerated()), id: \.offset) { index, section in
                        sectionView(section, index: index)
                            .id(Self.sectionID(index))
                            .onAppear {
                                store.noteReached(
                                    section: index,
                                    sectionCount: story.sections.count,
                                    collection: collectionID,
                                    story: story.id
                                )
                            }
                    }

                    footer
                }
                .foregroundStyle(FSColor.text)
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 36)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                resume(proxy)
            }
            .onChange(of: spokenID) { _, id in
                follow(id, proxy)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if narration.isActive(for: narrationSource) {
                NarrationControlBar(source: narrationSource)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                    .background(FSColor.ground)
            }
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("storyReader")
    }

    /// Keeps the part being read aloud in view.
    private func follow(_ id: String?, _ proxy: ScrollViewProxy) {
        guard let id else { return }
        if motionEnabled {
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(id, anchor: .center)
            }
        } else {
            proxy.scrollTo(id, anchor: .center)
        }
    }

    static func sectionID(_ index: Int) -> String {
        "storySection-\(index)"
    }

    /// Where to reopen a story: the furthest section reached, unless it is the first one,
    /// past the end, or the story is already marked as read.
    static func resumeSection(progress: StoryProgress, sectionCount: Int) -> Int? {
        guard !progress.isRead, let furthest = progress.furthestSection,
              furthest > 0, furthest < sectionCount
        else { return nil }
        return furthest
    }

    private func resume(_ proxy: ScrollViewProxy) {
        guard !didResume else { return }
        didResume = true
        guard let index = Self.resumeSection(progress: progress, sectionCount: story.sections.count) else { return }
        // No animation: the page simply opens where it was left.
        DispatchQueue.main.async {
            proxy.scrollTo(Self.sectionID(index), anchor: .top)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if StoriesGate.showsDraftBanner(reviewed: reviewed) {
                StoriesDraftBanner(identifier: "storyDraftBanner")
            }
            Text(verbatim: story.title)
                .font(.system(.largeTitle, design: .serif).weight(.bold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("storyTitle")
                .narrationHighlight(spokenID == NarrationText.storyTitleID)
                .id(NarrationText.storyTitleID)
            if let subtitle = story.subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let minutes = story.minutesText {
                Text(verbatim: minutes)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
            }
            // The control bar is pinned at the bottom of the screen while the story is read.
            NarrationListenControl(
                title: "Listen",
                source: narrationSource,
                segments: NarrationText.storySegments(story),
                inlineControls: false
            )
        }
    }

    private func sectionView(_ section: StorySection, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if let heading = section.heading, !heading.isEmpty {
                Text(verbatim: heading)
                    .font(.system(.title2, design: .serif).weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("storyHeading-\(index)")
                    .narrationHighlight(spokenID == NarrationText.storyHeadingID(section: index))
                    .id(NarrationText.storyHeadingID(section: index))
            }
            ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { paragraphIndex, paragraph in
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: paragraph.text)
                        .font(.body)
                        .lineSpacing(7)
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("storyParagraph-\(index)-\(paragraphIndex)")
                        .narrationHighlight(spokenID == NarrationText.storyParagraphID(section: index, paragraph: paragraphIndex))
                        .id(NarrationText.storyParagraphID(section: index, paragraph: paragraphIndex))
                    if !paragraph.refs.isEmpty {
                        StoryRefChips(
                            refs: paragraph.refs,
                            data: data,
                            hadithProvider: hadithProvider,
                            onOpen: onOpen,
                            identifierPrefix: "story-\(index)-\(paragraphIndex)"
                        )
                    }
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                store.setRead(!progress.isRead, collection: collectionID, story: story.id)
            } label: {
                Label(
                    progress.isRead ? "Marked as read" : "Mark as read",
                    systemImage: progress.isRead ? "checkmark.circle.fill" : "circle"
                )
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .frame(maxWidth: .infinity, minHeight: 48)
                .moreGlass(.light, cornerRadius: FSRadius.medium)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("storyMarkRead")
            .sensoryFeedback(.selection, trigger: progress.isRead)

            if StoriesGate.showsDraftBanner(reviewed: reviewed) {
                Text(StoriesGate.draftBanner)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 8)
    }
}
