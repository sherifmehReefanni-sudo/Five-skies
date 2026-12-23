import SwiftUI

/// Stories and lessons: the collections the relay sends, grouped in the app's fixed order.
/// A row opens the reader. Pushed inside the Learn tab's NavigationStack.
/// All titles, intros and text come from the fetched document; the app types none of it.
struct StoriesHomeView: View {
    static let title = "Stories and lessons"

    let data: QuranData
    let hadithProvider: (any HadithProviding)?
    let onOpen: (QuranReaderTarget) -> Void

    @ObservedObject private var store = StoriesStore.shared

    init(data: QuranData, hadithProvider: (any HadithProviding)?, onOpen: @escaping (QuranReaderTarget) -> Void) {
        self.data = data
        self.hadithProvider = hadithProvider
        self.onOpen = onOpen
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MoreScreenTitle(text: Self.title, identifier: "storiesTitle")

                if let document = store.document {
                    if StoriesGate.showsDraftBanner(reviewed: document.reviewed) {
                        StoriesDraftBanner(identifier: "storiesDraftBanner")
                    }
                    let collections = document.shownCollections
                    if collections.isEmpty {
                        message(StoriesStore.noContentMessage)
                    }
                    ForEach(collections) { collection in
                        collectionGroup(collection)
                    }
                } else {
                    switch store.phase {
                    case .failed(let text):
                        HadithErrorCard(message: text, identifier: "storiesError") {
                            Task { await store.refresh(force: true) }
                        }
                    case .loading, .idle:
                        HadithLoadingCard(identifier: "storiesLoading")
                    }
                }

                if store.showDrafts {
                    NavigationLink {
                        StoriesDraftSettingsView(showsDone: false)
                            .miniPlayer()
                    } label: {
                        Label("Draft settings", systemImage: "gearshape")
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("storiesDraftSettingsLink")
                }
            }
            .foregroundStyle(FSColor.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("stories")
        .refreshable {
            await store.refresh(force: true)
        }
        .task {
            await store.refreshIfDue()
        }
    }

    /// Starts the collection's queue at the first story not marked as read, or at the top when all
    /// are read. A story the voice reads to its end is marked as read. The text is already on the device.
    @MainActor
    private func playAll(_ collection: StoryCollection) {
        let collectionID = collection.id
        let isRead = collection.items.map { store.progress(collection: collectionID, story: $0.id, sectionCount: $0.sections.count).isRead }
        let items = NarrationQueueBuilder.storyItems(collection) { storyID in
            StoriesStore.shared.setRead(true, collection: collectionID, story: storyID)
        }
        NarrationQueue.shared.start(
            id: NarrationQueueBuilder.storiesQueueID(collection: collectionID),
            items: items,
            startAt: NarrationQueueBuilder.firstUnread(isRead)
        )
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.body.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .moreGlass(.dark, cornerRadius: FSRadius.medium)
            .accessibilityIdentifier("storiesEmpty")
    }

    @ViewBuilder
    private func collectionGroup(_ collection: StoryCollection) -> some View {
        let kind = collection.kind
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: kind?.symbol ?? "book")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(FSColor.accentSmallText)
                    .accessibilityHidden(true)
                Text(verbatim: kind?.groupTitle ?? collection.title)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(verbatim: "\(store.readCount(in: collection)) of \(collection.items.count) read")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
            }
            if !collection.title.isEmpty, collection.title != kind?.groupTitle {
                Text(verbatim: collection.title)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let intro = collection.intro, !intro.isEmpty {
                Text(verbatim: intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !collection.items.isEmpty {
                // Hands-free: reads each story in order, from the first one not marked as read.
                NarrationQueueButton(
                    title: "Play all",
                    queueID: NarrationQueueBuilder.storiesQueueID(collection: collection.id),
                    identifier: "storiesPlayAll-\(collection.id)"
                ) {
                    playAll(collection)
                }
            }
            // Only the rows near the screen are built.
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(collection.items) { story in
                    NavigationLink {
                        StoryReaderView(
                            collectionID: collection.id,
                            story: story,
                            data: data,
                            hadithProvider: hadithProvider,
                            onOpen: onOpen
                        )
                        .miniPlayer()
                    } label: {
                        StoryRow(
                            story: story,
                            progress: store.progress(
                                collection: collection.id,
                                story: story.id,
                                sectionCount: story.sections.count
                            )
                        )
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("storyRow-\(collection.id)-\(story.id)")
                }
            }
        }
        .padding(.top, 6)
        .accessibilityIdentifier("storiesGroup-\(collection.id)")
    }
}

private struct StoryRow: View {
    let story: Story
    let progress: StoryProgress

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: story.title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle = story.subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: statusText)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
            }
            Spacer(minLength: 8)
            Image(systemName: progress.isRead ? "checkmark.circle.fill" : "chevron.right")
                .font(progress.isRead ? .body.weight(.bold) : .footnote.weight(.bold))
                .foregroundStyle(progress.isRead ? FSColor.accentSmallText : FSColor.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .moreGlass(.dark, cornerRadius: FSRadius.medium)
        .contentShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
    }

    private var statusText: String {
        StoryRowText.status(
            minutesText: story.minutesText,
            progress: progress,
            sectionCount: story.sections.count
        )
    }
}

/// The small status line on a story row.
enum StoryRowText {
    static func status(minutesText: String?, progress: StoryProgress, sectionCount: Int) -> String {
        var parts: [String] = []
        if let minutesText { parts.append(minutesText) }
        if progress.isRead {
            parts.append("Read")
        } else if progress.furthestSection != nil {
            let percent = Int((progress.fraction(sectionCount: sectionCount) * 100).rounded())
            parts.append("\(percent)% read")
        }
        return parts.isEmpty ? "Not started" : parts.joined(separator: " \u{00B7} ")
    }
}
