import SwiftUI
import UIKit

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
                        player.play(source: source, segments: segments)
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
                    .accessibilityHint(Text(verbatim: "Reads the English text aloud with the iPhone voice"))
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

/// Play or pause, skip, speed, voice and stop for the content being read, with the tip about a
/// better voice above it when the phone has only the basic voice.
struct NarrationControlBar: View {
    let source: String

    @ObservedObject private var player = NarrationPlayer.shared
    @AppStorage(NarrationVoiceHelp.dismissedKey) private var helpDismissed = false
    @State private var showsHelp = false
    @State private var showsVoices = false

    init(source: String) {
        self.source = source
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if NarrationVoiceHelp.showsCard(bestIsBasicOnly: player.bestVoiceIsBasicOnly, dismissed: helpDismissed) {
                NarrationVoiceHelpCard(
                    onOpen: { showsHelp = true },
                    onDismiss: { helpDismissed = true }
                )
            }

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

                iconButton(symbol: "person.wave.2.fill", label: "Choose a voice", identifier: "narrationVoice") {
                    showsVoices = true
                }
                iconButton(symbol: "stop.fill", label: "Stop", identifier: "narrationStop") {
                    player.stop()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
        }
        .sheet(isPresented: $showsHelp) {
            NarrationVoiceHelpSheet()
        }
        .sheet(isPresented: $showsVoices) {
            NarrationVoicePickerView()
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

/// The small tip shown when only the basic voice is installed. Never blocks: it can be closed for good.
struct NarrationVoiceHelpCard: View {
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Button(action: onOpen) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "waveform")
                        .font(.body.weight(.bold))
                        .foregroundStyle(FSColor.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: NarrationVoiceHelp.title)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: NarrationVoiceHelp.cardDetail)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("narrationVoiceHelp")

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(FSColor.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: "Hide this tip"))
            .accessibilityIdentifier("narrationVoiceHelpDismiss")
        }
        .padding(.leading, 12)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
    }
}

/// The steps to download one of Apple's free Enhanced or Premium voices.
struct NarrationVoiceHelpSheet: View {
    @ObservedObject private var player = NarrationPlayer.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var checkResult: String?

    private var steps: [String] {
        NarrationVoiceHelp.steps(majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: NarrationVoiceHelp.intro)
                        .font(.body)
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)

                    if StudioVoiceSupport.isBuiltIn {
                        Text(verbatim: StudioVoice.helpLead)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FSColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        StudioVoiceRow()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(verbatim: "\(index + 1).")
                                    .font(.body.weight(.heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(FSColor.accentSmallText)
                                Text(verbatim: step)
                                    .font(.body)
                                    .foregroundStyle(FSColor.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(FSColor.panel))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
                    .accessibilityIdentifier("narrationVoiceSteps")

                    Text(verbatim: NarrationVoiceHelp.settingsNote)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Text(verbatim: NarrationVoiceHelp.openSettings)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FSColor.accent))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("narrationOpenSettings")

                    Button {
                        player.refreshVoices()
                        checkResult = NarrationVoiceHelp.checkResult(player.voices)
                    } label: {
                        Text(verbatim: NarrationVoiceHelp.checkAgain)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.text)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FSColor.panel))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityIdentifier("narrationCheckAgain")

                    if let checkResult {
                        Text(verbatim: checkResult)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FSColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("narrationCheckResult")
                    }

                    NavigationLink {
                        NarrationVoiceList()
                            .navigationTitle(Text(verbatim: "Voice"))
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("See the voices on this iPhone", systemImage: "person.wave.2.fill")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("narrationSeeVoices")
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(FSColor.ground.ignoresSafeArea())
            .navigationTitle(Text(verbatim: NarrationVoiceHelp.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("narrationVoiceHelpDone")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("narrationVoiceHelpSheet")
    }
}

/// The voice picker as its own sheet.
struct NarrationVoicePickerView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            NarrationVoiceList()
                .navigationTitle(Text(verbatim: "Voice"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .accessibilityIdentifier("narrationVoicePickerDone")
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Installed English voices with their quality, a way to choose one, and "Play sample".
struct NarrationVoiceList: View {
    @ObservedObject private var player = NarrationPlayer.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: "Five Skies reads English text with a voice from this iPhone. Nothing is sent anywhere.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                automaticRow

                StudioVoiceRow()

                if player.voices.isEmpty {
                    Text(verbatim: NarrationVoiceHelp.noVoice)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("narrationNoVoices")
                }

                ForEach(Array(player.voices.enumerated()), id: \.element.id) { index, voice in
                    voiceRow(voice, index: index)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .accessibilityIdentifier("narrationVoiceList")
        .onAppear {
            player.refreshVoices()
        }
        .onDisappear {
            player.stopSample()
        }
    }

    private var automaticRow: some View {
        Button {
            player.selectVoice(nil)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Best available")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                    Text(verbatim: "Uses the most natural voice installed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if player.savedVoiceID == nil {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(FSColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityAddTraits(player.savedVoiceID == nil ? .isSelected : [])
        .accessibilityIdentifier("narrationVoiceAutomatic")
    }

    private func voiceRow(_ voice: NarrationVoiceDescriptor, index: Int) -> some View {
        let isChosen = player.savedVoiceID == voice.identifier
        let isSampling = player.samplingVoiceID == voice.identifier
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                player.selectVoice(voice.identifier)
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: voice.name)
                            .font(.body.weight(.heavy))
                            .foregroundStyle(FSColor.text)
                        Text(verbatim: "\(NarrationVoice.languageName(voice.language)) \u{00B7} \(voice.quality.label)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(voice.quality == .basic ? FSColor.secondary : FSColor.accentSmallText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if isChosen {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.heavy))
                            .foregroundStyle(FSColor.accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier("narrationVoice-\(index)")

            Button {
                if isSampling {
                    player.stopSample()
                } else {
                    player.playSample(voiceIdentifier: voice.identifier)
                }
            } label: {
                Label(isSampling ? "Stop sample" : "Play sample", systemImage: isSampling ? "stop.fill" : "play.fill")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("narrationSample-\(index)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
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
