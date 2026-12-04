import SwiftUI

/// The "Play all" button for one list (a story collection, a hadith book, a chapter).
/// While that list is playing the button gives way to `NarrationQueueBar`, which the screen pins
/// at its bottom edge with `narrationQueueBar(for:)`. Shows a short line when the list stopped early.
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
        .background(NarrationQueueRecitationLink())
        .sheet(isPresented: $showsVoiceOffer, onDismiss: {
            // Download, Not now or a swipe: the list starts either way.
            action()
        }) {
            NarrationVoiceOfferSheet()
        }
    }
}

/// Hands the app's recitation player to the narrator and to the queue, so narration and the Quran
/// recitation never play together and a recitation starting ends the queue.
private struct NarrationQueueRecitationLink: View {
    @EnvironmentObject private var recitation: ListenPlayer

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                NarrationPlayer.shared.attach(recitation: recitation)
                NarrationQueue.shared.attach(recitation: recitation)
            }
    }
}

/// The controls for a playing list: what is being read, what comes next, previous and next item,
/// play or pause, speed, "stop after this one" and stop.
struct NarrationQueueBar: View {
    @ObservedObject private var queue = NarrationQueue.shared
    @ObservedObject private var player = NarrationPlayer.shared

    init() {}

    private var isLoading: Bool { queue.phase == .loading }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: queue.currentItem?.title ?? "")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .lineLimit(1)
                        .accessibilityIdentifier("narrationQueueTitle")
                    Spacer(minLength: 4)
                    if isLoading {
                        ProgressView()
                            .tint(FSColor.secondary)
                    }
                    Text(verbatim: queue.positionText)
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(FSColor.secondary)
                        .lineLimit(1)
                        .accessibilityIdentifier("narrationQueuePosition")
                }
                Text(verbatim: NarrationQueueCopy.upNext(
                    title: queue.upNextTitle,
                    stopsAfterCurrent: queue.stopsAfterCurrent,
                    hasMore: queue.hasNext
                ))
                .font(.caption.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .lineLimit(1)
                .accessibilityIdentifier("narrationUpNext")
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)

            HStack(spacing: 2) {
                iconButton(symbol: "backward.end.fill", label: "Previous one", identifier: "narrationPrevItem") {
                    queue.previous()
                }
                iconButton(
                    symbol: player.isPlaying ? "pause.fill" : "play.fill",
                    label: player.isPlaying ? "Pause" : "Play",
                    identifier: "narrationQueuePause"
                ) {
                    player.togglePlayPause()
                }
                .disabled(isLoading)
                iconButton(symbol: "forward.end.fill", label: "Next one", identifier: "narrationNextItem") {
                    queue.next()
                }
                .disabled(!queue.hasNext)
                .opacity(queue.hasNext ? 1 : 0.4)

                Spacer(minLength: 2)

                Button {
                    player.cycleSpeed()
                } label: {
                    Text(verbatim: player.speed.label)
                        .font(.subheadline.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(FSColor.accentSmallText)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Speed \(player.speed.label)"))
                .accessibilityIdentifier("narrationQueueSpeed")

                Button {
                    queue.toggleStopsAfterCurrent()
                } label: {
                    Image(systemName: queue.stopsAfterCurrent ? "moon.zzz.fill" : "moon.zzz")
                        .font(.body.weight(.bold))
                        .foregroundStyle(queue.stopsAfterCurrent ? FSColor.onAccent : FSColor.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(
                            Circle()
                                .fill(queue.stopsAfterCurrent ? FSColor.accent : Color.clear)
                                .padding(4)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Stop after this one"))
                .accessibilityAddTraits(queue.stopsAfterCurrent ? .isSelected : [])
                .accessibilityIdentifier("narrationStopAfterItem")

                iconButton(symbol: "stop.fill", label: "Stop", identifier: "narrationQueueStop") {
                    queue.stop()
                }
            }

            NarrationFallbackLine()
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
        .accessibilityIdentifier("narrationQueueBar")
    }

    private func iconButton(
        symbol: String,
        label: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(FSColor.accent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(identifier)
    }
}

/// Fixed lines of our own on the queue bar. Pure, for tests.
enum NarrationQueueCopy {
    static let stopsAfter = "Stops after this one"
    static let lastOne = "Last one"
    static let moreToCome = "More to come"

    static func upNext(title: String?, stopsAfterCurrent: Bool, hasMore: Bool) -> String {
        if stopsAfterCurrent { return stopsAfter }
        if let title, !title.isEmpty { return "Up next: \(title)" }
        return hasMore ? moreToCome : lastOne
    }
}

/// Pins the queue bar to the bottom of a screen while one of that screen's lists is playing, and
/// stops the list when the screen goes away (there are no controls for it anywhere else).
struct NarrationQueueBarInset: ViewModifier {
    /// True for the lists this screen starts.
    let owns: (String) -> Bool

    @ObservedObject private var queue = NarrationQueue.shared

    init(owns: @escaping (String) -> Bool) {
        self.owns = owns
    }

    private var isShown: Bool {
        guard queue.isRunning, let id = queue.queueID else { return false }
        return owns(id)
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isShown {
                    NarrationQueueBar()
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 8)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                        .background(FSColor.ground)
                }
            }
            .onDisappear {
                if let id = queue.queueID, owns(id) {
                    queue.stop()
                }
            }
    }
}

extension View {
    /// The queue bar for one list id.
    func narrationQueueBar(for queueID: String) -> some View {
        modifier(NarrationQueueBarInset(owns: { $0 == queueID }))
    }

    /// The queue bar for every list whose id starts with `prefix` (the stories home has one per collection).
    func narrationQueueBar(prefix: String) -> some View {
        modifier(NarrationQueueBarInset(owns: { $0.hasPrefix(prefix) }))
    }
}
