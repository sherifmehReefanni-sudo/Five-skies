import SwiftUI
import UIKit

/// One how-to item shown a step at a time, for following along with the phone propped up:
/// each section is a card that fills the screen, with large Previous and Next buttons, swipes
/// between steps, a row of small ornaments for progress, and Listen. With "Hands-free" on, the
/// voice reads a step, the guide waits a few seconds, then moves on by itself.
/// All step text comes from the fetched content; nothing here types any of it.
struct GuideStepsView: View {
    let collectionID: String
    let story: Story
    let data: QuranData
    let hadithProvider: (any HadithProviding)?
    let onOpen: (QuranReaderTarget) -> Void

    @ObservedObject private var store = StoriesStore.shared
    @ObservedObject private var narration = NarrationPlayer.shared
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GuideHandsFreeSettings.enabledKey) private var handsFreeOn = false
    @AppStorage(GuideHandsFreeSettings.pauseKey) private var storedPause = GuideHandsFreeSettings.defaultPause
    @State private var flow: GuideFlow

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
        let count = story.sections.count
        let start = GuideMemory.lastStep(
            guide: StoriesRules.storyKey(collection: collectionID, story: story.id),
            stepCount: count
        )
        _flow = State(initialValue: GuideFlow(stepCount: count, startAt: start))
    }

    private var guideKey: String {
        StoriesRules.storyKey(collection: collectionID, story: story.id)
    }

    private var source: String {
        NarrationText.storySourceID(collection: collectionID, story: story.id)
    }

    private var reviewed: Bool {
        store.document?.reviewed ?? false
    }

    private var pause: TimeInterval {
        TimeInterval(GuideHandsFreeSettings.pause(storedPause))
    }

    /// The id of the heading or paragraph being read aloud, or nil.
    private var spokenID: String? {
        narration.currentSegmentID(for: source)
    }

    private var stepBinding: Binding<Int> {
        Binding(
            get: { flow.index },
            set: { move(to: $0, animated: false) }
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            // The draft banner stays on screen for every step.
            if StoriesGate.showsDraftBanner(reviewed: reviewed) {
                StoriesDraftBanner(identifier: "guideDraftBanner")
            }
            GuideProgressOrnaments(index: flow.index, count: flow.stepCount)
            pager
            if !flow.isComplete {
                controls
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(FSColor.ground.ignoresSafeArea())
        .accessibilityIdentifier("guideReader")
        .onAppear {
            if !flow.isComplete {
                perform([.remember(step: flow.index)])
            }
        }
        .onDisappear {
            flow.handsFreeTurnedOff()
            narration.stop(ifSource: source)
        }
        .onChange(of: spokenID) { old, new in
            speechChanged(from: old, to: new)
        }
        .onChange(of: handsFreeOn) { _, isOn in
            if isOn {
                if narration.isActive(for: source) {
                    flow.speechStarted(handsFree: true)
                }
            } else {
                flow.handsFreeTurnedOff()
            }
        }
        .task(id: flow.waitID) {
            await waitThenGoOn()
        }
    }

    // MARK: - Pages

    private var pager: some View {
        TabView(selection: stepBinding) {
            ForEach(Array(story.sections.enumerated()), id: \.offset) { index, section in
                GuideStepCard(
                    section: section,
                    index: index,
                    count: flow.stepCount,
                    spokenID: spokenID,
                    data: data,
                    hadithProvider: hadithProvider,
                    onOpen: onOpen
                )
                .padding(.horizontal, 2)
                .tag(index)
            }
            GuideCompletionCard(
                title: story.title,
                onRestart: { move(to: 0, animated: true) },
                onDone: { dismiss() }
            )
            .padding(.horizontal, 2)
            .tag(flow.stepCount)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    // MARK: - Controls at the bottom, within reach of one thumb

    private var controls: some View {
        VStack(spacing: 10) {
            if flow.isHandsFreeRunning {
                handsFreeBar
            } else if narration.isActive(for: source) {
                NarrationControlBar(source: source)
            }

            HStack(spacing: 10) {
                // Same Listen button as the long reading view; here it reads only this step.
                NarrationListenControl(
                    title: "Listen",
                    source: source,
                    segments: GuideNarration.stepSegments(story, step: flow.index),
                    inlineControls: false
                )
                Spacer(minLength: 0)
                handsFreeSwitch
            }

            HStack(spacing: 12) {
                stepButton(
                    title: "Previous",
                    symbol: "chevron.left",
                    symbolLeads: true,
                    filled: false,
                    identifier: "guidePrevious"
                ) {
                    move(to: flow.index - 1, animated: true)
                }
                .disabled(flow.isFirst)
                .opacity(flow.isFirst ? 0.45 : 1)

                stepButton(
                    title: flow.isLastStep ? "Finish" : "Next",
                    symbol: flow.isLastStep ? "checkmark" : "chevron.right",
                    symbolLeads: false,
                    filled: true,
                    identifier: "guideNext"
                ) {
                    move(to: flow.index + 1, animated: true)
                }
            }
        }
    }

    private func stepButton(
        title: String,
        symbol: String,
        symbolLeads: Bool,
        filled: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 8) {
                if symbolLeads {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
                Text(verbatim: title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !symbolLeads {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
            }
            .font(.title3.weight(.heavy))
            .foregroundStyle(filled ? FSColor.onAccent : FSColor.text)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(shape.fill(filled ? FSColor.accent : FSColor.panel))
            .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: filled ? 0 : 1))
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(identifier)
    }

    private var handsFreeSwitch: some View {
        HStack(spacing: 8) {
            if handsFreeOn {
                Menu {
                    Picker("Pause between steps", selection: $storedPause) {
                        ForEach(GuideHandsFreeSettings.pauseChoices, id: \.self) { seconds in
                            Text(verbatim: GuideHandsFreeSettings.pauseLabel(seconds)).tag(seconds)
                        }
                    }
                } label: {
                    Label {
                        Text(verbatim: "\(GuideHandsFreeSettings.pause(storedPause)) s")
                    } icon: {
                        Image(systemName: "timer")
                    }
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(FSColor.panel))
                    .overlay(Capsule().stroke(FSColor.hairline, lineWidth: 1))
                }
                .accessibilityLabel(Text(verbatim: "Pause between steps, \(GuideHandsFreeSettings.pauseLabel(GuideHandsFreeSettings.pause(storedPause)))"))
                .accessibilityIdentifier("guidePause")
            }

            Button {
                handsFreeOn.toggle()
            } label: {
                Label {
                    Text(verbatim: "Hands-free")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } icon: {
                    Image(systemName: handsFreeOn ? "checkmark.circle.fill" : "circle")
                }
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(handsFreeOn ? FSColor.onAccent : FSColor.accentSmallText)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(handsFreeOn ? FSColor.accent : FSColor.panel))
                .overlay(Capsule().stroke(FSColor.hairline, lineWidth: handsFreeOn ? 0 : 1))
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(Text(verbatim: "Hands-free"))
            .accessibilityValue(Text(verbatim: handsFreeOn ? "On" : "Off"))
            .accessibilityHint(Text(verbatim: "Listen reads each step, waits, then moves to the next step by itself"))
            .accessibilityIdentifier("guideHandsFree")
        }
    }

    /// Shown while hands-free is running, in place of the usual narration bar.
    private var handsFreeBar: some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous)
        return HStack(spacing: 6) {
            if !flow.isWaiting {
                barButton(
                    symbol: narration.isPlaying ? "pause.fill" : "play.fill",
                    label: narration.isPlaying ? "Pause" : "Play",
                    identifier: "guideHandsFreePause"
                ) {
                    narration.togglePlayPause()
                }
            }
            Text(verbatim: flow.isWaiting ? "Hands-free: next step in a moment" : "Hands-free: reading this step")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, flow.isWaiting ? 10 : 0)
                .accessibilityIdentifier("guideHandsFreeStatus")
            Spacer(minLength: 4)
            barButton(symbol: "stop.fill", label: "Stop hands-free", identifier: "guideHandsFreeStop") {
                perform(flow.stopHandsFree())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(shape.fill(FSColor.panel))
        .overlay(shape.stroke(FSColor.hairline, lineWidth: 1))
        // This bar stays through the pauses between steps, so the mini player stays away too.
        .ownAudioControls(.narration(source: source))
    }

    private func barButton(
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

    // MARK: - Doing what the flow asks

    /// Moves to a step from a button (animated) or from a swipe (the pager animates by itself).
    @MainActor
    private func move(to target: Int, animated: Bool) {
        var effects: [GuideFlow.Effect] = []
        if animated && motionEnabled {
            withAnimation(.easeInOut(duration: 0.3)) {
                effects = flow.go(to: target)
            }
        } else {
            effects = flow.go(to: target)
        }
        perform(effects)
    }

    @MainActor
    private func perform(_ effects: [GuideFlow.Effect]) {
        for effect in effects {
            switch effect {
            case .speak(let step):
                speak(step)
            case .stopSpeaking:
                narration.stop(ifSource: source)
            case .remember(let step):
                GuideMemory.remember(step: step, stepCount: flow.stepCount, guide: guideKey)
                store.noteReached(section: step, sectionCount: flow.stepCount, collection: collectionID, story: story.id)
            case .completed:
                // The end was reached: mark as read and open at the start next time.
                GuideMemory.clear(guide: guideKey)
                store.setRead(true, collection: collectionID, story: story.id)
            }
        }
    }

    @MainActor
    private func speak(_ step: Int) {
        let segments = GuideNarration.stepSegments(story, step: step)
        narration.play(source: source, segments: segments)
        if !narration.isActive(for: source) {
            // Nothing to read on this step, or no voice on this iPhone.
            flow.speechCouldNotStart(hasText: !segments.isEmpty, now: Date(), pause: pause)
        }
    }

    /// The voice started or stopped reading this guide.
    @MainActor
    private func speechChanged(from old: String?, to new: String?) {
        if old == nil, new != nil {
            flow.speechStarted(handsFree: handsFreeOn)
        } else if let old, new == nil {
            // Read to the end only if the voice was on the last part of this step when it stopped.
            let lastID = GuideNarration.stepSegments(story, step: flow.index).last?.id
            flow.speechEnded(finished: old == lastID, now: Date(), pause: pause)
        }
    }

    /// The one timer of hands-free: sleeps through the pause, then lets the flow move on.
    /// Restarted whenever a wait starts or is called off; gone when the screen goes away.
    @MainActor
    private func waitThenGoOn() async {
        guard var remaining = flow.remainingWait(now: Date()) else { return }
        while remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            if Task.isCancelled { return }
            guard let left = flow.remainingWait(now: Date()) else { return }
            remaining = left
        }
        var effects: [GuideFlow.Effect] = []
        if motionEnabled {
            withAnimation(.easeInOut(duration: 0.3)) {
                effects = flow.tick(now: Date())
            }
        } else {
            effects = flow.tick(now: Date())
        }
        perform(effects)
    }
}

/// Keeps the screen on while a guide is open in step view, and puts the setting back on leaving.
struct GuideKeepAwake: ViewModifier {
    @State private var before: Bool?

    init() {}

    func body(content: Content) -> some View {
        content
            .onAppear {
                if before == nil {
                    before = UIApplication.shared.isIdleTimerDisabled
                }
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = before ?? false
                before = nil
            }
    }
}
