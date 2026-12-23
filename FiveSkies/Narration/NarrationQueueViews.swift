import SwiftUI

/// The "Play all" button for one list (a story collection, a hadith book, a chapter).
/// While that list is playing the button hides: the mini player at the bottom of every tab
/// (`MiniPlayer`) has the controls. Shows a short line when the list stopped early.
struct NarrationQueueButton: View {
    let title: String
    let queueID: String
    var identifier = "narrationPlayAll"
    let action: () -> Void

    @ObservedObject private var queue = NarrationQueue.shared
    /// The one-time offer to download the Five Skies voice. The list starts when it closes.
    @State private var showsVoiceOffer = false

    init(title: String, queueID: String, identifier: String = "narrationPlayAll", action: @escaping () -> Void) {
        self.title = title
        self.queueID = queueID
        self.identifier = identifier
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !queue.isActive(for: queueID) {
                Button {
                    if NarrationVoiceOffer.take(
                        isOffered: StudioVoiceSupport.isOffered,
                        state: StudioVoiceStore.shared.state
                    ) {
                        showsVoiceOffer = true
                    } else {
                        action()
                    }
                } label: {
                    Label(title, systemImage: "play.circle.fill")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.accentSmallText)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(FSColor.panel))
                        .overlay(Capsule().stroke(FSColor.hairline, lineWidth: 1))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityHint(Text(verbatim: "Reads each one aloud in English, one after another"))
                .accessibilityIdentifier(identifier)

                if let notice = queue.noticeText(for: queueID) {
                    Text(verbatim: notice)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("narrationQueueNotice")
                }
            }
        }
        .sheet(isPresented: $showsVoiceOffer, onDismiss: {
            // Download, Not now or a swipe: the list starts either way.
            action()
        }) {
            NarrationVoiceOfferSheet()
        }
    }
}

/// The full controls for the narrator, opened from the mini player: what is being read, previous and
/// next, play or pause, speed, voice, "stop after this one", stop, and the "Up next" list.
struct NarrationPlayerSheet: View {
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var player = NarrationPlayer.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showsVoice = false

    init() {}

    private var isLoading: Bool { queue.phase == .loading }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Closes the player")
                    .accessibilityIdentifier("narrationSheetDone")
                }

                nowReading
                transport
                extras
                NarrationFallbackLine()
                if queue.isRunning {
                    upNext
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .foregroundStyle(FSColor.text)
        .background(FSColor.ground.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showsVoice) {
            NarrationVoiceSheet()
        }
        .accessibilityIdentifier("narrationSheet")
    }

    private var nowReading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: NarrationNowReading.title(queue: queue, player: player))
                .font(.title2.weight(.heavy))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("narrationQueueTitle")
            HStack(spacing: 8) {
                Text(verbatim: queue.isRunning ? queue.positionText : player.progressText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityIdentifier("narrationQueuePosition")
                if isLoading {
                    ProgressView()
                        .tint(FSColor.secondary)
                        .accessibilityLabel("Loading")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var transport: some View {
        HStack(spacing: 28) {
            Spacer(minLength: 0)
            if queue.isRunning {
                MiniPlayerIconButton(symbol: "backward.end.fill", label: "Previous one", identifier: "narrationPrevItem") {
                    queue.previous()
                }
            }
            NarrationPlayPauseButton(size: 64, identifier: "narrationSheetPause")
            if queue.isRunning {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Next one", identifier: "narrationSheetNext") {
                    queue.next()
                }
                .disabled(!queue.hasNext)
                .opacity(queue.hasNext ? 1 : 0.4)
            } else {
                MiniPlayerIconButton(symbol: "forward.end.fill", label: "Skip to the next part", identifier: "narrationSheetNext") {
                    player.skip()
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var extras: some View {
        VStack(spacing: 0) {
            Button {
                player.cycleSpeed()
            } label: {
                row(symbol: "speedometer", title: "Speed", value: player.speed.label)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Speed \(player.speed.label)"))
            .accessibilityHint("Changes the speed")
            .accessibilityIdentifier("narrationQueueSpeed")
            divider
            Button {
                showsVoice = true
            } label: {
                row(symbol: "person.wave.2.fill", title: "Voice", value: nil)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("narrationSheetVoice")
            if queue.isRunning {
                divider
                Toggle(isOn: Binding(
                    get: { queue.stopsAfterCurrent },
                    set: { queue.setStopsAfterCurrent($0) }
                )) {
                    rowTitle(symbol: "moon.zzz", title: "Stop after this one")
                }
                .tint(FSColor.accent)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .accessibilityIdentifier("narrationStopAfterItem")
            }
            divider
            Button {
                queue.stop()
                player.stop()
                dismiss()
            } label: {
                row(symbol: "stop.fill", title: "Stop", value: nil)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("narrationSheetStop")
        }
        .background(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous).fill(FSColor.panel))
        .overlay(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
    }

    private var divider: some View {
        Divider()
            .overlay(FSColor.hairline)
            .padding(.leading, 50)
    }

    private func rowTitle(symbol: String, title: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.text)
        }
    }

    private func row(symbol: String, title: String, value: String?) -> some View {
        HStack(spacing: 8) {
            rowTitle(symbol: symbol, title: title)
            Spacer(minLength: 8)
            if let value {
                Text(verbatim: value)
                    .font(.subheadline.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(FSColor.accentSmallText)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var upNext: some View {
        Text("Up next")
            .font(.headline.weight(.heavy))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("narrationUpNextHeader")
        let coming = queue.upcoming
        ForEach(coming, id: \.place) { entry in
            Button {
                queue.play(at: entry.place)
            } label: {
                Text(verbatim: entry.item.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FSColor.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Goes to this one")
            .accessibilityIdentifier("narrationUpNext-\(entry.place)")
        }
        if coming.isEmpty || queue.hasMore {
            Text(verbatim: NarrationQueueCopy.afterTheList(
                stopsAfterCurrent: queue.stopsAfterCurrent,
                hasMore: queue.hasMore
            ))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(FSColor.secondary)
            .accessibilityIdentifier("narrationUpNextEnd")
        }
    }
}

/// The title of what the narrator reads: the queue's item, or the single story or hadith.
@MainActor
enum NarrationNowReading {
    static func title(queue: NarrationQueue, player: NarrationPlayer) -> String {
        if let item = queue.currentItem { return item.title }
        return NarrationBackgroundTitle.title(source: player.sourceID, segments: player.segments)
    }
}

/// Fixed lines of our own for a playing list. Pure, for tests.
enum NarrationQueueCopy {
    static let stopsAfter = "Stops after this one"
    static let lastOne = "Last one"
    static let moreToCome = "More to come"

    static func upNext(title: String?, stopsAfterCurrent: Bool, hasMore: Bool) -> String {
        if stopsAfterCurrent { return stopsAfter }
        if let title, !title.isEmpty { return "Up next: \(title)" }
        return hasMore ? moreToCome : lastOne
    }

    /// The line under the "Up next" list.
    static func afterTheList(stopsAfterCurrent: Bool, hasMore: Bool) -> String {
        upNext(title: nil, stopsAfterCurrent: stopsAfterCurrent, hasMore: hasMore)
    }
}

extension View {
    /// Does nothing any more: a playing list goes on across screens and its controls are in the
    /// mini player (`miniPlayer()`). Kept only until the hadith and stories screens stop calling it.
    func narrationQueueBar(for queueID: String) -> some View { self }

    func narrationQueueBar(prefix: String) -> some View { self }
}
