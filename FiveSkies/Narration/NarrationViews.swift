import SwiftUI

/// The "Listen" button for one piece of content. While that content is being read it turns into
/// the control bar (when `inlineControls` is true) or hides (the screen shows the bar elsewhere).
/// Shows nothing when there is nothing the voice may read.
struct NarrationListenControl: View {
    let title: String
    let source: String
    let segments: [NarrationSegment]
    /// False when the screen places `NarrationControlBar` itself (the story reader pins it at the bottom).
    var inlineControls = true
    /// Stops this content when the control leaves the screen. Keep false inside lazy stacks,
    /// where leaving the screen also means scrolling away.
    var stopsOnDisappear = false

    @ObservedObject private var player = NarrationPlayer.shared
    /// The one-time offer to download the Five Skies voice. Reading starts when it closes.
    @State private var showsVoiceOffer = false

    init(
        title: String,
        source: String,
        segments: [NarrationSegment],
        inlineControls: Bool = true,
        stopsOnDisappear: Bool = false
    ) {
        self.title = title
        self.source = source
        self.segments = segments
        self.inlineControls = inlineControls
        self.stopsOnDisappear = stopsOnDisappear
    }

    var body: some View {
        if !segments.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if player.isActive(for: source) {
                    if inlineControls {
                        NarrationControlBar(source: source)
                    }
                } else {
                    Button {
                        if NarrationVoiceOffer.take(
                            isOffered: StudioVoiceSupport.isOffered,
                            state: StudioVoiceStore.shared.state
                        ) {
                            showsVoiceOffer = true
                        } else {
                            player.play(source: source, segments: segments)
                        }
                    } label: {
                        Label(title, systemImage: "speaker.wave.2.fill")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(FSColor.panel))
                            .overlay(Capsule().stroke(FSColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityHint(Text(verbatim: "Reads the English text aloud"))
                    .accessibilityIdentifier("narrationListen")

                    if let notice = player.notice {
                        Text(verbatim: notice)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("narrationNotice")
                    }
                }
            }
            .background(NarrationRecitationLink())
            .sheet(isPresented: $showsVoiceOffer, onDismiss: {
                // Download, Not now or a swipe: reading starts either way.
                player.play(source: source, segments: segments)
            }) {
                NarrationVoiceOfferSheet()
            }
            .onDisappear {
                if stopsOnDisappear {
                    player.stop(ifSource: source)
                }
            }
        }
    }
}

/// Hands the app's recitation player to the narrator, so the two never play together.
private struct NarrationRecitationLink: View {
    @EnvironmentObject private var recitation: ListenPlayer

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                NarrationPlayer.shared.attach(recitation: recitation)
            }
    }
}

/// Play or pause, skip, speed, voice and stop for the content being read, with one quiet line
/// under it while the iPhone's voice reads in place of the Five Skies voice.
struct NarrationControlBar: View {
    let source: String

    @ObservedObject private var player = NarrationPlayer.shared
    @State private var showsVoice = false

    init(source: String) {
        self.source = source
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                iconButton(
                    symbol: player.isPlaying ? "pause.fill" : "play.fill",
                    label: player.isPlaying ? "Pause" : "Play",
                    identifier: "narrationPause"
                ) {
                    player.togglePlayPause()
                }
                iconButton(symbol: "forward.end.fill", label: "Skip to the next part", identifier: "narrationSkip") {
                    player.skip()
                }

                Text(verbatim: player.progressText)
                    .font(.caption.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(FSColor.secondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("narrationProgress")

                Spacer(minLength: 4)

                Button {
                    player.cycleSpeed()
                } label: {
                    Text(verbatim: player.speed.label)
                        .font(.subheadline.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(FSColor.accentSmallText)
                        .frame(minWidth: 48, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(Text(verbatim: "Speed \(player.speed.label)"))
                .accessibilityIdentifier("narrationSpeed")

                iconButton(symbol: "person.wave.2.fill", label: "Voice", identifier: "narrationVoice") {
                    showsVoice = true
                }
                iconButton(symbol: "stop.fill", label: "Stop", identifier: "narrationStop") {
                    player.stop()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))

            NarrationFallbackLine()
        }
        .sheet(isPresented: $showsVoice) {
            NarrationVoiceSheet()
        }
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

/// "Reading with your iPhone's voice until the Five Skies voice is ready.", with a small
/// "Get the voice" link when there is something to download. Shows nothing while the Five Skies
/// voice reads, and nothing on a build without it.
struct NarrationFallbackLine: View {
    @ObservedObject private var store = StudioVoiceStore.shared
    @ObservedObject private var player = NarrationPlayer.shared
    @State private var showsVoice = false

    init() {}

    private var isShown: Bool {
        NarrationFallback.showsLine(
            isOffered: StudioVoiceSupport.isOffered,
            isReady: store.isReady,
            fellBack: player.studioHasFallenBack
        )
    }

    var body: some View {
        // The stack stays when the line goes, so the sheet is not torn down under the listener
        // when a download ends.
        VStack(alignment: .leading, spacing: 0) {
            if isShown {
                Text(verbatim: NarrationFallback.line)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("narrationFallbackLine")
                if NarrationFallback.showsGetLink(state: store.state) {
                    Button {
                        showsVoice = true
                    } label: {
                        Text(verbatim: NarrationFallback.getVoice)
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("narrationGetVoice")
                }
            }
        }
        .sheet(isPresented: $showsVoice) {
            NarrationVoiceSheet()
        }
    }
}

/// A soft highlight behind the text being read. It draws outside the text's own frame, so the
/// layout does not move when the highlight comes and goes.
struct NarrationHighlight: ViewModifier {
    let isCurrent: Bool

    @Environment(\.motionEnabled) private var motionEnabled

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(FSColor.emphasisFill)
                    .padding(.horizontal, -8)
                    .padding(.vertical, -5)
                    .opacity(isCurrent ? 1 : 0)
                    .animation(motionEnabled ? .easeInOut(duration: 0.25) : nil, value: isCurrent)
                    .accessibilityHidden(true)
            )
    }
}

extension View {
    func narrationHighlight(_ isCurrent: Bool) -> some View {
        modifier(NarrationHighlight(isCurrent: isCurrent))
    }
}
